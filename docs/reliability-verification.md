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

Totals at the time of writing: **pi-extension 815 passed / 3 skipped**
(`pnpm typecheck` clean), **Flutter app 603 passed** (`flutter analyze` clean
apart from pre-existing informational lints).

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
