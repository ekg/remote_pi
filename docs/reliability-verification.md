# Reliability verification

Phase 2 of the brief: connection reliability first. This file records what was
measured, how to re-run it, and what remains untested.

## Live reproduction of the #313 stall

Requirement: prove that a stalled WebSocket handshake is what strands the agent,
and that the patch converts it into an ordinary, retryable failure.

Method — no relay needed. A plain TCP listener that accepts and stays silent
models every real-world variant of the failure (hung relay process, black-holing
firewall/NAT, load balancer with a dead upstream). Run against the client
compiled from each tree:

```
$ pnpm --dir pi-extension build
$ node pi-extension/scripts/repro-313-handshake-stall.mjs
```

| build | result |
|---|---|
| upstream `main` (unpatched) | `PENDING (connect() never settled)` — 15 s deadline hit |
| `reliability/pr313-handshake-timeout` | `REJECTED after 10006ms: relay handshake timeout after 10000ms (no WS upgrade from ws://…)` |

Consequences of the unsettled promise, per the PR and confirmed by reading the
call path: `connect()` is awaited inside the `/remote-pi` command handler, and
hosts run extension commands serially, so *every* later command — including
`/remote-pi stop` — queues behind it. The agent stays half-up (mesh lock gone, no
relay socket). Recovery is a process restart. With the patch the failure is
visible and, together with #128, automatically retried with backoff.

## Automated coverage

`app/test/reliability/reconnect_reliability_test.dart` — 11 cases, brief §2:

| scenario | assertion |
|---|---|
| network transition | socket lost → `StatusRetrying` → new socket (not the dead one) → `StatusOnline` |
| relay restart | presence + rooms subscriptions are replayed on the new socket |
| stale socket | a socket that closes *after* being replaced never starts a retry loop |
| transient failures | the backoff ladder advances and the active peer is kept |
| Android background suspension | `reconnectNow()` collapses the backoff to one immediate attempt |
| zombie socket | a resume drops a half-open socket that still reports Online |
| no peer | resume is a no-op |
| submitted message, Pi has not echoed yet | survives the reconnect exactly once (pending row preserved) |
| submitted message, already echoed | not duplicated when the Pi replays its snapshot |
| relay restart mid-generation | streamed chunks accumulate across the gap and finalize into one message |
| reconnect during generation | the streaming bubble the user is watching is not blanked |

Plus the upstream PR test suites, which came with the patches:

| PR | tests |
|---|---|
| #313 handshake timeout | 3 (deadline rejects + terminates; pre-open close rejects; deadline cleared on open) |
| #128 initial-connect retry | 4 (retry after failure; backoff progresses; `RoomAlreadyOpenError` stays fatal; `/remote-pi stop` cancels the retry) |
| #189 bridge attach retry | 1 (promoted leader attaches without a peer reconnect event) |
| #290 restore saved history | 9 |
| #310 finalize on `turn_end` | 1 |
| #332 voice transcript segments | 3 files |
| poller stall guard (fork) | 2 (wedged sweep abandoned; transient fetch recovers) |

Totals at the time of writing: **pi-extension 817 passed / 3 skipped**
(`pnpm typecheck` clean), **Flutter app 603 passed** (`flutter analyze` clean
apart from pre-existing informational lints).

## Mobile-side failure model (Android)

Reported field symptom: a phone showed "keeps falling offline" for two hours
while the relay stayed up (one continuous process, zero restarts, health checks
green) and PC clients stayed connected. What the app can and cannot see:

1. **The relay being healthy says nothing about the phone's socket.** A mobile
   socket dies silently: after a Wi-Fi↔LTE handover, a NAT rebind, or a Doze
   freeze, the client's TCP connection is half-open. Neither side raises an
   error until a write fails or the OS keep-alive gives up (minutes). During
   that window the app still believes it is `StatusOnline`, and the relay still
   lists the peer leg — which is exactly why server-side "relay is fine" and
   client-side "I keep dropping" are both true at once.
2. **The app's timers do not run while the process is frozen.** Doze/app-standby
   suspends the isolate: the retry backoff, the 25 s protocol ping and the
   SendableTimer-based send backstop all stop firing. On resume the app wakes
   with a stale `StatusOnline` (or a stale `StatusRetrying` with up to 30 s left
   on the ladder) and no socket. Before this fork that state persisted until the
   timer happened to fire; `ConnectionManager.reconnectNow()` (wired to
   `AppLifecycleState.resumed`) now drops the untrusted channel and reconnects
   immediately, and resets the ladder to 1 s so a resume is never slower than a
   fresh start.
3. **Aggressive OEM battery management makes (2) routine.** OnePlus/Oppo/Xiaomi
   builds freeze backgrounded apps far more readily than stock Android, so a
   user who toggles away for a minute can return to a dead socket each time —
   the "repeatedly falls offline" pattern. The fix is app-side (reconnect on
   resume) plus, for users who want it, exempting the app from battery
   optimization; no relay change helps.
4. **What the app does not do:** it does not resume a *half-open* socket on a
   timer while backgrounded (Android does not reliably run timers then anyway);
   the app recovers on the next foreground transition, which is when the user
   can actually observe it.

Cross-check against the reported window: two hours of flaps with a stable relay
and connected PC clients matches (1)+(2)+(3), not a server fault, and not #313
(which wedges the *Pi-side* agent, and produces no phone-visible retries at all).

## Membership poller starvation (cross-PC roster staleness)

Same fleet reported a Pi that stopped seeing its cross-PC peers until
`/remote-pi stop` + `start`, again with no relay restart. `SelfRevoke` sweeps
every 60 s and serialises them behind one in-flight promise; a sweep that never
settles (consumer dropped the frame mid-await, hung storage read) starved the
poller permanently. Fixed in `reliability/poller-stall-guard`: a sweep past its
stall budget (`max(2 × interval, 30 s)`) is abandoned, its late publications are
ignored, and the next tick sweeps afresh. Covered by two regression tests.

## What is still not covered automatically

* **Real network transitions on hardware** — Wi-Fi↔LTE handover, airplane mode,
  captive portals. The unit tests model the socket dying, which is what the app
  observes; the OS-level causes are not simulated.
* **Real Android doze/background freezing** — `reconnectNow()` is exercised
  directly; the actual suspension is a device behaviour.
* **Multi-hour relay restarts under load** — the retry ladders are bounded and
  generation-guarded, but soak testing is not included.
* **Live device run of the APK** — the build machine has no KVM permission, so
  no emulator/device session; the APK is built, signed and inspected, and the UI
  is verified with real-font screenshot goldens instead.

## How to re-run everything

```bash
# pi-extension
pnpm --dir pi-extension typecheck && pnpm --dir pi-extension test
pnpm --dir pi-extension build && node pi-extension/scripts/repro-313-handshake-stall.mjs

# app
cd app && flutter test && flutter analyze
cd app && flutter test test/screenshots/redesign_screens_test.dart --update-goldens
```
