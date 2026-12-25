# b33 — Life Camp payment requests: record the paid non-labour requests from the bank trace

**Path:** red list (AGENTS.md §5: bulk correction of financial records; expense posting on disbursement)  
**Writer:** Claude (database) · **Reviewer / second review:** ChatGPT, before the change is applied  
**Branch:** `task/b33-lifecamp-pr-correction` · no app (Codex) work  
**Version 2 (24 Dec 2026)**, after ChatGPT's review of v1 at 916b6c2. v1 proposed a new "posts no expense" flag and deleting two labour expenses; both are **dropped** (see "Labour: moved out of b33").

## Goal (MD's words)

"Let clean up bilaad bali grove records and spv ledger and account … trace and confirm each expense made to life camp." The bank trace for Life Camp is complete to 23 Dec 2026 (Life Camp cost-trace sheet; register `docs/registers/bali-grove-bilaad.md` §8). Most Life Camp payment requests still show approved, not paid. MD, 23 Dec: correct them through a spec.

## Scope of v2

1. Mark 12 **non-labour** Life Camp requests paid (`disbursed`), with source account and transaction date from the bank trace, so each posts its expense once through the existing trigger.
2. Set the expense category on 5 of them first (mapping approved by the MD, 25 Dec), so no new expense is uncategorised and each one counts as an SPV site cost.
3. Move APC-PR-00199 (₦88,000 engine oil, already disbursed) from Life Camp to Kado (MD, 23 Dec).

No trigger, function, column, grant or policy changes. No deletes.

## Labour: moved out of b33

The app already has the right mechanism (master plan §13, b28): `record_wages_paid_outside` links roster days to a disbursed request; `sync_expense_from_roster` then removes the roster expense, so the request's expense carries the cost. It requires the linked roster total to equal the amount paid. Life Camp's labour cannot be linked yet:
- 17 and 18 Nov: rosters ₦66,000 each; payments (APC-PR-00166/00165) ₦44,500 each. The rosters or the payments must be reconciled first.
- 7 Dec ₦198,000 and 10 Dec ₦132,000 (no request) are with Kayode (ICO) to say which days they covered.
- APC-PR-00195 / 00205 (3 days each) need their exact roster days.

So the six labour requests (00164, 00165, 00166, 00168, 00195, 00205) stay **exactly as they are**, including the two expenses already posted by 00165/00166. Until reconciled, Life Camp labour in the app may be overstated by up to ₦89,000 (17–18 Nov); the cost-trace sheet uses bank amounts. A later task (b34) will reconcile rosters with Kayode's answers and link them with `record_wages_paid_outside`.

## Database contract (verified live, 24 Dec)

Tables/columns (checked with `pg_attribute`): `payment_requests` (`id, reference, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, supplier_id, payee_account_number, disbursement_method, paid_to_requester, order_item_id, client_fund`), `expenses` (`payment_request_id` unique), `payment_request_audit` (`payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason`; no check constraint on `action`), `notifications` (`recipient_id, type, title, related_table, related_id, read_at`), `bank_accounts`, `expense_categories`, `stock_movements`.

Triggers on `payment_requests` that fire on these updates (all read live): `payment_request_guard` (status writes need `app.payment_request_guard = 'on'`), `create_expense_on_disbursement` (inserts the expense on reaching `disbursed`, amount = request amount, date = `transaction_date`), `fn_notify_payment_request` (on `funded`: accountant `action_required` "ready to disburse"; on `disbursed`: requester notice), `fn_pr_close_when_delivered` (closes only with a stock-in linked to the request — none exists for these 12), `fn_pr_own_account` (evidence due date only when `paid_to_requester` — false for all 12), `fn_resync_pr_expense_site`, `fn_payment_request_default_client_fund`.

Prerequisites checked for the 12: all `md_approved`, `bank_transfer`, vendor or payee account present, `paid_to_requester` false, no `order_item_id`, no linked stock movement, no expense yet, `bank_account_id` and `transaction_date` null.

### The 12 requests

