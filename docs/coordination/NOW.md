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
| b32: requesters can upload their own receipts (red list) | Claude, ChatGPT 2nd review | #221, `db/b32-receipt-upload` | review | applied 23 Dec (`20261223205717`) after the spec verdict at `c63a301`; record PR: ChatGPT review, then MD merge; final check: the Kado site manager uploads the APC-PR-00188/00189 receipts |
| b31: official contact details on every PDF and screen (light) | Claude (fallback build), ChatGPT (review) | #217 | done | merged 21 Dec at `1d97de4` (ChatGPT verdict); Vercel deploy success. Open, outside b31: login inputs and "Forgot Password?" are under 44px at 360px |
| Client registers (Bali Grove, Kado) + AGENTS.md v1.4 | Claude (writer), ChatGPT (review) | `docs/client-registers` | review | ChatGPT reviews; MD merges; MD to check the Kado register's unknowns |
| b33: Life Camp non-labour payment requests from the bank trace; 00199 to Kado; 00167 off the diesel fund (red list) | Claude, ChatGPT 2nd review | #223 | review | spec v6 (29 Dec) after ChatGPT's v5 reviews at `15288e8`: 00199/00167 guarded both ways, supplier/vehicle expense links, seal checked inside the pins migration, access boundary corrected, summary/00187 gate. Rolled-back test of the committed files passed (S0–S0c and 25 scenarios); it confirms 00187 enters the accountant's summary once the reminders clear. MD decided categories (25 Dec), funds, reminders, diesel and the pins design (29 Dec). Next: test run, ChatGPT review of v6, then MD go-ahead (pins migration, seal check, b33). ChatGPT v6 verdict 30 Dec: changes needed, one blocking (writers queued during B), fixed by a writer pause and a post-commit check of all 14 requests and expenses (₦633,750). MD 30 Dec: v6 is the last review round (blocking findings fixed, non-blocking accepted in writing); apply after 31 Dec 16:40 Lagos (00187 leaves the summary). DOXIX login stays active (MD 29 Dec). Next after b33: "record a past payment" step for the backlog |
| b33 left as they are (not recorded as paid) | MD, Claude | — | blocked | 00187 diesel ₦113,400 (funded; possible duplicate of 00183); 00163 solar light ₦85,000, 00173 bolts ₦3,500, 00180 Lexus fuel ₦30,000, 00200 Lexus fuel ₦35,000: no bank match yet |
| b34: Life Camp labour — reconcile rosters with payments and link via `record_wages_paid_outside` (red list) | Claude, ChatGPT 2nd review | — | blocked | waits for Kayode's answers (7 Dec ₦198k, 10 Dec ₦132k, 17–18 Nov roster ₦66k vs ₦44.5k paid; days in 00195/00205); MD's email to him drafted 29 Dec |
| Old Dutse approvals sheet (84 items) | ICO | — | doing | marks paid / not paid; then Claude records them |
