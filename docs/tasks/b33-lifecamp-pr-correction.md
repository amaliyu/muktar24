# b33 — Life Camp payment requests: record the paid non-labour requests from the bank trace

**Path:** red list (AGENTS.md §5: bulk correction of financial records; expense posting on disbursement)  
**Writer:** Claude (database) · **Reviewer / second review:** ChatGPT, before the change is applied  
**Branch:** `task/b33-lifecamp-pr-correction` · no app (Codex) work  
**Version 3 (29 Dec 2026)**, after ChatGPT's review of v2 at `1c1c194`. This version adds the migration SQL, the undo SQL and four rolled-back tests with their results, so the SQL can be reviewed together with the spec.

**Files:**
- `b33-lifecamp-pr-correction.sql`: the migration, a draft until applied;
- `b33-lifecamp-pr-correction.undo.sql`;
- `b33-lifecamp-pr-correction.test.sql`: generated from the two files above, with their bodies embedded unchanged.

Body md5 (the PL/pgSQL between the `do` quotes):
- migration: `b29bc7055437ed87e75c388e883dc8c5`;
- undo: `3d995fc99d657c2af9383c58b8069c85`.

## What changed since v2 (ChatGPT findings at 1c1c194)

| Finding | v3 |
| --- | --- |
| A. Arithmetic and the moving roster baseline | Fixed: Life Camp payment-request expenses go from 6 rows ₦263,400 to **17 rows ₦663,250**. The tests compare live before/after snapshots; nothing depends on a hard-coded roster total. Roster expense today: 30 rows ₦1,836,000, unchanged by b33 (test 1). |
| B. Client-fund side effect | **MD decision 29 Dec:** the four reclassified requests are **not** charged to Bilaad's operating fund. `client_fund` is set explicitly; the default trigger is not relied on. The SPV claim is qualified (see "SPV"). |
| C. Executable preconditions | Every precondition is now a check in the SQL, made under row locks. A repeat run aborts, and so does any drift (test 4). |
| D. Notifications | **MD decision 29 Dec:** the 30 obsolete reminders are marked read, not deleted. The accountant notices this change creates are found exactly (same transaction time) and marked read. Their count is derived from the number of active accountants. No email is queued (test 1). |
| E. Undo | Full undo SQL with preconditions, an exact before-state restore, notice handling and reversal audit rows. Tested together with the change in one rolled-back block (test 2). |
| F. Process | PR body, NOW row and master plan are corrected. MD decisions are recorded in the master plan ("b33 decisions"). b34 is marked red list. Gates below. |

## Goal (MD's words)

"Let clean up bilaad bali grove records and spv ledger and account … trace and confirm each expense made to life camp." The bank trace for Life Camp is complete to 23 Dec 2026 (Life Camp cost-trace sheet; register `docs/registers/bali-grove-bilaad.md` §8). Most Life Camp payment requests still show approved, not paid. MD, 23 Dec: correct them through a spec.

## Scope

1. Mark 12 **non-labour** Life Camp requests paid (`disbursed`), with source account and bank date. Each one posts its expense once, through the existing trigger, dated with the bank date.
2. Set the category on 5 of them first (MD, 25 Dec), and the client fund as decided (MD, 29 Dec).
3. Mark 30 obsolete reminders on these 12 as read (MD, 29 Dec).
4. Move APC-PR-00199 (₦88,000 engine oil, already disbursed) from Life Camp to Kado (MD, 23 Dec).

No trigger, function, column, grant or policy changes. **No deletes in the change itself.** The undo deletes the 12 expenses it reverses, and runs only with the MD's specific DELETE approval.

## Labour: not in b33 (b34, red list)

The app already has the mechanism (master plan §13, b28). `record_wages_paid_outside` links roster days to a disbursed request, and `sync_expense_from_roster` then removes the roster expense, so the request carries the cost. Life Camp's labour can't be linked yet:
- 17 and 18 Nov: the rosters are ₦66,000 each; the payments (00166/00165) are ₦44,500 each;
- 7 Dec ₦198,000 and 10 Dec ₦132,000 have no request;
- 00195 and 00205 each cover 3 days that aren't named.

