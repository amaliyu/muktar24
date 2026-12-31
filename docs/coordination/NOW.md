# NOW — APCL Manager board

Updated 23 Dec 2026 by Claude. One screen only; details live in the PRs. The owner updates a row when its state changes.
States: next · doing · review · ready · done · blocked.

| Task | Owner | Branch / PR | State | Next |
| --- | --- | --- | --- | --- |
| Setup step 2: rules file, board, superseded notes | Claude | #212 | done | merged 17 Dec at `cea18da` (ChatGPT verdict); production deploy ready |
| Reviewer login switched off (record) | Claude | #211 | done | merged 17 Dec; login verified off |
| Setup step 3: ChatGPT database/Vercel access to least privilege | MD | — | done | MD, 17 Dec: leave ChatGPT's connections as they are; "read-only" is stated in each review instruction (risk accepted: it still connects as `postgres`) |
| Setup step 4: database hardening (red list) | Claude, ChatGPT 2nd review | #213, #214 | done | applied 17 Dec (`20261217214421`); record #214 merged 17 Dec at `77c615c`; 18 Dec morning check clean (no permission errors, all API calls and cron runs succeeded) |
| Step 4 final role checks (spec "Affected roles") | MD, Claude | — | doing | `board_member` risk accepted by the MD on #214 (17 Dec); other roles by normal work; no step 4 error reported so far |
| Setup step 5: pilot (4 tasks or 2 weeks) | all | — | next | after steps 3–4 |
| Re-test rules-file auto-loading once `AGENTS.md` is on `main` | Claude, Codex | — | next | first pilot task. 17 Dec: Codex and a fresh Claude chat (repo cloned mid-task) did not load it (check-0); Claude's planning session in a local clone did, through `CLAUDE.md` (seen, not a controlled test) |
| Delete throwaway branch `task/check-0` | MD | — | next | after step 2 merges |
| Retire the durable reference (pending reconciliation) | ChatGPT, then MD | — | next | ChatGPT checks `DURABLE_REFERENCE_MAP.md` against `sources/`; "still applies" rows moved or dropped; MD agrees |
| Kado site manager couldn't reach the app (since 9 Dec) | MD | — | blocked | works on WiFi only (MD, 18 Dec); matches Airtel→Vercel failures reported since 9 Dec; MD to confirm his network; recommended: an MTN data SIM |
| b30a: Delivery fund for client sites — PARKED (MD 31 Dec) | Claude | #226 | parked | After two ChatGPT rounds (changes needed at `29ac7b3` and `09976ef`), the MD accepted parking it. The ₦744,042.02 goes into the existing funds instead, recorded by the MD in the app: diesel ₦540,397.17 and operating ₦203,644.85, approved 18 Dec and received 22 Dec (TAJ revenue). Next: MD records; Claude verifies read-only; then Life Camp delivery costs are tagged to those funds. Separate small follow-up: the client-fund pending/spent figures |
| b30b: invoices for client-funded costs issued from the app (red list) | Claude | #215, `task/b30` | parked | Parked by the MD on 30 Dec (split). ChatGPT's 21 Dec findings 1, 2 and 5 (numbering/PDF) stay open for when it resumes. Invoices are made outside the app meanwhile; the register is the record |
| b32: requesters can upload their own receipts (red list) | Claude, ChatGPT 2nd review | #221, `db/b32-receipt-upload` | review | applied 23 Dec (`20261223205717`) after the spec verdict at `c63a301`; record PR: ChatGPT review, then MD merge; final check: the Kado site manager uploads the APC-PR-00188/00189 receipts |
| b31: official contact details on every PDF and screen (light) | Claude (fallback build), ChatGPT (review) | #217 | done | merged 21 Dec at `1d97de4` (ChatGPT verdict); Vercel deploy success. Open, outside b31: login inputs and "Forgot Password?" are under 44px at 360px |
| Client registers (Bali Grove, Kado) + AGENTS.md v1.4 | Claude (writer), ChatGPT (review) | `docs/client-registers` | review | ChatGPT reviews; MD merges; MD to check the Kado register's unknowns |
| Old Dutse approvals sheet (84 items) | ICO | — | doing | marks paid / not paid; then Claude records them |
