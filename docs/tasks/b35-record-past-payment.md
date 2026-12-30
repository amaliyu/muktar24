# b35 — Record a past payment (MD only, record-only, no Undo)

**Path:** red list (AGENTS.md §5: payment approval chain, how money is posted)  
**Writer:** Claude (database) · Codex (screen) · **Reviewer:** Claude (app PR) · **Second review (red list):** ChatGPT  
**Branch:** `task/b35-record-past-payment` → implementation on `codex/b35-record-past-payment`  
**PARKED (MD, 30 Dec 2026).** The backlog is cleared in reviewed batches instead (b37); see the master plan. This spec is kept as a reference for a possible later bank-line-based version. ChatGPT's review of v2 at `0fa9c6f` (changes needed) is on PR #224.

**Version 2 (30 Dec 2026).** No database change was made. v1 was reviewed by ChatGPT at `9bd72c1` (changes needed, 10 blocking findings). v2 answers them below.

## Goal (MD's words)

> "Any payment we've already paid for that you can trace, either by my instruction of saying they have been paid for already or you have seen them in all the bank statement, then you have to enter them as paid." (MD, voice, 29 Dec)

**Why it is needed.** 122 requests (about ₦18.5m, live 30 Dec) sit as "approved, waiting to be paid", but many were paid by bank transfer outside the app. This causes three problems:
- the accountant is still prompted to pay them, which risks paying twice;
- their cost is missing from the accounts;
- nobody can see what is really still owed.

Marking them through the normal screens dates the cost today and prompts the accountant (b33 test S3).

**v2 in one line (MD, 30 Dec):** record-only, with no Undo button. The step refuses every case it cannot prove safe. Refused cases go to Claude's checked list, which leads to a reviewed one-off fix like b33, or to b34 for wages.

## What changed in v2

| ChatGPT finding (v1 at `9bd72c1`) | v2 answer |
| --- | --- |
| 1 Prove the independent approval | The approval chain is checked under lock since the last return to draft. The ICO approver must differ from the MD and from the requester, and the steps are appended in order with distinct timestamps. See check 8 |
| 2 Costs under other IDs; bind confirmation | Possible duplicates are refused (check 15). A bank reference and debit amount are required, and a debit cannot be over-allocated (check 13). The confirmation is bound to the amount, site, payee and approval version (check 16). b33's 12 are refused (check 3) |
| 3 Wage linking, both directions | Wage-looking requests are refused and routed to b34 (check 7). A new trigger stops any roster being linked later to a recorded payment |
| 4 Read notices still say "Action required" | The accountant's "ready to fund/disburse" notices are suppressed at source for this operation only. Old action notices on the request are deleted (each copied to `deletion_log` by the existing trigger) and replaced by one **info** notice: "Already paid — nothing to fund or pay". Undo parts: N/A |
| 5 Email boundary, evidence exception | Locks `email_alert_pending` so alert runs serialise. Refused during the morning summary window. Paid-to-requester requests are refused (check 4). The limit for email already sent is stated for MD acceptance. Undo parts: N/A |
| 6 Serialise the SPV check | One per-site lock is shared with `compute_ndc_period` (a one-line change). Refused if any non-voided SPV month exists at or after the paid month (check 17) |
| 7 What can be undone | **No Undo.** A protected record (`past_payment_records`) is the marker, not reason text. The expense is verified after posting (postconditions) |
| 8 Link race | N/A without Undo. Later receipts and bank matches on a recorded payment are wanted. Roster links are blocked (finding 3) |
| 9 Keep the posted cost locked | Lock triggers on the request and its expense. The expense has an FK with ON DELETE RESTRICT. Query, edit and delete are refused in the database and hidden on screen. Order items are refused, so `cost_basis` is never touched |
| 10 Final fund and status | The fund is a parameter: set after the category and asserted at the end. The bank account and the client fund are separate fields. Stock auto-close cases are refused. The screen reloads the real status and uses a server check for eligibility |
| Non-blocking A/C | The requester = ICO approver case is refused. A real reason is required (no prefilled default). The "Others" category needs a note. Cash is out of v1 |
| Non-blocking G | SECURITY DEFINER, `search_path = public, pg_temp`. The first statement refuses unless `get_user_role() = 'md'` (NULL refuses). EXECUTE is revoked from public, anon and service_role. The screen checks `userProfile.role === 'md'`. The audit shows only a safe account label; the bank reference sits in the restricted table |
| Non-blocking H | Full test list, named final checkers, pre-apply SQL review and a rollback plan (below) |