Source account for all: "Abuja Precast Concrete Ltd – Amantelcom Ventures" (Moniepoint), `bank_accounts.id = c93f16c4-d13b-4984-a13f-f8ada3751d24`. Transaction date = bank date. Bank amount = request amount + ₦20 transfer fee; the request amount is not changed.

| Request | Amount | Category now → set | Bank date |
| --- | --- | --- | --- |
| APC-PR-00161 plumbing items and transport (for watering blocks) | 9,500 | none → **Machine Maintenance** (interim) | 21 Nov |
| APC-PR-00169 diesel 30 L, generator | 57,900 | Raw Materials → **Production Fuel** | 19 Nov |
| APC-PR-00177 2 contactors, 4 m hose | 42,000 | none → **Machine Maintenance** | 2 Dec |
| APC-PR-00178 water tank, plate, gasket, belt, welding | 50,800 | none → **Machine Maintenance** | 1 Dec |
| APC-PR-00179 2 shovels (filling buckets in production) | 13,500 | none → **Machine Maintenance** (interim) | 1 Dec |
| APC-PR-00181 diesel 30 L | 56,700 | Production Fuel | 2 Dec |
| APC-PR-00183 diesel 60 L | 113,400 | Production Fuel | 6 Dec |
| APC-PR-00197 cutting disc, filing machine hire | 5,000 | Machine Maintenance | 15 Dec |
| APC-PR-00198 5 L diesel for fixing mould | 9,450 | Machine Maintenance | 15 Dec |
| APC-PR-00201 mould repair | 40,000 | Machine Maintenance | 15 Dec |
| APC-PR-00202 diesel 30 L | 59,600 | Production Fuel | 16 Dec |
| APC-PR-00203 Lexus fuel, mould to Dei-Dei | 30,000 | Machine Maintenance (mould logistics, MD) | 16 Dec |
| **Total** | **487,850** | | |

