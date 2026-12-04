import 'dart:async';

import 'package:app/domain/contracts/service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Recording state reported by the Triggered Whisper IME.
///
/// The IME owns the capture and the transcription; Remote Pi only mirrors the
/// state so the composer can show feedback. [ImeVoiceState.done] carries the
/// transcript as well, which is a *fallback*: normally the IME types the text
/// straight into the focused composer via `InputConnection.commitText`.
enum ImeVoicePhase { idle, recording, transcribing, done, error }

@immutable
class ImeVoiceState {
  const ImeVoiceState(this.phase, {this.message, this.text});

  final ImeVoicePhase phase;

  /// IME error detail, e.g. "Microphone permission is not granted".
  final String? message;

  /// Transcript, only on [ImeVoicePhase.done].
  final String? text;

  bool get isBusy =>
      phase == ImeVoicePhase.recording || phase == ImeVoicePhase.transcribing;

  static const idle = ImeVoiceState(ImeVoicePhase.idle);

  @override
  bool operator ==(Object other) =>
      other is ImeVoiceState &&
      other.phase == phase &&
      other.message == message &&
      other.text == text;

  @override
  int get hashCode => Object.hash(phase, message, text);

  @override
  String toString() => 'ImeVoiceState(${phase.name}, $message)';
}

/// Availability of the Triggered Whisper IME on this device.
@immutable
class ImeAvailability {
  const ImeAvailability({
    required this.available,
    required this.installed,
    this.currentIme,
    this.expectedIme,
  });

  /// True when Triggered Whisper is the *active* input method — i.e. its
  /// private commands will actually be delivered.
  final bool available;

  /// True when the IME is installed (but possibly not selected).
  final bool installed;

  final String? currentIme;
  final String? expectedIme;

  /// No IME support at all (platform channel missing / non-Android).
  static const unsupported = ImeAvailability(
    available: false,
    installed: false,
  );
}

/// Platform seam so the composer's mic logic is testable without Android.
///
/// Extends [Service] so it can live in the app's injector next to the speech
/// and sync services (single `dispose()` at teardown).
abstract class ImeVoiceService extends Service {
  /// Whether the Triggered Whisper IME is usable right now.
  Future<ImeAvailability> availability();

  /// Start recording in the IME (requires the composer to be focused).
  Future<bool> start();

  /// Stop recording and transcribe; the IME commits the text.
  Future<bool> stop();

  /// Stop and discard — nothing is committed.
  Future<bool> cancel();

  /// Recognizer/recorder state from the IME.
  Stream<ImeVoiceState> get states;

  /// Opens the system input-method picker so the user can select the IME.
  Future<void> showImePicker();

  /// Opens the system "keyboards" settings (for enabling/installing).
  Future<void> openImeSettings();
}

/// Production implementation over the [MethodChannel]/[EventChannel] pair
/// registered by `ImeVoiceBridge.kt` on the Android side.
class PlatformImeVoiceService implements ImeVoiceService {
  PlatformImeVoiceService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _method =
           methodChannel ?? const MethodChannel('remote_pi/ime_voice'),
       _events =
           eventChannel ?? const EventChannel('remote_pi/ime_voice/events') {
    _sub = _events.receiveBroadcastStream().listen(
      _onEvent,
      onError: (Object _) {}, // IME gone → keep the last known state
    );
  }

  final MethodChannel _method;
  final EventChannel _events;
  final _controller = StreamController<ImeVoiceState>.broadcast();
  StreamSubscription<dynamic>? _sub;
  ImeVoiceState _last = ImeVoiceState.idle;

  @override
  Stream<ImeVoiceState> get states => _controller.stream;

  /// Latest known state (synchronous read for the initial build).
  ImeVoiceState get last => _last;

  void _onEvent(dynamic raw) {
    if (raw is! Map) return;
    final phase = switch (raw['state']) {
      'recording' => ImeVoicePhase.recording,
      'transcribing' => ImeVoicePhase.transcribing,
      'done' => ImeVoicePhase.done,
      'error' => ImeVoicePhase.error,
      _ => ImeVoicePhase.idle,
    };
    _last = ImeVoiceState(
      phase,
      message: raw['message'] as String?,
      text: raw['text'] as String?,
    );
    _controller.add(_last);
  }

  @override
  Future<ImeAvailability> availability() async {
    try {
      final m = await _method.invokeMapMethod<String, dynamic>('status');
      if (m == null) return ImeAvailability.unsupported;
      return ImeAvailability(
        available: m['available'] == true,
        installed: m['installed'] == true,
        currentIme: m['currentIme'] as String?,
        expectedIme: m['expectedIme'] as String?,
      );
    } on MissingPluginException {
      // Non-Android (or a build without the bridge): feature simply absent.
      return ImeAvailability.unsupported;
    } on PlatformException {
      return ImeAvailability.unsupported;
    }
  }

  @override
  Future<bool> start() => _invokeBool('start');
  @override
  Future<bool> stop() => _invokeBool('stop');
  @override
  Future<bool> cancel() => _invokeBool('cancel');

  Future<bool> _invokeBool(String method) async {
    try {
      return await _method.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> showImePicker() async {
    try {
      await _method.invokeMethod<void>('showImePicker');
    } on MissingPluginException {
      // nothing to show
    } on PlatformException {
      // nothing to show
    }
  }

  @override
  Future<void> openImeSettings() async {
    try {
      await _method.invokeMethod<void>('openImeSettings');
    } on MissingPluginException {
      // nothing to open
    } on PlatformException {
      // nothing to open
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _controller.close();
  }
}