## Database contract

### Existing, verified live (30 Dec)

- **`advance_payment_request`** (SECURITY DEFINER):
  - its `md_approve`, `mark_funded` and `mark_disbursed` check roles, not identities;
  - `mark_disbursed` needs a supplier or payee account unless cash;
  - it adds to `order_items.cost_basis` on disbursal;
  - `query` is allowed on any `disbursed` request, for ICO or accountant.

  **b35 does not call it.** It does its own guarded steps, the same way b33 does.
- **Triggers on `payment_requests`:**
  - `create_expense_on_disbursement`: one expense dated `coalesce(transaction_date, current_date)`, ON CONFLICT (payment_request_id) DO NOTHING;
  - `fn_notify_payment_request`: md_approved → accountant 'ready to fund' (`action_required`) plus requester info; funded → accountant 'ready to disburse'; disbursed → requester 'was disbursed' (type `approved`);
  - `fn_payment_request_default_client_fund`: follows category, site or purpose changes while the fund is still the automatic value;
  - `fn_pr_close_when_delivered`: auto-closes on disbursal if inbound stock and a stock category;
  - `fn_pr_own_account`: evidence is due `lagos_today()+4`;
  - `payment_request_guard`, `reject_inactive_expense_category` ("Others" needs `category_other_note`), the site-lock triggers;
  - check `payment_requests_payee_identified` (supplier or payee name).
- **Notifications:**
  - `fn_notifications_guard_update` allows only `read_at` to change;
  - deleting a notification is logged to `deletion_log` (`fn_log_deletion`) and cascades its `email_alert_pending` row;
  - only `action_required` notices queue emails (`fn_notification_email_alert`).
- **`sync_expense_from_roster`:** linking a roster to a payment request deletes the roster's own labour expense.
- **`compute_ndc_period`:** sums approved expenses for site and month, then inserts or updates the draft. It takes no lock today.
- **Expense posting paths** (`ingestion_source`):
  - payment_request 101;
  - truck_loading 406;
  - daily_roster 134;
  - payroll_run 50;
  - none 43 (manual, supplier or vehicle).
- **Backlog (live 30 Dec, counts only):**
  - 122 requests;
  - about 23 match an expense or a paid request at the same site and amount within 45 days;
  - 13 have wage-like purposes;
  - 1 is paid to the requester;
  - 0 are cash;
  - 0 have an order item, roster or expense.

### New objects

**1. `public.past_payment_records`**, one row per recorded request. This is the protected marker.
- **Columns:**
  - `payment_request_id` uuid PK, FK `payment_requests`;
  - `expense_id` uuid unique, not null, FK `expenses(id)` **ON DELETE RESTRICT**;
  - `paid_on` date;
  - `bank_account_id` uuid FK;
  - `bank_reference` text, as typed;
  - `bank_reference_key` text: upper case with spaces removed;
  - `debit_amount` numeric > 0;
  - `amount` numeric: the request amount;
  - `site_id`;
  - `client_fund`;
  - `reason`;
  - `before_state` jsonb (status, transaction_date, bank_account_id, expense_category_id, category_other_note, payee_name, client_fund, last audit id);
  - `audit_ids` uuid[];
  - `recorded_by`, `recorded_by_name`, `recorded_at`.
- **Access:**
  - index on (`bank_account_id`, `bank_reference_key`);
  - RLS on, SELECT for `has_any_role(md, accountant, ico)`, no write policies (only the RPC writes);
  - revoke all from anon.