Kayode has been asked which days these cover (MD's draft email, 29 Dec). The six labour requests (00164, 00165, 00166, 00168, 00195, 00205) and the two expenses already posted by 00165/00166 stay **exactly as they are**. b34 will reconcile and link them. It is red list and gets its own review and MD approval.

## The 12 requests

All are at LIFECAMP-BIL. The source account is "Abuja Precast Concrete Ltd – Amantelcom Ventures" (Moniepoint), `bank_accounts.id = c93f16c4-d13b-4984-a13f-f8ada3751d24`, which is active. Bank amount = request amount + ₦20 transfer fee; the request amount is not changed.

| Request | Amount | Category: now → set | Client fund: now → set | Bank date |
| --- | --- | --- | --- | --- |
| APC-PR-00161 plumbing and transport (watering blocks) | 9,500 | none → Machine Maintenance (interim) | operating → **none** | 21 Nov |
| APC-PR-00169 diesel 30 L, generator | 57,900 | Raw Materials → Production Fuel | diesel → diesel | 19 Nov |
| APC-PR-00177 2 contactors, 4 m hose | 42,000 | none → Machine Maintenance | operating → **none** | 2 Dec |
| APC-PR-00178 water tank, plate, gasket, belt, welding | 50,800 | none → Machine Maintenance | operating → **none** | 1 Dec |
| APC-PR-00179 2 shovels | 13,500 | none → Machine Maintenance (interim) | operating → **none** | 1 Dec |
| APC-PR-00181 diesel 30 L | 56,700 | Production Fuel | diesel | 2 Dec |
| APC-PR-00183 diesel 60 L | 113,400 | Production Fuel | diesel | 6 Dec |
| APC-PR-00197 cutting disc, filing machine hire | 5,000 | Machine Maintenance | none | 15 Dec |
| APC-PR-00198 5 L diesel for fixing mould | 9,450 | Machine Maintenance | none | 15 Dec |
| APC-PR-00201 mould repair | 40,000 | Machine Maintenance | none | 15 Dec |
| APC-PR-00202 diesel 30 L | 59,600 | Production Fuel | diesel | 16 Dec |
| APC-PR-00203 Lexus fuel, mould to Dei-Dei | 30,000 | Machine Maintenance (mould logistics, MD) | none | 16 Dec |
| **Total** | **487,850** | Production Fuel 4 rows ₦287,600; Machine Maintenance 8 rows ₦200,250 | | |

**Category mapping (MD, 25 Dec):**
- Production diesel is Production Fuel; Raw Materials is for cement, dust and 3/8".
- Contactors, the generator diesel tank, plate, gasket and welding are Machine Maintenance.
- Plumbing and shovels are production tools. They go under Machine Maintenance until a "Production tools & consumables" heading exists (follow-up).

**Client fund (MD, 29 Dec):** "Bilaad's costs are restricted to the addendum … Any other running cost, like fixing wheelbarrow, buying wheelbarrow, all those are the SPV's responsibility." So the four requests that were tagged to Bilaad's operating fund are set to none. Effect on Life Camp's disbursed spending by fund (test 1):
- diesel: ₦57,900 → ₦345,500 (+₦287,600, Addendum diesel);
- untagged: ₦88,000 → ₦200,250 (00199 leaves, +₦200,250 Machine Maintenance);
- operating: unchanged at ₦117,500.

**SPV:** Machine Maintenance and Production Fuel are in Term Sheet V2's deductible list. But Life Camp has **no `site_pool_terms` row** and no `ndc_periods`, and `compute_ndc_period` needs assigned terms. So these costs count in the SPV only once Life Camp's terms are assigned. That is a separate SPV setup task (terms, monthly reserve, depreciation; MD, 29 Dec), not part of b33. Kado has terms and no NDC periods.

## Database contract (verified live, 29 Dec)

- **Tables and columns** (checked with `pg_attribute`):
  - `payment_requests`: `id, reference, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, supplier_id, payee_account_number, disbursement_method, paid_to_requester, order_item_id, client_fund, evidence_due_on, purpose`;
  - `expenses`: `payment_request_id` is unique; `created_at` defaults to `now()`;
  - `payment_request_audit`: `created_at now()`; `action` has no check constraint;
  - `notifications`: `created_at now()`;
  - `email_alert_pending (notification_id, recipient_id, created_at)`;
  - `email_outbox`.

  Every id is `gen_random_uuid()`; no sequences are touched.
- **Triggers on `payment_requests` that these updates fire** (bodies read live):
  - `payment_request_guard`: status writes need `app.payment_request_guard = 'on'`;
  - `create_expense_on_disbursement`: inserts the expense on reaching `disbursed`, with `expense_date = coalesce(transaction_date, current_date)` and `ON CONFLICT (payment_request_id) DO NOTHING`;
  - `fn_notify_payment_request`:
    - `funded` → `fn_notify_role('accountant', 'action_required', 'Payment request ready to disburse')`, one notice per active primary accountant;
    - `disbursed` → the requester gets type `approved`, 'Your payment request was disbursed';
    - `md_approved` (undo only) → accountant 'Payment request ready to fund' plus requester info 'Your payment request was approved';
  - `fn_payment_request_default_client_fund`: keeps an explicit change; recomputes only when the fund is unchanged and was the default;
  - `fn_pr_close_when_delivered`: closes only with a stock-in linked to the request; none exists;
  - `fn_pr_own_account`: evidence date only when `paid_to_requester`, which is false for all 12;
  - `fn_resync_pr_expense_site`: moves the linked expense on a site change;
  - `fn_assigned_site_stamp` / `fn_assigned_site_check`: skip when `auth.uid()` is null, as in a migration;
  - `reject_inactive_expense_category`: both target categories exist once and are active;
  - `trg_zz_staff_task_pr_closed` and `trg_zz_pr_own_account_closed`: act on `closed` only.
- **Triggers on `notifications`:**
  - `fn_notifications_guard_update`: only `read_at` may change;
  - `fn_notification_email_alert`: queues `email_alert_pending` for `action_required` to active, email-confirmed staff;
  - `fn_log_deletion`.

  `run_alert_emails` first deletes pending rows whose notice is read, then sends. `run_daily_summary_emails` covers active users only. No trigger here makes a web request.
- **Kado** is `full_supply`, so `fn_default_client_fund` returns null there and 00199's fund stays null. **Life Camp** is `service_fee`.
- **Not repeated from the normal path:** `advance_payment_request` also adds the amount to a linked `order_items.cost_basis`. All 12 have `order_item_id` null, which is asserted.

## Migration `b33_lifecamp_pr_backfill` (`b33-lifecamp-pr-correction.sql`, one transaction)

1. **Preconditions, under `FOR UPDATE` locks on the 13 requests and the reminder rows.** Any drift aborts the whole change.
   - The request table is 12 rows, ₦487,850.
   - No audit row on the 13 mentions b33 (so a repeat run aborts).
   - Machine Maintenance, Production Fuel and Raw Materials each exist once and are active.
   - The source account is active, and both sites exist.
   - Each of the 12:
     - is at LIFECAMP-BIL, `md_approved`, with the amount as in the table;
     - is `bank_transfer`, with a vendor or payee account present (checked as true/false only);
     - is not paid to the requester; `order_item_id`, `bank_account_id`, `transaction_date` and `evidence_due_on` are null;
     - has exactly the "now" category and the "now" fund in the table.
   - The 12 have no expense and no stock movement.
   - 00199:
     - is `disbursed`, ₦88,000, at LIFECAMP-BIL, Machine Maintenance, dated 14 Dec, fund null;
     - has exactly one ₦88,000 Life Camp expense.
   - No non-voided `ndc_periods` row for Nov or Dec 2026 at Life Camp or Kado.
   - The obsolete reminders on the 12 are found by type, the three titles and unread. There are at most 30, and they are locked.
   - The number of active accountants is read, not assumed.
2. **Fields before status:**
   - category (5 rows) and client fund (4 rows), set explicitly;
   - `bank_account_id` and `transaction_date` (12 rows).
   - Asserted afterwards.
3. **Status, mirroring `advance_payment_request`,** for each request:
   - guard on, `md_approved → funded`, guard off, audit `mark_funded`;
   - guard on, `funded → disbursed`, guard off, audit `mark_disbursed`.
   - Audit rows (24): actor null, actor name `Backfill b33 (Claude, MD go-ahead)`, reason "Paid <bank date> from Moniepoint (Amantelcom); recorded from the Life Camp bank trace, b33". Nothing is closed.
4. **Accountant notices created by step 3:**
   - found by related request, title 'Payment request ready to disburse', unread, and `created_at` equal to this transaction's `now()`;
   - marked read;
   - their count must equal 12 × active accountants. That is 12 today; it is 0 if the MD has switched the DOXIX login off.
5. **Obsolete reminders:** marked read (`read_at` = transaction time), never deleted.
6. **00199 to Kado:**
   - `site_id` set to KADO-SEQ; `fn_resync_pr_expense_site` moves its expense;
   - audit `site_correction` (disbursed → disbursed), reason "Engine oil was for Kado (MD, 23 Dec 2026), b33".
7. **Postconditions (abort if not met):**
   - the 12 are disbursed, with bank, date, site, category and fund as intended, no evidence date, ₦487,850;
   - exactly 12 new expenses (one per request) at Life Camp, each with the request amount, the bank date and the new category, status `approved`, source `payment_request`, created in this transaction;
   - 00199 and its expense are at Kado, with status, amount, date and fund unchanged;
   - 25 audit rows;
   - no request closed;
   - no unread `action_required` notice was created;
   - no pending email exists for an unread new notice;
   - nothing was queued in `email_outbox`.

## Undo (`b33-lifecamp-pr-correction.undo.sql`)

Run only on the MD's instruction, with his **specific approval of the DELETE of the 12 expenses** (AGENTS.md §7).

1. **Find b33's transaction time** from its own 25 audit rows. They must all carry one time, or the undo aborts.
2. **Abort if anything changed since b33:**
   - any of the 12 is not exactly as b33 left it;
   - any audit row on the 13 is later than b33;
   - the 12 expenses are not exactly b33's (created at that time, unchanged);
   - a stock movement is linked;
   - an SPV month for Nov or Dec 2026 exists at either site;
   - 00199 or its expense is not at Kado as left;
   - the undo was already run.
3. **Delete the 12 expenses** (exact ids).
4. **Restore the 12.** With the guard on, set them back to `md_approved` with null bank and date and the original category and fund. Add a `b33_undo` audit row for each.
5. **Notices:**
   - those the undo itself creates (accountant 'ready to fund' × active accountants, and requester 'approved') are marked read;
   - b33's 12 "paid out" notices are marked read, since they are no longer true;
   - the reminders b33 marked read are set back to unread.
6. **00199 goes back to Life Camp,** with an audit row.
7. **b33's 25 audit rows are kept**; 13 reversal rows are added.
8. **Postconditions:** the before-state b33 checked for, and nothing unread or emailed.

## Tests (`b33-lifecamp-pr-correction.test.sql`; each block ends with `raise exception 'TEST_RESULTS %'`, so nothing is kept)

**Before testing:**
- every id is `gen_random_uuid()`, so no sequence moves;
- `net.http_request_queue` was 0 before and after;
- nothing reached `email_outbox`.

So nothing survives the rollback. All four were run on 29 Dec, as `postgres` (which bypasses RLS), with the bodies above.

**Test 1, the change on its own.** Every check inside the change passed. Before → after:

| Check | Before | After |
| --- | --- | --- |
| Life Camp payment-request expenses | 6 rows ₦263,400 | **17 rows ₦663,250** |
| Life Camp roster expenses | 30 rows ₦1,836,000 | unchanged |
| Kado expenses | 38 rows ₦2,098,000 | 39 rows ₦2,186,000 (+00199) |
| All expenses | 732 rows ₦33,833,033 | 744 rows ₦34,320,883 (+12, +₦487,850) |
| Audit rows | 454 | 479 (+25) |
| Obsolete reminders unread | 30 | 0 |

- The md5 of every earlier expense row except 00199's is unchanged.
- The md5 of every other payment request is unchanged.
- The md5 of every other notification is unchanged.
- Unchanged: stock movements, `order_items.cost_basis`, `email_outbox` and the web-request queue.
- New notices:
  - 12 accountant 'ready to disburse', all read;
  - 12 requester 'disbursed' (type `approved`), unread.
- Pending emails for unread new notices: 0.

**Test 2, the change and then the undo, in one rolled-back transaction.** All of these came back true:
- the 13 requests were restored (md5 equal to before);
- other requests were unchanged;
- expense counts and totals (all, Life Camp, Kado) were restored;
- earlier expense rows were unchanged;
- earlier notifications were unchanged;
- the 30 reminders were unread again.

Also:
- 38 audit rows remained (25 + 13);
- all 48 notices created were read;
- nothing went to `email_outbox`.

**Test 3, the ordinary path is unchanged.** As the MD (impersonated), `mark_funded` then `mark_disbursed` on 00161 still posted its expense. But it was dated **29 Dec (today)**, not the 21 Nov bank date, and it queued 1 accountant notice and 1 pending email. This is why b33 sets the date first and marks the notices read. It is also why paid requests are not recorded through the screens.

**Test 4, the guards:**
- run twice, the second run stops with "b33 abort: b33 has already been applied to one of these requests";
- with one amount changed, it stops with "b33 abort: 11 of 12 requests match the expected before-state".

**Not verified:**
- the bank statements and cost-trace sheet against the bank. The dates come from the MD's trace;
- real per-role API and screen behaviour, since the connector is `postgres`;
- the production state at apply time. Every precondition is re-checked then.

## Affected roles

No role, RLS, grant or function change. These screens show new statuses and costs:
- Payment Requests;
- Expenses;
- site cost views;
- the Bilaad client-fund statement.

**Final check:** after applying, the MD opens Life Camp's payment requests, its site cost view and the client-fund statement on production, for real work only. Until then the task stays open on `NOW.md`.

## Left as they are (listed so nothing is lost)

| Request | Amount | Why |
| --- | --- | --- |
| Labour: 00164, 00165, 00166, 00168, 00195, 00205 | — | b34 (red list), after Kayode's answers and roster reconciliation |
| APC-PR-00187 diesel 60 L | 113,400 (funded) | no second ₦113,420 payment found; possible duplicate of 00183 |
| APC-PR-00163 solar security light | 85,000 | no bank match |
| APC-PR-00173 bolts and nuts | 3,500 | no bank match |
| APC-PR-00180 Lexus fuel 1 Dec | 30,000 | no bank match; APCL running cost (MD) |
| APC-PR-00200 Lexus fuel 15 Dec | 35,000 | no bank match yet; mould logistics if found (MD) |

## Follow-ups (each its own task)

- **b34:** Life Camp labour reconciliation and linking (red list).
- **"Production tools & consumables" heading,** added to Term Sheet V2's deductible list; then move 00161 and 00179 to it.
- **Default client-fund rule** to follow the MD's 29 Dec rule (only Addendum items on Bilaad's funds). Also check the 9 other operating-tagged requests (₦492,000) against the Addendum.
- **Life Camp SPV setup:** terms, monthly reserve, depreciation.
- **"Record a past payment" step** (MD only; bank date and account; no prompts), so confirmed payments can be recorded without dating them today (MD, 29 Dec).
- **`create_expense_on_disbursement` is SECURITY DEFINER with no `search_path`** (unqualified `expenses`). This is an AGENTS §7 gap, left for the search-path task; b33 doesn't replace it.
- **MD action:** switch off the DOXIX CONSULTS login, so the app stops emailing them (MD, 29 Dec: "no email should be sent to Doxys").