**Category mapping approved by the MD, 25 Dec 2026.** Diesel used in production is Production Fuel (Raw Materials is for cement, dust and 3/8). Contactors, generator diesel tank, plate, gasket and welding are Machine Maintenance. Plumbing (watering blocks) and shovels (filling buckets) are production tools and consumables; the app has no such heading, so they go under Machine Maintenance **for now** and move to a new "Production tools & consumables" heading once it exists (follow-up task: add the heading and add it to Term Sheet V2's deductible list). All chosen categories are in Term Sheet V2's deductible list, so the costs count in the Life Camp SPV.

### Migration `b33_lifecamp_pr_backfill` (one transaction)

1. **Preconditions — abort on any drift:** exactly these 12 references exist, all at site LIFECAMP-BIL, status `md_approved`, amounts as in the table, `bank_account_id` null, no expense with their `payment_request_id`, no linked stock movement, `paid_to_requester` false; APC-PR-00199 is `disbursed`, ₦88,000, site LIFECAMP-BIL, one linked expense of ₦88,000 at LIFECAMP-BIL. Locks the 13 rows `for update`.
2. **Fields before status:** set `expense_category_id` (rows 1–5), `bank_account_id`, `transaction_date` on the 12. The date is set before disbursement so the expense takes the bank date.
3. **Status, mirroring `advance_payment_request`:** for each request, with `app.payment_request_guard` on, `md_approved → funded → disbursed`, guard reset off. One audit row per step (24 rows): `actor_id` null, `actor_name` "Backfill b33 (Claude, on MD go-ahead <date>)", `actor_role` null, actions `mark_funded` / `mark_disbursed`, reason "Paid <bank date> from Moniepoint (Amantelcom); recorded from the Life Camp bank trace, b33". Nothing is closed.
4. **Notifications:** the steps create 12 accountant "ready to disburse" (`action_required`) and 12 requester "paid out" notices. The 12 `action_required` rows are set `read_at = now()` in the same transaction, so no email goes out and nobody is asked to pay an already-paid request. Requester notices are left (they are true). **Before applying, Claude confirms how the email sweep selects rows**; if it does not skip rows with `read_at` set, those 12 rows are deleted instead, and the spec is updated.
5. **APC-PR-00199 to Kado:** update `site_id` to KADO-SEQ; `fn_resync_pr_expense_site` moves its expense. Assert status, amount, date, category and `client_fund` unchanged. Audit row: action `site_correction`, old/new status `disbursed`, reason "Engine oil was for Kado (MD, 23 Dec), b33".
6. **Postconditions — abort if not met:** see Tests.

Undo file `b33.undo.sql`: restores the 12 to `md_approved` with null bank/date and original categories, deletes the 12 expenses created by this migration (selected by `payment_request_id` and `ingestion_source = 'payment_request'` and created in this migration's transaction time), moves 00199 back, and adds a reversal audit row for each. The undo is itself an MD-approved step; it is not run without his go-ahead.

## Tests (rolled-back `DO` block, AGENTS.md §7)

Run the migration body in one block ending `raise exception 'TEST_RESULTS %'`, and check:
- the 12 are `disbursed`, with bank and date; categories as in the table;
- exactly 12 new expenses, ₦487,850, each `site_id` LIFECAMP-BIL, `expense_date` = bank date, category as set, `ingestion_source = 'payment_request'`;
- Life Camp expenses after: payment_request 17 rows ₦662,250 (5 existing ₦175,400 after 00199 leaves + 12 new ₦487,850); roster labour unchanged, 27 rows ₦1,704,000;
- APC-PR-00199's expense is at KADO-SEQ; Kado's expense total rises by exactly ₦88,000;
- 25 new audit rows (24 status steps + 1 site correction); no request `closed`;
- 12 accountant `action_required` notifications, all with `read_at` set; 12 requester notices;
- nothing else changes: before/after row counts and totals for `payment_requests`, `expenses`, `payment_request_audit`, `daily_roster`, `stock_movements` outside these 13 requests;
- first, check for effects that survive a rollback (sequences, outbound mail, `net` requests): report any found before applying.
- Ordinary path unchanged: a test request disbursed through `advance_payment_request` (impersonated MD) still posts its expense.

## Affected roles

No role, RLS, grant or function change. Screens reading these rows (Payment Requests, Expenses, site cost view) show new statuses. Final check: the MD opens Life Camp's payment requests and site cost view on production after applying, for real work only.

## Left as they are (listed so nothing is lost)

| Request | Amount | Why |
| --- | --- | --- |
| Labour: 00164, 00165, 00166, 00168, 00195, 00205 | — | b34, after Kayode's answers and roster reconciliation |
| APC-PR-00187 diesel 60 L | 113,400 (funded) | no second ₦113,420 payment found; possible duplicate of 00183 |
| APC-PR-00163 solar security light | 85,000 | no bank match |
| APC-PR-00173 bolts and nuts | 3,500 | no bank match |
| APC-PR-00180 Lexus fuel 1 Dec | 30,000 | no bank match; APCL running cost (MD) |
| APC-PR-00200 Lexus fuel 15 Dec | 35,000 | no bank match yet; mould logistics if found (MD) |

## Out of scope / do not touch

Rosters and labour requests; Kayode's open items; the left-as-is requests; closing any request; other sites' requests except moving 00199; the inter-site dust charge and the fee-on-delivery basis (separate spec); app code.

## Gates

1. ChatGPT second review of this v2 (red list).
2. Category mapping: approved by the MD, 25 Dec. MD go-ahead for the migration: pending, after the ChatGPT review.
3. Claude confirms the email sweep's selection (step 4); rolled-back test passes; Claude applies the tracked migration and records it in a `db/` PR (repo file md5 = live).
4. Read-only production check: statuses, expense totals and notifications as in Tests.

## Done when

The 12 requests are `disbursed` with bank and date and correct categories; Life Camp has 12 new expenses totalling ₦487,850; APC-PR-00199 and its expense sit at Kado; no email or "please pay" action went out; the `db/` record PR is merged; the left-as-is list stays on `NOW.md` until b34 and the MD's decisions.