**2. `public.fn_past_payment_problems(p_request_id, p_paid_on, p_bank_account_id, p_bank_reference, p_debit_amount, p_category_id, p_category_note, p_payee_name, p_client_fund, p_not_wages)`** returns jsonb `{problems text[], matches jsonb[], last_audit_id, payee_display, amount, site_id, client_site, current_fund}`.
- Internal only: EXECUTE revoked from public, anon, authenticated and service_role.
- Checks, each with a plain message:
  1. the request exists and its status is `ico_approved`, `md_approved` or `funded` (MD, 30 Dec);
  2. it is not cash (v1);
  3. it is not one of b33's pinned requests (`ops.change_pins`);
  4. it is not paid to the requester (the evidence rule needs its own path);
  5. it has no `order_item_id`, and no inbound stock movement (auto-close);
  6. nothing is linked: no roster, stock, material receipt, vehicle record, fuel, haulage, evidence reminder or expense. Pre-existing attachments are fine;
  7. **not wages:** the purpose does not match `(worker|labour|labor|wage|salar|crew|casual|loader|loading|offload|stipend)`, the category is not Labour or Salaries, and `p_not_wages IS TRUE`. Otherwise: "Looks like wages — goes through b34";
  8. **approval chain**, counting only audit rows after the last return to `draft`:
     - an `ico_approve` row exists, and its actor is not the requester and not the caller (the MD);
     - if `md_approved` or `funded`, an `md_approve` row follows, by a different actor whose role is `md`;
     - if `funded`, a `mark_funded` row follows;
     - the latest audit row's `new_status` equals the current status;
  9. the date is set, not after `lagos_today()`, and not more than 30 days before the request was created;
  10. the bank account is active and is not a cash account;
  11. the reason has at least 10 characters (late-entry rule) and is not just "Paid per bank statement";
  12. a category is set (own or given) and active; "Others" needs a note;
  13. **bank reference:** at least 4 characters; the debit amount is finite and > 0; the request amount ≤ the debit amount. Other records with the same account and reference key must have the same date and debit amount, and all amounts under it, this one included, must not exceed the debit amount. So one debit can cover several requests, but never more than it paid;
  14. **payee:** a supplier or payee name exists, or `p_payee_name` (at least 3 characters) is given;
  15. **possible duplicate:** there must be no expense from `payment_request` or no source with the same amount, at the same site or for the same supplier, dated within 7 days of `p_paid_on`. There must also be no other `disbursed` or `closed` request with the same site and amount and a date within 7 days. A match is not a duplicate when it is itself in `past_payment_records` under a **different** bank reference, for both the expense and the request rule: the two references prove two debits. Each match is returned (reference, date, amount, source) so Claude can check it against the statements;
  16. **client fund:** on a client site, `p_client_fund` is `operating` or `diesel`; elsewhere it must be NULL;
  17. **SPV:** no non-voided `ndc_periods` row exists for the site at or after the month of `p_paid_on` (later months carry deficits forward);
  18. the time is not between 06:20 and 06:50 UTC (the morning summary run).

  With no date, account or reference, it reports only the request-level checks (1–8, 12, 14, 16). That is the pre-check used by the screen and by Claude's paid list.

**3. `public.past_payment_check(…same parameters…)`** returns the jsonb above.
- SECURITY DEFINER, `set search_path = public, pg_temp`, STABLE.
- First statement: `if get_user_role() is distinct from 'md' then raise`.
- Read-only. Revoke from public, anon and service_role; grant to authenticated.

**4. `public.record_past_payment(p_request_id, p_paid_on, p_bank_account_id, p_bank_reference, p_debit_amount, p_reason, p_not_wages, p_client_fund, p_expected_amount, p_expected_site_id, p_expected_payee, p_expected_last_audit_id, p_category_id default null, p_category_note default null, p_payee_name default null)`** returns `payment_requests`. Same security and grants as the check.

