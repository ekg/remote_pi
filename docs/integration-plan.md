# Integration Plan — remote_pi community fork

## Repository layout

- Base: upstream `jacobaraujo7/remote_pi` @ `3d66d4af` (`main` tracks upstream).
- `community/main` — the aggregate community fork line (what the APK is built from).
- Modular PR branches (one per upstream PR, **no UI changes mixed in**, so they can be
  contributed upstream independently):
  - `reliability/pr313-handshake-timeout`
  - `reliability/pr128-initial-connect-retry`
  - `reliability/pr310-finalize-streaming-on-turn-end`
  - `reliability/pr290-restore-saved-session-history`
  - `reliability/pr189-bridge-attach-retry`
  - `app/pr332-voice-transcript-segments`
- Feature branches on top of `community/main`:
  - `ui/material3-redesign` — Material 3, dynamic color, typography controls.
  - `voice/triggered-whisper-ime` — composer mic button + IME private-command protocol.
- Separate repo `ekg/triggered-whisper`, branch `remote-pi-private-commands` — the minimal
  GPLv3 patch (kept out of the MIT app by license boundary).

## Phase 1 — reliability patches (from the six PRs)

| Order | Patch | Why this order |
|---|---|---|
| 1 | PR #313 handshake timeout | Smallest, most isolated (one file + tests); the root-cause fix for permanently-stranded connectivity. |
| 2 | PR #128 initial-connect retry | Touches `index.ts` near #313's call-site; builds on "connect() fails visibly" semantics. |
| 3 | PR #189 bridge attach retry | Same file family (mesh), independent logic. |
| 4 | PR #290 restore saved history | Extension-side; big test additions. |
| 5 | PR #310 finalize streaming on turn_end | App-side sync; pairs with #290 for history integrity. |
| 6 | PR #332 voice transcript segments | App-side voice; prerequisite for the Triggered Whisper work. |

Validation per patch: `pnpm typecheck && pnpm test` in `pi-extension/` (or `flutter test` for
app-side), plus targeted regression tests from the PRs themselves.

Additional reliability hardening for this fork (beyond the PRs, guided by §2 of the brief):

- **R1.** Test network transitions / background suspension against the reconnect paths the PRs
  introduce (unit-level with fake timers, matching the PR test harnesses).
- **R2.** Preserve drafts and streamed output across reconnects (PR #310 covers streamed
  output; draft persistence verified at the composer layer).
- **R3.** Never silently duplicate or lose submitted messages: the existing no-echo send
  timeout is exercised by an additional regression test.

## Phase 2 — Material 3 UI redesign

1. Introduce `dynamic_color` + Material 3 (`useMaterial3: true`), ColorScheme.fromSeed with
   Android 12+ dynamic color, dark/light modes.
2. Typography: system `Typography` defaults plus user-adjustable **font family, font size,
   line height, code font, display density**, persisted in settings.
3. Chat screen: readable assistant responses (comfortable measure, clear role distinction,
   minimal chrome), tool/thinking output behind expandable sections (leveraging Maverobot-style
   collapse ideas where they fit).
4. Advanced functionality preserved behind menus/expandables (sessions, pairing, relay settings,
   voice config).
5. Deliverables: golden screenshots via widget tests; release APK from `community/main`.

## Phase 3 — Triggered Whisper voice integration

- Triggered Whisper stays an **independently installed IME**; no speech code is duplicated.
- IME private-command protocol added in a `remote-pi-private-commands` branch of
  triggered-whisper: `com.triggeredwhisper.START_RECORDING` / `STOP_RECORDING` /
  `CANCEL_RECORDING` handled in `onAppPrivateCommand`; the IME commits the final transcript
  via `InputConnection.commitText` so the text lands in the composer's editable field.
- Remote Pi composer gets a persistent mic button that sends `sendAppPrivateCommand` to the
  IME, shows recording/transcribing state, and inserts the transcript **without sending**.
- Existing Whisper backend configuration in Triggered Whisper is untouched.
- License: MIT app ↔ GPLv3 IME interact only via Android IPC (private commands + commitText);
  no code copying in either direction. Our Triggered Whisper patch remains GPLv3 and attributed.
