# Upstreaming policy for this fork

Recorded after a real misstep (2026-12-04), so it does not repeat.

## Rule

**Account-level actions require explicit human approval — once, in so many
words.** Preparing everything is always allowed; triggering is not.

| action | who decides |
|---|---|
| committing on local branches, running tests, building APKs, writing docs | the agent, freely |
| preparing a bundle / patch series / exact push commands | the agent, freely |
| creating a fork under someone's GitHub identity | **the human, explicitly** |
| pushing branches to that fork | **the human, explicitly** |
| opening PRs against upstream | **the human, explicitly, per PR or per batch** |
| deleting or changing the visibility of a published repo | **the human, explicitly** |

"Asked for a reviewable URL" is *not* approval to publish under someone's
account: a URL request and an account-level publication are different risk
classes. The correct sequence is: prepare → ask once → wait → act.

## Operator decision (2026-12-04)

**Keep the fork public.** `ekg/remote_pi` stays as-is: no visibility change, no
deletion. Recorded here so this document reflects the real state rather than
the pending one.

Still requiring explicit approval, and still not done:

* no pull requests have been opened against `jacobaraujo7/remote_pi`;
* publishing a *new* repository, or pushing to `triggered-whisper`'s upstream,
  would need the same approval again.

## State as of writing

* Fork `ekg/remote_pi` exists and is **public**: 12 branches
  (`community/main` + 6 PR branches + poller-stall-guard + reconnect-on-resume +
  sound-level test fix + Material 3 UI + IME voice).
* **No pull requests have been opened against `jacobaraujo7/remote_pi`** and none
  will be without explicit approval.
* Undo, if the operator prefers:
  * delete: `gh repo delete ekg/remote_pi --yes`
  * private: `gh repo edit ekg/remote_pi --visibility private --accept-visibility-change-consequences`
* A complete offline copy exists in `dist/review/` (git bundle + 18-patch series),
  so it works even with the fork removed.

## Opening the PRs (only after approval)

Branches are compare-ready; each `reliability/*` and `app/*` branch contains no
UI changes, by design, so it can go upstream on its own:

```bash
# one example; same pattern for pr128, pr189, pr290, pr310, app/pr332
gh pr create --repo jacobaraujo7/remote_pi \
  --head ekg:reliability/pr313-handshake-timeout \
  --title "fix(pi-extension): bound the relay WS handshake so a stalled connect can't strand the agent" \
  --body-file <(sed -n '/^## What/,/^## Tests/p' docs/reliability-verification.md)
```

Fork-only branches (`ui/material3-redesign`, `voice/triggered-whisper-ime`,
`reliability/reconnect-on-resume`) are **not** proposed upstream as-is; they can
be split later if the maintainers want them.