**Locks, in order:**
1. MD check (primary role).
2. Read the site, then take `pg_advisory_xact_lock(hashtextextended('ndc_site:' || site, 0))`. This serialises with `compute_ndc_period` and with other b35 calls at the site, for the duplicate check.
3. `SELECT … FOR UPDATE` on the request. Refuse if the site changed.
4. `LOCK TABLE email_alert_pending IN SHARE ROW EXCLUSIVE MODE`, so alert runs wait.
5. An advisory lock on (account, reference key).

**Checks:**
- Run `fn_past_payment_problems`. Any problem → raise them all, joined.
- Compare `p_expected_*` with the live amount, site, payee display and last audit id. If any differ: "This request changed since you checked it. Reload and check again."

**Writes, with `app.past_payment = 'on'` and the guard on (both transaction-local):**
1. Set `transaction_date`, `bank_account_id`, and the category, note and payee name when given. Then set `client_fund = p_client_fund` in a separate update, and assert it is exactly that.
2. Step the remaining statuses in order: `md_approve` (only from `ico_approved`), `mark_funded`, `mark_disbursed`. After each, insert an audit row with:
   - the MD as actor, role `md`, the standard action;
   - `created_at = clock_timestamp()`;
   - reason "Past payment (b35), step k of n: paid <date> from <bank name>. <p_reason>". No account number and no reference text.
3. Postconditions (raise on failure):
   - exactly one expense exists for the request, with `ingestion_source` 'payment_request', amount = request amount, date = `p_paid_on`, site = request site, category = final category, and status and approval both `approved`;
   - the request is `disbursed` with the confirmed fund;
   - the audit rows are exactly the steps appended.
4. **Notices:**
   - delete this request's `action_required` notices (logged to `deletion_log`; any pending email row cascades);
   - send each non-MD recipient of a deleted notice one `info` notice: "Already paid: <ref>" / "<ref> (₦amount) was recorded by the MD as paid on <date> from <bank name>. Nothing to fund or pay.";
   - keep the requester's notices; the trigger adds the normal "was disbursed".
5. Insert the `past_payment_records` row. Set the flags off. Return the request.

**5. `fn_notify_payment_request` (changed):**
- when `current_setting('app.past_payment', true) = 'on'`, skip the accountant's 'ready to fund' and 'ready to disburse' notices;
- everything else is unchanged, including the requester notices.

**6. `compute_ndc_period` (changed, one line):**
- take the same `ndc_site:` advisory lock right after its role check;
- the rest of the body is byte-identical to the live one (diffed before apply).

**7. Lock triggers:**
- **`trg_zz_past_payment_lock` on `payment_requests`** (BEFORE UPDATE OR DELETE): if the request has a record, refuse any change except `status` `disbursed → closed` (normal close or override-close). Query, recall, edits and delete are all refused with "Recorded as a past payment by the MD. Ask Claude for a reviewed correction." The bypass is only `app.past_payment_correction = 'on'` with `current_user = 'postgres'`, for a reviewed correction migration.
- **`trg_past_payment_expense_lock` on `expenses`** (BEFORE UPDATE OR DELETE): for an expense in a record, refuse delete, and refuse changes to `amount`, `expense_date`, `site_id`, `payment_request_id`, `category_id`, `status` and `approval_status`. Receipts, notes and description can still change. The FK RESTRICT is a second guard.
- **`trg_past_payment_no_roster_link` on `daily_roster`** (BEFORE INSERT OR UPDATE OF `payment_request_id`): refuse a link to a recorded request.
- All three trigger functions: SECURITY DEFINER where they read the record table, `search_path = public, pg_temp`, EXECUTE revoked from public, anon and authenticated (AGENTS §7).

