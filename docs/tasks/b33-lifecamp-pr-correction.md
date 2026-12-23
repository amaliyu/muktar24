# b33 — Life Camp payment requests: match the bank trace without double-counting labour

**Path:** red list (AGENTS.md §5: how money is posted — the disbursement posting trigger; bulk correction of financial records)  
**Writer:** Claude (database) · **Reviewer:** ChatGPT · **Second review (red list):** ChatGPT, before the change is applied  
**Branch:** `task/b33-lifecamp-pr-correction` · no app (Codex) work

## Goal (MD's words)

"Let clean up bilaad bali grove records and spv ledger and account … trace and confirm each expense made to life camp." The bank trace for Life Camp is complete to 23 Dec 2026 (Life Camp cost-trace sheet; register `docs/registers/bali-grove-bilaad.md` §8). The app's Life Camp payment requests still show most of them as approved or funded, not paid. MD, 23 Dec: correct them, as recommended, through a spec.

## Problem found (live, 23 Dec)

1. `create_expense_on_disbursement` posts an expense for every request that reaches `disbursed`. Labour is already posted from the daily rosters (Life Camp: 27 roster days, ₦1,704,000, `ingestion_source = 'daily_roster'`). AGENTS.md §10: "a roster paid through a payment request posts no cost of its own" — the trigger does not enforce this.
2. It has already happened: APC-PR-00165 and APC-PR-00166 (₦44,500 each, workers 18 and 17 Nov) are disbursed and each posted an expense, so ₦89,000 of Life Camp labour is counted twice today.
3. `advance_payment_request('mark_disbursed')` needs a source bank account for non-cash requests. None of the Life Camp requests below has one.
4. APC-PR-00199 (₦88,000 engine oil, disbursed) is Kado's, not Life Camp's (MD, 23 Dec).

## Database contract (proposed; verified against live 23 Dec)

Tables/columns used (checked with `pg_attribute`): `payment_requests` (`id, reference, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, supplier_id, payee_account_number, disbursement_method, purpose`), `expenses` (`payment_request_id` unique, `site_id`, `ingestion_source`, `category_id`), `payment_request_audit`, `bank_accounts`.

One tracked migration `b33_lifecamp_pr_correction`:

1. **Labour paid through a request posts no cost of its own.** Add `payment_requests.posts_no_expense boolean not null default false`. `create_expense_on_disbursement` skips the insert when `NEW.posts_no_expense`. Comment on the column cites AGENTS.md §10. No other behaviour changes; existing rows default to false.
2. **Remove the two duplicate labour expenses.** Set `posts_no_expense = true` on APC-PR-00164, 00165, 00166, 00168, 00195, 00205 (the six Life Camp labour requests). Delete the two expense rows whose `payment_request_id` is APC-PR-00165 and APC-PR-00166 (₦89,000), after recording both rows in full in the migration's notes. **This is a DELETE of financial rows: the MD is warned and must say yes to it specifically.** The roster expenses for 17 and 18 Nov stay.
3. **Mark paid from the trace.** For each request below, set `bank_account_id` and `transaction_date`, then move it to `disbursed` through the same steps as `advance_payment_request` (guard on, one audit row per step, reason "Backfill from Life Camp bank trace, MD go-ahead <date>, b33"). `funded` first where the request is `md_approved`. Statuses only move forward; nothing is closed (closing needs evidence, a separate step).
4. **Move APC-PR-00199 to Kado.** Update `site_id` to KADO-SEQ; `fn_resync_pr_expense_site` moves its expense with it.

Source account for every Moniepoint item: "Abuja Precast Concrete Ltd – Amantelcom Ventures" (Moniepoint), `c93f16c4-…`. Bank amounts include the ₦20 transfer fee; the request amount is not changed.

