// §2 of the community-fork brief — connection reliability.
//
// These tests pin the behaviours that must survive a network transition, an
// Android background suspension, a stale socket, or a relay restart:
//
//  * the client reconnects after its channel is lost, and replays the
//    presence/rooms subscriptions the relay needs to re-announce the Pi;
//  * a resume collapses the backoff to one immediate attempt;
//  * a stale socket that closes AFTER it was replaced never starts a
//    self-sustaining retry loop;
//  * a submitted message is never duplicated and never lost when the Pi's
//    `session_sync` snapshot arrives again on the new connection;
//  * streamed output accumulated across the gap is finalized, not dropped.
//
// Driven through a scripted ConnectionFactory (no real WS) plus the SyncService
// DB-writer harness, matching `test/data/sync/sync_service_test.dart`.

import 'dart:async';
import 'dart:io';

import 'package:app/data/local/boxes.dart';
import 'package:app/data/local/records/message_record.dart';
import 'package:app/data/sync/sync_service.dart';
import 'package:app/data/transport/channel.dart';
import 'package:app/data/transport/connection_manager.dart';
import 'package:app/pairing/storage.dart';
import 'package:app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

class _FakeChannel implements IChannel, IControlLink {
  final _ctrl = StreamController<ServerMessage>.broadcast();
  final _control = StreamController<ControlInbound>.broadcast();
  final List<ClientMessage> sent = [];
  final List<Map<String, dynamic>> control = [];
  bool closed = false;

  @override
  Stream<ServerMessage> get serverMessages => _ctrl.stream;
  @override
  Stream<ControlInbound> get controlFrames => _control.stream;
  @override
  Future<void> send(ClientMessage msg) async => sent.add(msg);
  @override
  void sendControl(Map<String, dynamic> json) => control.add(json);
  @override
  Future<void> close() async {
    closed = true;
    await _ctrl.close();
    await _control.close();
  }

  void push(ServerMessage m) => _ctrl.add(m);
  void pushControl(ControlInbound m) => _control.add(m);

  /// Simulate the socket dying (network transition / relay restart): the
  /// stream errors or ends, which is what ConnectionManager listens for.
  Future<void> drop() async {
    if (!_ctrl.isClosed) await _ctrl.close();
  }
}

class _FakeStorage extends PairingStorage {
  final List<PeerRecord> peers;
  final Map<String, List<PersistedRoom>> roomsByEpk = {};
  _FakeStorage([this.peers = const []]);
  @override
  Future<List<PeerRecord>> listPeers() async => peers;
  // Room cache lives in secure storage in production; the fake keeps it in
  // memory so no platform channel is touched.
  @override
  Future<List<PersistedRoom>> loadRooms(String epk) async =>
      List.of(roomsByEpk[epk] ?? const []);
  @override
  Future<void> saveRooms(String epk, List<PersistedRoom> rooms) async =>
      roomsByEpk[epk] = List.of(rooms);
  @override
  Future<void> deleteRooms(String epk) async => roomsByEpk.remove(epk);
}

PeerRecord _peer(String epk) => PeerRecord(
  remoteEpk: epk,
  sessionName: 'Pi',
  relayUrl: 'ws://localhost',
  pairedAt: '2026-01-01T00:00:00Z',
);

