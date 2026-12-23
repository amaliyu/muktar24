# NOW — APCL Manager board

Updated 23 Dec 2026 by Claude. One screen only; details live in the PRs. The owner updates a row when its state changes.
States: next · doing · review · ready · done · blocked.

| Task | Owner | Branch / PR | State | Next |
| --- | --- | --- | --- | --- |
| Setup step 2: rules file, board, superseded notes | Claude | #212 | done | merged 17 Dec at `cea18da` (ChatGPT verdict); production deploy ready |
| Reviewer login switched off (record) | Claude | #211 | done | merged 17 Dec; login verified off |
| Setup step 3: ChatGPT database/Vercel access to least privilege | MD | — | done | MD, 17 Dec: leave ChatGPT's connections as they are; "read-only" is stated in each review instruction (risk accepted: it still connects as `postgres`) |
| Setup step 4: database hardening (red list) | Claude, ChatGPT 2nd review | `db/s4-hardening` | review | applied 17 Dec (`20261217214421`) after the spec verdict (#213) and the MD's go-ahead; record PR: ChatGPT review, then MD merge |
| Step 4 final role checks (spec "Affected roles") | MD, Claude | — | next | real work by each role within 2 working days of 17 Dec; Claude checks logs and counts read-only; `board_member` needs a real check or the MD's written acceptance |
| Setup step 5: pilot (4 tasks or 2 weeks) | all | — | next | after steps 3–4 |
| Re-test rules-file auto-loading once `AGENTS.md` is on `main` | Claude, Codex | — | next | first pilot task. 17 Dec: Codex and a fresh Claude chat (repo cloned mid-task) did not load it (check-0); Claude's planning session in a local clone did, through `CLAUDE.md` (seen, not a controlled test) |
| Delete throwaway branch `task/check-0` | MD | — | next | after step 2 merges |
| Retire the durable reference (pending reconciliation) | ChatGPT, then MD | — | next | ChatGPT checks `DURABLE_REFERENCE_MAP.md` against `sources/`; "still applies" rows moved or dropped; MD agrees |
| Kado site manager couldn't reach the app (since 9 Dec) | MD | — | blocked | confirm whether it's resolved; fix proposed: own app address |
| b31: official contact details on every PDF and screen (light) | Claude (fallback build), ChatGPT (review) | #217 | done | merged 21 Dec at `1d97de4` (ChatGPT verdict); Vercel deploy success. Open, outside b31: login inputs and "Forgot Password?" are under 44px at 360px |
| Client registers (Bali Grove, Kado) + AGENTS.md v1.4 | Claude (writer), ChatGPT (review) | `docs/client-registers` | review | ChatGPT reviews; MD merges; MD to check the Kado register's unknowns |
| Old Dutse approvals sheet (84 items) | ICO | — | doing | marks paid / not paid; then Claude records them |
