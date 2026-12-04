// Android-first fork — voice input through an independently installed
// Triggered Whisper IME.
//
// Covers the contract the composer relies on:
//  * the platform service maps IME state frames onto ImeVoiceState (and does
//    not blow up when the bridge is missing, e.g. non-Android or an older
//    build);
//  * the mic button starts/stops/cancels through the service;
//  * the transcript ends up in the composer **editable field** and is never
//    sent automatically;
//  * a transcript the IME already typed itself (commitText) is not inserted
//    twice.

import 'dart:async';

import 'package:app/data/voice/ime_voice_service.dart';
import 'package:app/ui/chat/widgets/ime_mic_button.dart';
import 'package:app/ui/chat/widgets/input_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeIme implements ImeVoiceService {
  _FakeIme({this.available = true});

  bool available;
  /// Whether the platform accepts a command. False models "no input
  /// connection yet", which the composer reports as a failure after a retry.
  bool sendSucceeds = true;
  final _states = StreamController<ImeVoiceState>.broadcast();
  final List<String> calls = [];
  int pickerOpens = 0;

  @override
  Stream<ImeVoiceState> get states => _states.stream;

  @override
  Future<ImeAvailability> availability() async =>
      ImeAvailability(available: available, installed: true);

  @override
  Future<bool> start() async {
    calls.add('start');
    return sendSucceeds;
  }

  @override
  Future<bool> stop() async {
    calls.add('stop');
    return sendSucceeds;
  }

  @override
  Future<bool> cancel() async {
    calls.add('cancel');
    return true;
  }

  @override
  Future<void> showImePicker() async => pickerOpens++;

  @override
  Future<void> openImeSettings() async {}

  void emit(ImeVoiceState s) => _states.add(s);

  @override
  void dispose() {
    _states.close();
  }
}

