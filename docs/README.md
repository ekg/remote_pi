# Remote Pi community fork — documentation

| document | what it covers |
|---|---|
| [fork-survey-report.md](fork-survey-report.md) | survey of all 146 upstream forks (83 enumerated via the GitHub API, 19 divergent), categorised changes, and the six target PRs (#313, #128, #310, #290, #189, #332) with status, dependencies and verdicts |
| [integration-plan.md](integration-plan.md) | branch layout, integration order, the reliability hardening list, and the UI/voice phases |
| [reliability-verification.md](reliability-verification.md) | the live #313 stall reproduction (unpatched vs patched), the 11-case reliability test suite, and what is still not automated |
| [upstreaming.md](upstreaming.md) | policy for account-level actions (forks, pushes, PRs) and the current state of upstream proposals |
| [voice-integration.md](voice-integration.md) | the Triggered Whisper IME protocol (private commands + state broadcasts), transcript insertion, and the MIT↔GPLv3 licence boundary |

Build output and install instructions: [`../dist/README.md`](../dist/README.md).

## Branch layout

```
main                                    upstream jacobaraujo7/remote_pi (3d66d4af)
├── reliability/pr313-handshake-timeout           ← upstreamable as-is
├── reliability/pr128-initial-connect-retry       ← upstreamable as-is
├── reliability/pr189-bridge-attach-retry         ← upstreamable as-is
├── reliability/pr290-restore-saved-session-history
├── reliability/pr310-finalize-streaming-on-turn-end
├── app/pr332-voice-transcript-segments
├── fix/soundlevelscale-host-agnostic
├── reliability/reconnect-on-resume               ← fork-only (Android backgrounding)
├── ui/material3-redesign                         ← fork-only
├── voice/triggered-whisper-ime                   ← fork-only (app side)
└── community/main                                ← all of the above; the APK is built from here
```

Every PR patch is a separate branch with **no UI changes**, so it can be opened
upstream independently. `community/main` is the aggregate.

Triggered Whisper's GPLv3 patch lives in its own repository:
`ekg/triggered-whisper`, branch `remote-pi-private-commands`.