Future<void> _settle([int ms = 40]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

/// A factory that hands out a fresh fake channel per attempt, so each
/// reconnect is a genuinely new socket (like the real transport).
class _Channels {
  final List<_FakeChannel> created = [];
  int failNext = 0;
  _FakeChannel create() {
    final ch = _FakeChannel();
    created.add(ch);
    return ch;
  }

  Future<IChannel> connect(PeerRecord _, CancelToken __) async {
    if (failNext > 0) {
      failNext--;
      throw Exception('connection refused');
    }
    return create();
  }

  _FakeChannel get latest => created.last;
}

int _counter = 0;
late Directory _dir;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    _dir = Directory.systemTemp.createTempSync('rp_reliability_');
    await LocalBoxes.initForTest(_dir.path);
  });
  tearDownAll(() async {
    await Hive.close();
    await _dir.delete(recursive: true);
  });

  ({ConnectionManager conn, SyncService sync, _Channels channels, String epk})
  setup() {
    final channels = _Channels();
    final epk = 'epk_rel_${++_counter}';
    final conn = ConnectionManager(
      factory: channels.connect,
      storage: _FakeStorage([_peer(epk)]),
      emitDebounce: Duration.zero,
    );
    final sync = SyncService(conn, LocalBoxes());
    return (conn: conn, sync: sync, channels: channels, epk: epk);
  }

  List<MessageRecord> messages(String epk) {
    final box = LocalBoxes().openMsgsBox(epk, 'main');
    final out = [
      for (final v in box.values)
        MessageRecord.fromJson((v as Map).cast<String, dynamic>()),
    ]..sort((a, b) => a.seq.compareTo(b.seq));
    return out;
  }

  // ── Network transition: channel lost → retry → back online ────────────────

  group('network transition', () {
    test('a lost channel retries and comes back on a fresh socket', () async {
      final s = setup();
      await s.conn.boot();
      await _settle();
      expect(s.conn.status, isA<StatusOnline>());
      expect(s.channels.created, hasLength(1));

      // Network transition: the socket dies.
      await s.channels.latest.drop();
      await _settle();
      expect(s.conn.status, isA<StatusRetrying>());

      // 1s backoff, then a NEW socket (not the dead one).
      await _settle(1200);
      expect(s.conn.status, isA<StatusOnline>());
      expect(s.channels.created, hasLength(2));
      expect(identical(s.channels.created[0], s.channels.created[1]), isFalse);

      s.conn.dispose();
      s.sync.dispose();
    });

    test('reconnect replays presence + rooms subscriptions', () async {
      final s = setup();
      await s.conn.boot();
      await _settle();
      final first = s.channels.latest;
      // Presence/rooms subscribe frames must go out on the first socket too.
      expect(
        first.control.where((f) => f['type'] == 'subscribe_presence'),
        isNotEmpty,
      );

      await first.drop();
      await _settle(1200);
      final second = s.channels.latest;
      expect(second, isNot(same(first)));
      // …and again on the new one, or Home stays grey until the next change.
      expect(
        second.control.where((f) => f['type'] == 'subscribe_presence'),
        isNotEmpty,
      );
      expect(
        second.control.where((f) => f['type'] == 'subscribe_rooms'),
        isNotEmpty,
      );

      s.conn.dispose();
      s.sync.dispose();
    });

    test('a stale socket closing after replacement does not retry-loop', () async {
      final s = setup();
      await s.conn.boot();
      await _settle();
      final first = s.channels.created[0];

      // Replace the socket while the old one is still alive (what a relay
      // kick looks like: our retry authenticates, then the relay closes the
      // duplicate — often in the other order).
      await first.drop();
      await _settle(1200);
      expect(s.channels.created, hasLength(2));
      final afterReconnect = s.channels.created.length;

      // The relay now closes the OLD stream again / or the old close arrives
      // late. Either way it must not schedule another retry.
      await first.drop();
      await _settle(200);
      expect(s.conn.status, isA<StatusOnline>());
      expect(s.channels.created, hasLength(afterReconnect));

      s.conn.dispose();
      s.sync.dispose();
    });

    test('repeated failures walk the backoff ladder without losing the peer',
        () async {
      final s = setup();
      await s.conn.boot();
      await _settle();
      await s.channels.latest.drop();
      await _settle();
      expect(s.conn.status, isA<StatusRetrying>());
      expect((s.conn.status as StatusRetrying).nextRetry.inSeconds, 1);

      // Fail the next attempt: the ladder must advance, not reset.
      s.channels.failNext = 1;
      await _settle(1200);
      expect(s.conn.status, isA<StatusRetrying>());
      expect(
        (s.conn.status as StatusRetrying).nextRetry.inSeconds,
        greaterThanOrEqualTo(2),
      );
      expect(s.conn.activePeer?.remoteEpk, s.epk);

      s.conn.dispose();
      s.sync.dispose();
    });
  });

  // ── Android background suspension → resume ────────────────────────────────

  group('background suspension', () {
    test('resume reconnects immediately instead of waiting out the backoff',
        () async {
      final s = setup();
      await s.conn.boot();
      await _settle();

      // Frozen app: the socket dies while the process cannot react, so the
      // backoff climbs (2s, 5s, 10s …) before the user comes back.
      await s.channels.latest.drop();
      await _settle();
      s.channels.failNext = 1;
      await _settle(1200);
      expect(s.conn.status, isA<StatusRetrying>());
      final beforeResume = s.channels.created.length;

      // User returns to the app.
      await s.conn.reconnectNow();
      await _settle();
      expect(s.conn.status, isA<StatusOnline>());
      expect(s.channels.created, hasLength(beforeResume + 1));

      s.conn.dispose();
      s.sync.dispose();
    });

    test('resume drops a zombie socket that still reports Online', () async {
      final s = setup();
      await s.conn.boot();
      await _settle();
      final zombie = s.channels.latest;
      expect(s.conn.status, isA<StatusOnline>());

      // Nothing asked the socket to close; it is half-open. A resume must
      // not trust it.
      await s.conn.reconnectNow();
      await _settle();
      expect(s.channels.created, hasLength(2));
      expect(zombie.closed, isTrue);
      expect(s.conn.status, isA<StatusOnline>());
      expect(s.conn.channel, same(s.channels.created.last));

      s.conn.dispose();
      s.sync.dispose();
    });

    test('resume with no active peer is a no-op', () async {
      final channels = _Channels();
      final conn = ConnectionManager(
        factory: channels.connect,
        storage: _FakeStorage(),
        emitDebounce: Duration.zero,
      );
      await conn.reconnectNow();
      await _settle(10);
      expect(channels.created, isEmpty);
      expect(conn.status, isA<StatusNoPeer>());
      conn.dispose();
    });
  });

  // ── Message integrity across reconnects ───────────────────────────────────

  group('message integrity across reconnects', () {
    test('a pending send is preserved exactly once when history replays',
        () async {
      final s = setup();
      await s.conn.boot();
      await _settle();

      // Submit while online; the Pi has not echoed it yet.
      await s.sync.sendMessage('are you there?');
      await _settle();
      expect(messages(s.epk), hasLength(1));
      expect(messages(s.epk).first.pending, isTrue);

      // Network transition → new socket → automatic session_sync on Online.
      await s.channels.latest.drop();
      await _settle(1200);
      final ch = s.channels.latest;
      expect(ch.sent.whereType<SessionSync>(), isNotEmpty);

      // The Pi's snapshot does NOT contain our message yet (still queued).
      ch.push(
        SessionHistory(
          inReplyTo: 'sync',
          eos: true,
          events: const [
            UserInputEvt(id: 'u0', text: 'earlier', ts: 1000),
            AgentMessageEvt(inReplyTo: 'u0', text: 'hello', ts: 2000),
          ],
          sessionStartedAt: 500,
        ),
      );
      await _settle();

      final rows = messages(s.epk);
      // History + the one pending send. No duplicate, nothing lost.
      expect(rows.map((r) => r.text), ['earlier', 'hello', 'are you there?']);
      expect(rows.where((r) => r.text == 'are you there?'), hasLength(1));
      expect(rows.last.pending, isTrue);

      // The echo arrives later carrying the SAME wire id the client sent
      // (the Pi rebroadcasts the client id), so it confirms the pending row
      // in place: still exactly one copy, now filed under history.
      final sentId = s.channels.created
          .expand((c) => c.sent)
          .whereType<UserMessage>()
          .last
          .id;
      ch.push(UserInput(id: sentId, text: 'are you there?'));
      await _settle();
      final afterEcho = messages(s.epk);
      expect(afterEcho.where((r) => r.text == 'are you there?'), hasLength(1));
      expect(afterEcho.where((r) => r.pending), isEmpty);
      s.conn.dispose();
      s.sync.dispose();
    });

    test('a submitted message echoed before the reconnect is not duplicated',
        () async {
      final s = setup();
      await s.conn.boot();
      await _settle();

      await s.sync.sendMessage('hello');
      await _settle();
      final id = s.channels.latest.sent.whereType<UserMessage>().last.id;
      s.channels.latest.push(UserInput(id: id, text: 'hello'));
      await _settle();
      expect(messages(s.epk), hasLength(1));

      await s.channels.latest.drop();
      await _settle(1200);
      final ch = s.channels.latest;
      // Pi replays the same message in its snapshot (as it does after a
      // reconnect): identical id → same row, no duplicate bubble.
      ch.push(
        SessionHistory(
          inReplyTo: 'sync',
          eos: true,
          events: [
            UserInputEvt(id: id, text: 'hello', ts: 1000),
            AgentMessageEvt(inReplyTo: id, text: 'hi', ts: 2000),
          ],
          sessionStartedAt: 500,
        ),
      );
      await _settle();
      expect(
        messages(s.epk).map((r) => r.text).toList(),
        ['hello', 'hi'],
      );

      s.conn.dispose();
      s.sync.dispose();
    });

    test('streamed output accumulated before a drop is finalized, not lost',
        () async {
      final s = setup();
      await s.conn.boot();
      await _settle();
      final first = s.channels.latest;

      first.push(UserInput(id: 'u1', text: 'count to three'));
      await _settle();
      first.pushControl(
        RoomMetaUpdated(
          peer: 'ignored',
          roomId: 'main',
          working: true,
          hasModel: false,
          hasThinking: false,
        ),
      );
      await _settle();
      first.push(AgentChunk(inReplyTo: 'u1', delta: 'one, '));
      await _settle();

      // The relay restarts mid-generation.
      await first.drop();
      await _settle(1200);
      final second = s.channels.latest;
      expect(second, isNot(same(first)));

      // Generation continues on the new socket.
      second.push(AgentChunk(inReplyTo: 'u1', delta: 'two, three'));
      second.push(AgentDone(inReplyTo: 'u1'));
      await _settle();

      final assistant = messages(
        s.epk,
      ).where((r) => r.role == MsgRole.assistant).toList();
      expect(assistant, hasLength(1));
      expect(assistant.single.text, 'one, two, three');
      expect(s.sync.streaming, isNull);
      expect(s.sync.isWorking, isFalse);

      s.conn.dispose();
      s.sync.dispose();
    });

    test('reconnecting during generation does not wipe the streaming bubble',
        () async {
      final s = setup();
      await s.conn.boot();
      await _settle();
      final first = s.channels.latest;

      first.push(UserInput(id: 'u1', text: 'go'));
      await _settle();
      first.pushControl(
        RoomMetaUpdated(
          peer: 'ignored',
          roomId: 'main',
          working: true,
          hasModel: false,
          hasThinking: false,
        ),
      );
      first.push(AgentChunk(inReplyTo: 'u1', delta: 'partial'));
      await _settle();
      expect(s.sync.streaming?.buffer, 'partial');

      await first.drop();
      await _settle(1200);

      // Back online: the in-progress bubble the user was watching must still
      // be there (a resync must not blank the screen mid-turn).
      expect(s.sync.streaming?.buffer, 'partial');

      s.conn.dispose();
      s.sync.dispose();
    });
  });
}