| Request | Amount | Status now | Bank match (date, account) | Action |
| --- | --- | --- | --- | --- |
| APC-PR-00161 plumbing items | 9,500 | md_approved | 21 Nov, Moniepoint 9,520 | disburse |
| APC-PR-00169 diesel 30 L | 57,900 | md_approved | 19 Nov, Moniepoint 57,920 | disburse |
| APC-PR-00177 contactors, hose | 42,000 | md_approved | 2 Dec, Moniepoint 42,020 | disburse |
| APC-PR-00178 tank, plate, gasket | 50,800 | md_approved | 1 Dec, Moniepoint 50,820 | disburse |
| APC-PR-00179 2 shovels | 13,500 | md_approved | 1 Dec, Moniepoint 13,520 | disburse |
| APC-PR-00181 diesel 30 L | 56,700 | md_approved | 2 Dec, Moniepoint 56,720 | disburse |
| APC-PR-00183 diesel 60 L | 113,400 | md_approved | 6 Dec, Moniepoint 113,420 | disburse |
| APC-PR-00197 cutting disc, hire | 5,000 | md_approved | 15 Dec, Moniepoint 5,020 | disburse |
| APC-PR-00198 diesel for mould | 9,450 | md_approved | 15 Dec, Moniepoint 9,470 | disburse |
| APC-PR-00201 mould repair (Mujahid) | 40,000 | md_approved | 15 Dec, Moniepoint 40,020 | disburse |
| APC-PR-00202 diesel 30 L | 59,600 | md_approved | 16 Dec, Moniepoint 59,620 | disburse |
| APC-PR-00203 Lexus fuel, mould to Dei-Dei | 30,000 | md_approved | 16 Dec, Moniepoint 30,020 | disburse (mould logistics, MD) |
| APC-PR-00195 workers, 3 days | 151,000 | md_approved | 14 Dec, Moniepoint 151,020 | disburse, no expense |
| APC-PR-00205 workers, 3 days | 107,000 | md_approved | 17 Dec, Moniepoint 107,020 | disburse, no expense |
| APC-PR-00165 / 00166 workers | 44,500 each | disbursed | 19 / 17 Nov, Moniepoint 44,520 | flag + delete duplicate expense |
| APC-PR-00199 engine oil | 88,000 | disbursed | — | move to Kado |

**Left as they are (MD to decide later; listed so nothing is lost):**

| Request | Amount | Why not |
| --- | --- | --- |
| APC-PR-00164 workers | 44,500 | no bank payment of that amount found; flagged `posts_no_expense` only |
| APC-PR-00168 workers | 66,000 | paid 22 Nov from the MD's personal Opay, not an APCL account; needs a decision on recording money the MD paid personally |
| APC-PR-00187 diesel 60 L | 113,400 (funded) | no second ₦113,420 payment found; possible duplicate of 00183 |
| APC-PR-00163 solar security light | 85,000 | no bank match |
| APC-PR-00173 bolts and nuts | 3,500 | no bank match |
| APC-PR-00180 Lexus fuel 1 Dec | 30,000 | no bank match; APCL running cost (MD) |
| APC-PR-00200 Lexus fuel 15 Dec | 35,000 | no bank match yet; mould logistics if found (MD) |

## Tests (rolled-back `DO` block, AGENTS.md §7)

Before applying, in one block ending `raise exception 'TEST_RESULTS %'`:
- a new request with `posts_no_expense = true` reaches `disbursed` with no expense row; one with `false` still gets its expense (regression);
- after the backfill: Life Camp expenses from `payment_request` = the 12 non-labour disbursements + 00162, 00167, 00174 (already disbursed); no expense for 00165, 00166, 00195, 00205; roster labour still ₦1,704,000;
- APC-PR-00199's expense has `site_id` = KADO-SEQ;
- one audit row per status step, with the b33 reason;
- nothing outside the listed requests changes (row counts and totals before/after for `payment_requests`, `expenses`, `payment_request_audit`).
- Check first for anything that survives a rollback (sequences): none expected; report it if found.

## Affected roles

No role, RLS or grant change. Screens that read these rows (Payment Requests, Expenses, site reports) show the new statuses. Final check: the MD opens Life Camp's payment requests and site cost view on production after applying, for real work only.

## Out of scope / do not touch

The roster rows; Kayode's open items (7 Dec ₦198,000, 10 Dec ₦132,000, Opay transfers); the left-as-is requests above; closing any request; other sites' requests; the inter-site dust charge to Kado and the fee-on-delivery basis (separate spec); the app code.

## Gates

1. ChatGPT second review of this spec (red list).
2. MD go-ahead for the migration, **including a specific yes to deleting the two duplicate expense rows (₦89,000)**.
3. Rolled-back test passes; then Claude applies the tracked migration and records it in a `db/` PR (repo file md5 = live).
4. Read-only production check: Life Camp request statuses and expense totals as in Tests.

## Done when

The 14 requests in the action table show `disbursed` with bank and date; labour is counted once (rosters only); APC-PR-00199 sits at Kado; the left-as-is list is recorded on `NOW.md` for the MD; the `db/` record PR is merged.
