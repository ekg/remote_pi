import 'package:app/data/voice/ime_voice_service.dart';
import 'package:app/ui/core/themes/themes.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Persistent microphone button for IME-driven voice input.
///
/// Tap starts recording in the *independently installed* Triggered Whisper IME;
/// tap again stops and transcribes. Long-press cancels and discards. The
/// transcript is committed by the IME into the composer's text field — this
/// button never sends anything, so the user can review and edit first.
///
/// The glyph/label mirrors the IME's state ([ImeVoiceState]) so the user always
/// knows whether the mic is capturing, transcribing, or idle.
class ImeMicButton extends StatelessWidget {
  const ImeMicButton({
    super.key,
    required this.state,
    required this.enabled,
    required this.onTap,
    required this.onCancel,
  });

  final ImeVoiceState state;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final recording = state.phase == ImeVoicePhase.recording;
    final transcribing = state.phase == ImeVoicePhase.transcribing;

    final Color background = recording
        ? colors.error
        : transcribing
        ? colors.surface
        : colors.inputFill;
    final Color foreground = recording
        ? colors.onAccent
        : enabled
        ? colors.text
        : colors.muted;

    final Widget glyph = transcribing
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.accent,
            ),
          )
        : Icon(
            recording ? LucideIcons.square : LucideIcons.mic,
            size: 19,
            color: foreground,
          );

    return Semantics(
      button: true,
      label: recording
          ? 'Stop voice recording'
          : transcribing
          ? 'Transcribing voice input'
          : 'Start voice recording',
      hint: recording ? 'Long-press to cancel' : null,
      child: Tooltip(
        message: recording
            ? 'Tap to stop and transcribe — hold to cancel'
            : transcribing
            ? 'Transcribing…'
            : 'Voice input (Triggered Whisper keyboard)',
        child: Material(
          color: background,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('ime-mic-button'),
            onTap: enabled && !transcribing ? onTap : null,
            onLongPress: enabled && recording ? onCancel : null,
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: recording ? colors.error : colors.border,
                ),
              ),
              child: glyph,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact inline strip shown above the composer while the IME captures or
/// transcribes, mirroring the IME's own recording indicator so the state is
/// visible even when the keyboard window is dismissed.
class ImeVoiceStrip extends StatelessWidget {
  const ImeVoiceStrip({super.key, required this.state});

  final ImeVoiceState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final recording = state.phase == ImeVoicePhase.recording;
    return Container(
      key: const Key('ime-voice-strip'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: recording ? colors.error : colors.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            recording ? LucideIcons.mic : LucideIcons.audioLines,
            size: 15,
            color: recording ? colors.error : colors.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              recording
                  ? 'Recording — tap the mic to stop, hold to cancel'
                  : 'Transcribing…',
              style: context.typo.sansBody.copyWith(
                fontSize: 12.5,
                color: colors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
