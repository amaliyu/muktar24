# NOW — APCL Manager board

Updated 17 Dec 2026 by Claude. One screen only; details live in the PRs. The owner updates a row when its state changes.
States: next · doing · review · ready · done · blocked.

| Task | Owner | Branch / PR | State | Next |
| --- | --- | --- | --- | --- |
| Setup step 2: rules file, board, superseded notes | Claude | #212 | review | second-round map fixes made (v1.2); ChatGPT re-review of the new head, then MD merge |
| Reviewer login switched off (record) | Claude | #211 | done | merged 17 Dec; login verified off |
| Setup step 3: ChatGPT database/Vercel access to least privilege | MD, ChatGPT | — | next | MD go-ahead |
| Setup step 4: database hardening (red list) | Claude, ChatGPT 2nd review | — | next | MD go-ahead after step 3 |
| Setup step 5: pilot (4 tasks or 2 weeks) | all | — | next | after steps 3–4 |
| Re-test rules-file auto-loading once `AGENTS.md` is on `main` | Claude, Codex | — | next | first pilot task. 17 Dec: Codex and a fresh Claude chat (repo cloned mid-task) did not load it (check-0); Claude's planning session in a local clone did, through `CLAUDE.md` (seen, not a controlled test) |
| Delete throwaway branch `task/check-0` | MD | — | next | after step 2 merges |
| Retire the durable reference (pending reconciliation) | ChatGPT, then MD | — | next | ChatGPT checks `DURABLE_REFERENCE_MAP.md` against `sources/`; "still applies" rows moved or dropped; MD agrees |
| Kado site manager couldn't reach the app (since 9 Dec) | MD | — | blocked | confirm whether it's resolved; fix proposed: own app address |
| Old Dutse approvals sheet (84 items) | ICO | — | doing | marks paid / not paid; then Claude records them |