/// Thin wrapper over the sink `MockStreamHandler` hands to `onListen`, so the
/// test can push IME -> app state frames without juggling nullable sinks.
class _StatePump {
  _StatePump(this._sink);
  // The framework's own sink type (not a dart:async EventSink).
  final MockStreamHandlerEventSink _sink;
  void success(dynamic event) => _sink.success(event);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ImeVoiceState', () {
    test('isBusy only for recording/transcribing', () {
      expect(const ImeVoiceState(ImeVoicePhase.recording).isBusy, isTrue);
      expect(const ImeVoiceState(ImeVoicePhase.transcribing).isBusy, isTrue);
      expect(const ImeVoiceState(ImeVoicePhase.idle).isBusy, isFalse);
      expect(const ImeVoiceState(ImeVoicePhase.done).isBusy, isFalse);
      expect(const ImeVoiceState(ImeVoicePhase.error).isBusy, isFalse);
    });
  });

  group('PlatformImeVoiceService', () {
    late List<MethodCall> methodCalls;
    // Sink the mock EventChannel hands us; drives IME -> app state frames.
    _StatePump? events;

    setUp(() {
      methodCalls = [];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('remote_pi/ime_voice'),
        (call) async {
          methodCalls.add(call);
          if (call.method == 'status') {
            return {
              'available': true,
              'installed': true,
              'currentIme': 'com.example.whispertoinput/.WhisperInputService',
              'expectedIme': 'com.example.whispertoinput/.WhisperInputService',
            };
          }
          return true;
        },
      );
      events = null;
      messenger.setMockStreamHandler(
        const EventChannel('remote_pi/ime_voice/events'),
        MockStreamHandler.inline(
          onListen: (args, sink) => events = _StatePump(sink),
        ),
      );
    });

    tearDown(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('remote_pi/ime_voice'),
        null,
      );
      messenger.setMockStreamHandler(
        const EventChannel('remote_pi/ime_voice/events'),
        null,
      );
    });

    test('availability() maps the bridge status', () async {
      final svc = PlatformImeVoiceService();
      final a = await svc.availability();
      expect(a.available, isTrue);
      expect(a.installed, isTrue);
      expect(a.expectedIme, contains('WhisperInputService'));
      expect(methodCalls.single.method, 'status');
      svc.dispose();
    });

    test('start/stop/cancel go through the private-command channel', () async {
      final svc = PlatformImeVoiceService();
      expect(await svc.start(), isTrue);
      expect(await svc.stop(), isTrue);
      expect(await svc.cancel(), isTrue);
      expect(
        methodCalls.map((c) => c.method),
        containsAll(<String>['start', 'stop', 'cancel']),
      );
      svc.dispose();
    });

    test('state frames become ImeVoiceState values', () async {
      final svc = PlatformImeVoiceService();
      final seen = <ImeVoiceState>[];
      final sub = svc.states.listen(seen.add);
      // Give the EventChannel's listen handshake a turn to attach.
      await Future<void>.delayed(Duration.zero);

      events!
        ..success({'state': 'recording'})
        ..success({'state': 'transcribing'})
        ..success({'state': 'done', 'text': 'hello world'})
        ..success({'state': 'error', 'message': 'no mic permission'});
      await Future<void>.delayed(Duration.zero);

      expect(seen.map((s) => s.phase), [
        ImeVoicePhase.recording,
        ImeVoicePhase.transcribing,
        ImeVoicePhase.done,
        ImeVoicePhase.error,
      ]);
      expect(seen[2].text, 'hello world');
      expect(seen[3].message, 'no mic permission');
      await sub.cancel();
      svc.dispose();
    });

    test('a missing bridge degrades to unsupported instead of throwing',
        () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('remote_pi/ime_voice'),
        null,
      );
      final svc = PlatformImeVoiceService();
      final a = await svc.availability();
      expect(a.available, isFalse);
      expect(a.installed, isFalse);
      expect(await svc.start(), isFalse);
      svc.dispose();
    });
  });

  group('composer integration', () {
    Future<_FakeIme> pump(WidgetTester tester, {bool available = true}) async {
      final ime = _FakeIme(available: available);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InputBar(
              onSend: (_) {},
              imeVoice: ime,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return ime;
    }

    testWidgets('mic appears only when the IME is available', (tester) async {
      await pump(tester, available: false);
      expect(find.byKey(const Key('ime-mic-button')), findsNothing);

      await pump(tester, available: true);
      expect(find.byKey(const Key('ime-mic-button')), findsOneWidget);
    });

    testWidgets('tap starts recording, second tap stops (never sends)',
        (tester) async {
      final ime = await pump(tester);
      var sent = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InputBar(onSend: (_) => sent++, imeVoice: ime),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ime-mic-button')));
      await tester.pumpAndSettle();
      expect(ime.calls, ['start']);

      // IME reports it is capturing: the strip appears (state feedback).
      ime.emit(const ImeVoiceState(ImeVoicePhase.recording));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ime-voice-strip')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ime-mic-button')));
      await tester.pumpAndSettle();
      expect(ime.calls, ['start', 'stop']);
      expect(sent, 0, reason: 'voice input must never auto-send');
    });

    testWidgets('transcript lands in the composer without sending',
        (tester) async {
      final ime = await pump(tester);
      final sent = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InputBar(onSend: sent.add, imeVoice: ime),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ime-mic-button')));
      await tester.pumpAndSettle();
      ime.emit(const ImeVoiceState(ImeVoicePhase.recording));
      await tester.pumpAndSettle();
      ime.emit(
        const ImeVoiceState(ImeVoicePhase.done, text: 'ship the fork'),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'ship the fork');
      expect(sent, isEmpty);
      // Idle again: the strip is gone, the field keeps the text.
      expect(find.byKey(const Key('ime-voice-strip')), findsNothing);
    });

    testWidgets('a transcript the IME already typed is not duplicated',
        (tester) async {
      final ime = await pump(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: InputBar(onSend: (_) {}, imeVoice: ime)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ime-mic-button')));
      await tester.pumpAndSettle();
      ime.emit(const ImeVoiceState(ImeVoicePhase.recording));
      await tester.pumpAndSettle();

      // Simulate commitText: the field already contains the words when the
      // broadcast arrives.
      final state = tester.state<State<InputBar>>(find.byType(InputBar));
      // ignore: invalid_use_of_protected_member
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      controller.text = 'ship the fork';
      await tester.pump();

      ime.emit(
        const ImeVoiceState(ImeVoicePhase.done, text: 'ship the fork'),
      );
      await tester.pumpAndSettle();
      expect(controller.text, 'ship the fork');
      expect(state.mounted, isTrue);
    });

    testWidgets('a rejected command surfaces a hint instead of hanging',
        (tester) async {
      final ime = _FakeIme()..sendSucceeds = false;
      final hints = <VoiceHint>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InputBar(
              onSend: (_) {},
              imeVoice: ime,
              onVoiceHint: hints.add,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ime-mic-button')));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));

      // Two attempts (the button retries once for a keyboard still animating
      // in), then a visible failure — never a silent no-op.
      expect(ime.calls.where((c) => c == 'start'), hasLength(2));
      expect(hints, [VoiceHint.recognitionFailed]);
    });

    testWidgets('long-press cancels an in-flight recording', (tester) async {
      final ime = await pump(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: InputBar(onSend: (_) {}, imeVoice: ime)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ime-mic-button')));
      await tester.pumpAndSettle();
      ime.emit(const ImeVoiceState(ImeVoicePhase.recording));
      await tester.pumpAndSettle();

      await tester.longPress(find.byKey(const Key('ime-mic-button')));
      await tester.pumpAndSettle();
      expect(ime.calls, contains('cancel'));
    });
  });

  group('ImeMicButton', () {
    testWidgets('renders recording and transcribing feedback', (tester) async {
      Future<void> show(ImeVoiceState s) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ImeMicButton(
              state: s,
              enabled: true,
              onTap: () {},
              onCancel: () {},
            ),
          ),
        ),
      );

      await show(const ImeVoiceState(ImeVoicePhase.recording));
      expect(find.bySemanticsLabel('Stop voice recording'), findsOneWidget);

      await show(const ImeVoiceState(ImeVoicePhase.transcribing));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('Transcribing voice input'), findsOneWidget);

      await show(const ImeVoiceState(ImeVoicePhase.idle));
      expect(find.bySemanticsLabel('Start voice recording'), findsOneWidget);
    });
  });
}
