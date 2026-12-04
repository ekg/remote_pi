# Voice input through the Triggered Whisper IME

The composer's microphone drives [Triggered Whisper](https://github.com/ekg/triggered-whisper)
as an **independently installed Android input method**. Remote Pi contains no
speech recognition: it sends IME *private commands* and shows feedback; the IME
captures audio, transcribes it with the backend configured inside Triggered
Whisper, and types the transcript into the composer with
`InputConnection.commitText`.

## Why an IME and not an in-app SDK

* Android's sanctioned path for "another app should type into me" is the input
  method framework. `InputMethodManager.sendAppPrivateCommand` →
  `InputMethodService.onAppPrivateCommand` → `InputConnection.commitText` is
  exactly the sequence the brief asks for.
* The user keeps one audio pipeline, one Whisper backend configuration and one
  permission grant — in Triggered Whisper — regardless of which app they dictate
  into.
* Nothing about recognition (models, API keys, audio format, VAD) is duplicated
  or re-implemented here.

## Protocol

Both sides are documented in code: `ImeControlProtocol.kt` (Triggered Whisper)
and `ImeVoiceBridge.kt` + `ime_voice_service.dart` (Remote Pi).

### Inbound — app private command

| action | effect in the IME |
|---|---|
| `com.triggeredwhisper.START_RECORDING` | begin capture (identical to tapping its own mic) |
| `com.triggeredwhisper.STOP_RECORDING` | stop capture, start transcription |
| `com.triggeredwhisper.CANCEL_RECORDING` | abort capture, discard audio, commit nothing |

Optional extra `respond_to_package` (String): the package that wants state
feedback. Sent by Remote Pi as its own package name.

Delivery: `InputMethodManager.sendAppPrivateCommand(view, action, Bundle)`,
which travels over the existing input connection — so **the composer must be
focused** before Remote Pi sends `START_RECORDING`. The composer requests focus
first and retries once (a keyboard still animating in has no connection yet).

### Outbound — state broadcast

`com.triggeredwhisper.RECORDING_STATE`, sent with `Intent.setPackage(...)` so it
is delivered to the requesting package only.

| extra | meaning |
|---|---|
| `state` | `idle` \| `recording` \| `transcribing` \| `done` \| `error` |
| `message` | human-readable detail for `error` |
| `text` | transcript, on `done` |

The IME bridges the broadcast to Flutter through
`EventChannel("remote_pi/ime_voice/events")`; the Dart `ImeVoiceService` maps it
to `ImeVoiceState`.

### Transcript insertion

1. **Primary path** — `commitText`: the IME types into the focused composer
   field. The composer compares its text before/after recording and inserts
   nothing when the text already arrived, so no duplication.
2. **Fallback** — the `done` frame's `text` is inserted only if the field did
   not change (focus lost mid-recording: app switch, rotation, keyboard
   dismissed by the system).

Either way the text lands in the **editable** field. Remote Pi never sends it
automatically: the user reviews and presses Send.

## UI

* Persistent mic button in the composer, right of the text field
  (`lib/ui/chat/widgets/ime_mic_button.dart`): tap to start/stop, long-press to
  cancel.
* Recording → red button + inline strip ("Recording — tap the mic to stop, hold
  to cancel"); transcribing → spinner + "Transcribing…".
* The button appears only when Triggered Whisper is the **active** IME
  (`ImeAvailability.available`); otherwise the existing hold-to-talk voice path
  (on-device `speech_to_text`) is unchanged and still available.
* A rejected command is reported as a voice hint (snackbar) after one retry,
  never a silent no-op.

## Licence boundary — MIT app, GPLv3 IME

* remote_pi is **MIT**. Triggered Whisper (a fork of Whisper To Input) is
  **GPLv3**.
* The two programs interact **only through Android IPC** (an input connection
  and a broadcast). No GPLv3 code is copied, linked, or shipped inside the APK;
  Remote Pi is a separate program that *uses* the IME as the OS defines it. That
  is the classic "separate programs communicating at arm's length" case, so the
  MIT app is not forced to GPLv3 by using it, and the GPLv3 IME keeps its
  licence.
* Our Triggered Whisper patch (`ImeControlProtocol.kt` +
  `onAppPrivateCommand` in `WhisperInputService.kt`) lives **in the Triggered
  Whisper repository**, on branch `remote-pi-private-commands`, under GPLv3,
  with the upstream copyright headers preserved. It is offered upstream as an
  independent feature (any app can use the protocol).
* Practical consequence: a user who wants voice must install Triggered Whisper
  themselves (it is a separate APK, e.g. from its releases). The Remote Pi APK
  we ship contains no GPL code.

## Testing

`app/test/data/voice/ime_voice_service_test.dart` (12 cases): platform channel
mapping, degradation without the bridge, mic gating on availability,
start/stop/cancel, transcript-into-composer without sending, no double insert
after `commitText`, long-press cancel, rejected-command feedback.

`app/test/screenshots/goldens/composer_ime_*.png` and `ime_mic_states.png` show
the idle/recording/transcribing states.

### Manual verification on device

1. Install Triggered Whisper, enable it, grant microphone permission, configure
   its Whisper backend, and select it as the keyboard.
2. Open Remote Pi's chat, tap the composer, tap the mic → the red recording
   state appears; speak; tap again → "Transcribing…", then the text appears in
   the field **unsent**.
3. Long-press while recording → nothing is committed.
4. Switch to another keyboard → the mic button disappears (feature is IME
   specific); hold-to-talk still works.