## Out of scope / do not touch

- rosters and labour requests;
- the left-as-is requests;
- closing any request;
- other sites' requests, except moving 00199;
- the inter-site dust charge and the fee-on-delivery basis;
- app code.

## Gates

1. **ChatGPT second review** of v3: the spec, migration SQL, undo SQL and test results (red list).
2. **MD go-ahead** for the migration. Already decided by the MD:
   - category mapping (25 Dec);
   - client fund and reminders (29 Dec).

   The DELETE inside the undo needs its own approval, and only if the undo is ever run.
3. **Claude** re-runs the four tests just before applying, then applies the migration body unchanged with `apply_migration`. Claude records it in a `db/` PR: the repo file is byte-identical to live (md5 checked), with a dated master plan section.
4. **ChatGPT second review** of the record PR before it is "ready".
5. **Read-only production check:**
   - statuses, expense totals, notice states;
   - `email_outbox` unchanged.

   Then the MD's final check.

## Done when

- The 12 are `disbursed`, with bank, date, categories and funds as in the table.
- Life Camp has 12 new expenses totalling ₦487,850 on the bank dates.
- APC-PR-00199 and its expense are at Kado.
- The 30 reminders are read.
- No email or "please pay" action went out.
- The `db/` record PR is merged and the MD's final check is done.
- The left-as-is list stays on `NOW.md` until b34 and the MD's decisions.
