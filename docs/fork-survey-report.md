# Fork Survey Report — remote_pi community fork

Survey date: 2026-12-04 · Upstream: `jacobaraujo7/remote_pi` @ `3d66d4af` (2026-11-28, "fix(canvas): resize objects and expose grouping controls (#357)")

Upstream is an active Flutter (Dart) + TypeScript (pi-extension) + Rust (relay) monorepo:
515★, 146 forks, MIT. The app pairs a phone client to a local Pi coding agent through a
relay over WebSocket, with a `pi-extension` host-side component and a cross-PC mesh.

## Method

1. Enumerated forks via the GitHub API (`/forks?per_page=100`, 83 direct forks returned).
2. Blobless-fetched every fork's default branch into a bare upstream clone and computed
   `git rev-list --count --no-merges fork/main --not upstream/main` to find real divergence.
3. 19 forks carry commits absent from upstream. Commit logs, messages and diffs were read
   for each. 7 forks failed to fetch (deleted/private or renamed).

## Divergent forks and categorization

| Fork | Divergent commits | Category | Summary | Useful / not yet upstream |
|---|---|---|---|---|
| **pungggi/remote_pi** | 330 | reliability, session mgmt, security | Long-diverged sibling line (fork point `7d923ab0`). Heavy pi-extension work: relay unicast routing fixes, one-broker-per-host, room-aware "Start session", daemon request logging, relay CI. Maintains its own release line 0.10.x and reviews upstream PRs (commented approval on #128). | Mostly **not** in upstream. Porting the *reliability* subset is attractive, but the line has drifted too far for wholesale merge; cherry-pick specific fixes. |
| **leoliu0/remote-omp** | 240 | UI, security, reliability, session | Full "Remote OMP" rebrand. Push notifications, mobile Git Diff viewer, always-on daemon hardening, TLS relay cutover, offline session revival from Home/Chat, composer/session-switch bleed fixes. | Push notifications + Git diff viewer + offline-session revival are high-value Android features not in upstream. Rebrand is fork-specific and must be stripped. |
| **yefengr/remote_pi** | 140 | reliability, session, docs | PWA real-time streaming, pairing transaction lifecycle hardening, relay connection/pairing race fix, undo lifecycle notifications. | Pairing race and lifecycle fixes are reliability-relevant; PWA work is out of scope for this fork. |
| **Maverobot/remote_pi** | 33 | reliability, rendering, session | `fix(app): reconnect on resume and stop leaking authenticated sockets`, `pace streaming chunk flushes`, collapse/compact mobile tool cards, thinking-card grouping, full SDK history sync on reconnect (then self-reverted). | Reconnect-on-resume + socket leak fix are directly relevant to §2 of the brief. Streaming pacing matters during active generation. Some UI ideas superseded by this fork's Material 3 redesign. |
| **shivanshPurple/remote_pi** | 16 | Android UI, reliability | Home revamp (offline accordion, unread badges, last-used ordering), Android notifications, reconnect-on-resume, core library desugaring for `flutter_local_notifications`, persistent upload keystore for release APKs, dependency bumps. | Desugaring + notification wiring + Home revamp are useful Android-first work not in upstream. |
| **MAXeaglet/remote_pi** | 12 | session mgmt | `daemon ask` synchronous round-trip, large-session pagination fix, omp (oh-my-pi) compatibility. | Fork-specific backend adaptation; not applicable beyond ideas. |
| **rpaggi/remote_pi** | 11 | rendering (desktop) | Cockpit (desktop terminal) fixes: OSC 52 clipboard, Windows PTY/SSH tunnel, AGP 9 compat. | Desktop-only; no Android relevance. AGP-9-compat note is useful for our APK build. |
| **yourdigitaltoolbox/remote_pi** | 10 | security | Config-free per-session mesh identity, renamable display names, bounded child-relay exposure leases, source-fenced child relay policy, deliveryReceipt honoring. | Security hardening genuinely useful; largely independent of UI work. |
| **lionweb1989/remote_pi** | 10 | security, session | TLS on the relay (self-signed cert pinning in app, `relayTlsInsecure` flag), full history sync (plan 60), sound-level scale test portability. | TLS relay cutover overlaps leoliu0; security-relevant. |
| **tipybara/remote_pi** | 9 | session mgmt | Relay-only setup finalization, relay model-registry failure containment, exact session-name mirroring. | Containment fix is a small reliability win. |
| **hknet/remote-pi** | 8 | security, packaging | Pairing context hardening, dependency audit fixes, staged scoped npm releases. | Packaging/hygiene only. |
| **georgeharker/remote_pi** | 6 | session mgmt/config | Single state-root resolver (`REMOTE_PI_DIR`), global config defaults, TypeScript 7 LSP. | Config ergonomics; optional. |
| **gregwebs/remote_pi** | 5 | reliability, security | `REMOTE_RELAY_HOST` to bind to localhost (exposure reduction), "never fail in silence" lifecycle logging, effective identity, bounded waits. | Small, clean reliability/security patches. |
| **202121000995/remote_pi** | 4 | UI | Complete Chinese UI for the Flutter app, fork-aware headless installer printing pairing URI, re-enabled mobile tool-approval gate. | i18n pattern useful; Chinese strings not wanted here. |
| **snow-trap/remote_pi** | 3 | session | `--remote-pi` CLI gate for auto-start, dropping pure-data custom messages from LLM context. | Small; niche. |
| **rezhajulio/remote_pi** | 3 | packaging | Committed pi-extension dist for git installs, omp async shim. | Not applicable. |
| **lakubuDavid/remote_pi** | 2 | (removed feature) | pi-schedule extension, later extracted to a standalone repo. | N/A. |
| **Lanjelin/remote_pi** | 1 | session | OMP backend state namespace support. | Not applicable. |
| **rafaelf022s/remote_pi** | 1 | — | "Eu estive aqui — Farias" (graffiti commit). | N/A. |

### Category rollup

- **Reliability**: Maverobot (resume reconnect, socket leak, streaming pace), yefengr (pairing race),
  shivanshPurple (reconnect-on-resume, notifications), gregwebs (no-silent-failure, localhost bind),
  tipybara (registry containment), pungggi (relay routing).
- **Android UI**: shivanshPurple (Home revamp, badges, notifications, desugaring), leoliu0
  (push notifications, Git diff viewer), 202121000995 (i18n).
- **Typography**: none observed in any fork (this fork's Material 3 typography work is novel).
- **Voice**: none observed in any fork (upstream PR #332 is the only voice work).
- **Session management**: pungggi, MAXeaglet, georgeharker, leoliu0 (history revival), tipybara.
- **Rendering**: Maverobot (thinking/tool cards), rpaggi (cockpit terminal, desktop-only).
- **Security**: yourdigitaltoolbox (child-relay leases, identity), lionweb1989 + leoliu0 (TLS relay),
  hknet (pairing hardening), gregwebs (localhost bind).

## The six target PRs

All six are **open and unmerged** at survey time. Files touched by each PR have not been
modified on upstream `main` since before each PR was authored, so all apply cleanly.

| PR | Title | State | Files | Verdict |
|---|---|---|---|---|
| **#313** | fix(pi-extension): bound the relay WS handshake so a stalled connect can't strand the agent | open, no reviews | relay_client.ts + test | **Integrate (highest priority).** Fixes #312: a relay that accepts TCP but never completes the WS upgrade fires neither `open` nor `error`, so `connect()` never settles; because hosts run extension commands serially, *every* later command — including `/remote-pi stop` — queues behind the stalled handler. Explains "phone disconnected and Pi stopped responding". Adds 10 s handshake deadline (unref'd), reject-on-pre-open-close, single `settle()` guard; auth keeps its 5 s budget starting on `open`. 3 regression tests. |
| **#128** | fix(extension): retry initial relay connect instead of stranding agents offline | open, **approved** (Labyrinth0419), ported to pungggi | index.ts + test | **Integrate.** Failed *initial* `relay.connect()` (boot-time DNS/TUN race) previously stranded daemons offline until manual restart; the close-driven backoff only engages after a first success. Adds `_scheduleInitialConnectRetry` re-entering the full `_cmdStart` (preserving SelfRevoke producer/bridge attach invariants), shared 1s→30s backoff, `RoomAlreadyOpenError` stays fatal, generation-guarded cancellation. 4 regression tests. |
| **#310** | fix(sync): finalize streamed assistant chunks on turn_end instead of discarding | open | sync_service.dart + test | **Integrate.** `turn_end` (`working:false`) can precede `agent_end`; the old path *discarded* accumulated streamed chunks from the UI until manual resync. Finalizes the segment into Drift instead. Directly serves §2 (no lost streamed output). 1 regression test. |
| **#290** | fix(extension): restore saved active-branch session history | open | index.ts + test | **Integrate.** `session_sync` reads an in-memory buffer fed only by live events; a saved session reopened on the Pi sent empty history to the client until new messages arrived. Rebuilds the buffer from `ctx.sessionManager.getBranch()` on `session_start`/`session_tree`. 9 regression tests. Preserves message history across reconnects (§2). |
| **#189** | fix(pi-extension): retry the cross-PC bridge attach instead of stranding it | open, **approved** (Labyrinth0419) | index.ts, bridge.ts, mesh_node.ts + test | **Integrate.** Bridge attach is event-driven; an injected relay has *no* retry path and `attachBridge` resolves even when the attach silently bailed (follower, broker not ready). Field evidence: ~19 h with zero cross-PC frames. Adds bounded 2s→60s `_scheduleBridgeAttachRetry`, clearer logging. 1 regression test. |
| **#332** | fix(app): keep the full voice transcript and report recognizer errors | open | speech_service.dart, chat_page.dart, voice_input_viewmodel.dart, input_bar.dart + 3 tests | **Integrate (app side).** Android recognizer restarts results after each pause and the app kept only the newest segment, dropping most of a hold-to-talk utterance; text was also taken ~2 s before the final result. Adds per-capture segment accumulation, ≤3 s final-result wait, error mapping to snackbars. Prerequisite ground for §4. 3 test files. |

## Live reproduction of the #313 failure (measured, not just read)

Run against the client compiled from each tree, with a plain TCP listener that
accepts and then stays silent — the shape of every real-world variant (hung
relay process, black-holed firewall/NAT, load balancer with a dead upstream):

| build | `RelayClient.connect()` outcome |
|---|---|
| upstream `main` | **never settles** (15 s deadline hit) → agent stranded; every later `/remote-pi …` command queues behind it, including `/remote-pi stop`; recovery requires restarting Pi |
| `reliability/pr313-handshake-timeout` | rejects after **10 006 ms**: `relay handshake timeout after 10000ms (no WS upgrade from <url>)` → ordinary, visible, retryable failure (and #128 then retries it with the 1 s→30 s ladder) |

Reproduce: `pnpm --dir pi-extension build && node pi-extension/scripts/repro-313-handshake-stall.mjs`
(exit 1 = bug present, 0 = client behaved). Details in
`docs/reliability-verification.md`.

### Deployment evidence from a live mesh (reported 2026-12-04)

A 7-agent fleet on one self-hosted relay reported the phone "keeps falling
offline" and a Pi that stopped seeing cross-PC peers until `/remote-pi stop` +
`start`. Relay ledger: **one continuous process, zero restarts** across the
window, health checks green, PC clients connected throughout. That rules out
relay restarts as the trigger and points at client-side reconnect behaviour and
Android background management — see the mobile-side failure model in
`docs/reliability-verification.md`, and the membership-poller fix below.

### Additional finding: the membership poller could be starved permanently

The same class of defect as #313 existed one layer up. `SelfRevoke` serialises
membership sweeps behind a single `sweepInFlight` promise with no deadline, so
**one** sweep that never settles (a topology consumer that dropped the frame
mid-await, a hung storage read) starves every later sweep for the life of the
process — the cross-PC roster can never refresh, and only a stop/start brings it
back. Fixed in `reliability/poller-stall-guard`: a sweep past its stall budget
(default `max(2 × interval, 30 s)`) is abandoned, its late publications are
ignored (generation guard), and the next tick starts a fresh sweep. Regression
tests: a wedged callback no longer blocks later sweeps, and a transient fetch
failure recovers without a restart.

## Integration plan (summary; full plan in `docs/integration-plan.md`)

1. One modular branch per PR (rebased on upstream `main`) so each can be contributed upstream
   independently; `community/main` aggregates them, then carries the Material 3 UI and the
   Triggered Whisper IME integration.
2. Upstream-contribution package = the three pi-extension reliability PRs (#313, #128, #189)
   plus app-side #310/#332 — kept free of UI changes by construction.
3. Regression tests ship with each patch; run `pnpm test` (pi-extension) and `flutter test` (app).

## License boundaries

- Upstream remote_pi: **MIT**. Triggered Whisper (ekg/triggered-whisper): **GPLv3**.
- GPLv3 code must **not** be mixed into the MIT app. Our integration uses Triggered Whisper as
  an **independently installed Android IME** communicating over `InputConnection.commitContent` /
  `commitText` and IME *private commands* (`sendAppPrivateCommand`/`onAppPrivateCommand`) — an
  OS-level IPC boundary with no copied code, which keeps the MIT app a "work that uses" the GPL
  work rather than a derivative of it. Any patch we make to Triggered Whisper stays in its own
  GPLv3 repo/branch, attributed, under GPLv3.