**Corrections.** There is no Undo. A wrong record is fixed by a reviewed one-off migration (as b33's undo file does), using `before_state`, on the MD's request.

## Screens and behaviour (Codex)

**Payment Requests, request detail, MD only (`userProfile.role === 'md'`, not `hasRole`):**

1. **"Record past payment"** on `ico_approved`, `md_approved` and `funded` requests. On open, it calls `past_payment_check(request)`. Request-level problems (wages, cash, paid to requester, b33, order item, approval chain) are listed as written, with no form.
2. **Form fields:**
   - "Date paid": required, no default, max today;
   - "Paid from (bank account)": active non-cash accounts, labelled by bank name and account name, never the account number;
   - "Bank reference (as on the statement)": required;
   - "Amount debited": defaults to the request amount;
   - "Category": only when the request has none, with a note for "Others";
   - "Paid to (as on the statement)": only when there is no supplier or payee name;
   - "Charged to": client sites only, with "Operating fund" and "Diesel fund" and no blank. This is a separate field from the bank account;
   - "Why it is recorded now": required, at least 10 characters, empty to start;
   - checkbox: "This is not a wage payment".
3. **"Check":** calls `past_payment_check` with all values and shows the problems and possible duplicates (reference, date, amount). **Confirm** is enabled only when there are no problems.
4. **The `ConfirmDialog` summary:** "Record <ref>, ₦<amount> to <payee> at <site>, as paid on <date> from <bank>, charged to <fund>. Nobody will be asked to fund or pay it. This cannot be undone in the app."
5. **Confirm** calls `record_past_payment` through `checkedWrite`. It passes the expected amount, site, payee display and last audit id from the check result. Errors are shown as written.
6. After saving, the request reloads from the server. For MD, accountant and ICO, a request with a record shows "Disbursed — past payment, <date>".
7. **Mirror the locks:**
   - no Query, recall or edit on recorded requests;
   - no Edit or Delete on their expenses (Accounting/expenses screens).

   Read `past_payment_records` for this. If that load fails, show an error, not the buttons.
8. **No change** to role masks or to other roles' buttons beyond hiding the locked actions. Phone layout per AGENTS §8, `ConfirmDialog` only.

## Edge cases

- A request paid normally meanwhile → refused (status).
- Two MD taps → the second waits on the locks, then is refused (status or expected-value mismatch).
- One debit covering two requests → allowed under one reference, up to the debit amount. The same reference used again beyond that → refused.
- 00187 (possible duplicate of 00183): if both are recorded, they need different references. If the bank shows one debit, the second is refused by the debit-amount rule. If 00183 is already paid in the app, check 15 refuses 00187.
- A false duplicate match (a recurring same-amount payment) → refused, and the request goes to Claude's checked list.
- A date in an SPV month → refused until that month and later ones are voided.
- A later receipt or bank match on the recorded expense → allowed and wanted.
- Closing later (evidence) → allowed. A closed request on a client fund drops out of the live "spent" totals: this is the **existing** behaviour for every closed request and a separate follow-up, not changed here.

## Tests (before applying, rolled-back DO blocks, synthetic data only, no outbound delivery)

**Roles:**
- the MD succeeds;
- refused: accountant, ICO (including the ICO with an accountant grant), logistics manager, requester, a user with an `md` grant but another primary role, an absent profile, an inactive profile, and anon;
- actual EXECUTE grants on all new functions, read from the catalog.

**Each check 1–18:**
- one refusal case per check, plus blanks, NULLs, non-finite amounts and a NULL `p_not_wages`;
- the chain cases: missing ICO row, MD as ICO approver, requester as ICO approver, a status that disagrees with the audit;
- expected-value mismatch on amount, site, payee and audit id.

**Effects:**
- from each allowed status: the exact audit rows in order (distinct timestamps), one expense matching all postconditions, the fund exactly as confirmed (including a category change that would flip the automatic fund);
- no accountant `action_required` notice is created;
- old action notices are deleted, logged and replaced by one info notice each;
- the requester's notice is kept;
- no `email_alert_pending` or outbox row for the request.

**Allocation:** two requests under one reference within the debit → OK; a third beyond it → refused; the same key with a different date → refused.

**Duplicates:** a backfill at the same site and amount within 7 days → refused with the match listed; the same pair with different b35 references → allowed.

**Locks:**
- query, recall, edit and delete on the recorded request are refused;
- expense delete and amount/date/category edits are refused; a receipt and notes update is allowed;
- a roster link to the request is refused;
- the correction bypass works only with the flag as `postgres`.

**SPV:**
- a draft month at or after the date → refused;
- after voiding → OK;
- `compute_ndc_period` output unchanged on a sample site and month (before and after the one-line change).

**Concurrency** (two sessions, rolled back): record versus compute on one site; two records on one reference; record versus an alert run.

**Unchanged:** the normal `advance_payment_request` path (b33's S3) still notifies the accountant.

**App:**
- vitest for the dialog's validation, MD-only visibility, the hidden locked actions and the error state;
- 360px and 1280px Playwright with mocked data.

## Affected roles and final checks

| Role | What changes | Final check (production, real work only) |
| --- | --- | --- |
| MD | New button | The MD records one real, bank-verified past payment and confirms the label |
| ICO | No Query/recall on recorded requests | Kayode, at his next normal use after the first record: the request shows as paid and no action is offered |
| Accountant | No fund/pay prompt; one "Already paid" info notice | **Gap:** DOXIX is not to be contacted (MD, 29 Dec). Claude checks read-only that no new action notice exists and the info notice does. The MD accepts the missing on-screen check in writing on the PR, or names someone |
| Requester | The normal "was disbursed" notice | The requester of the MD's first record, asked by the MD |

## For MD acceptance in writing (on the PR, before "ready")

- **Email already sent cannot be recalled.** Recording stops new prompts and drops queued alerts, but an email sent before recording stays in the recipient's inbox.
- **The accountant's on-screen check gap** (above).
- **Old action notices on a recorded request are deleted**, each copied to `deletion_log` first, and replaced by an info notice.

## Out of scope

- Wage requests (b34).
- Undo (corrections by reviewed one-off fixes).
- Cash past payments.
- Requests paid to the requester.
- The client-fund "spent" totals for closed requests (existing follow-up).
- The general bell display of read action notices (existing follow-up).
- The batch itself: once b35 is live, Claude prepares the paid list from the statements and Kayode's sheet, with the pre-check results. The MD records each one, and refused cases come back as a reviewed one-off fix.

## Rollback plan (migration)

- The migration file ships with a rollback file that restores the live definitions of `fn_notify_payment_request` and `compute_ndc_period`, saved verbatim before apply.
- If no record exists, it drops the new triggers, functions and table.
- If records exist, the lock triggers and table stay (they protect posted costs), and only the RPC grants are revoked.

## MD decisions

- **Statuses (MD, 30 Dec): ICO-approved onwards**, never draft. From ICO-approved, the MD's approval is recorded as its own step first.
- **The backlog goes through this step (MD, 30 Dec).**
- **Record-only, no Undo; refuse what can't be proved safe (MD, 30 Dec):** "Ok let proceed with ur recommendation", after ChatGPT's review of v1.

## Gates

1. ~~ChatGPT review of v1~~: changes needed (30 Dec). This is v2.
2. ChatGPT second review of v2 (red list).
3. MD go-ahead → Claude writes the migration and the rolled-back tests → **ChatGPT reviews the SQL before apply** → Claude applies, then the `db/` record PR (md5 = live `statements[1]`).
4. Codex builds the screen; Claude reviews; ChatGPT second review; the MD merges.
5. Final checks (table above); the MD's written acceptances on the PR.

## Done when

- The MD can record a bank-verified past payment from the request screen: dated on the bank date, from the chosen account, with its reference, charged to the confirmed fund, and with no prompt or email to anyone.
- Every unsafe case is refused with a plain reason.
- Recorded costs cannot be edited, deleted, queried or linked to wages except by a reviewed correction.
- Tests pass, the PRs are merged, and the final checks are done.
