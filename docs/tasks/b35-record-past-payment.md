# b35 — Record a past payment (MD only, bank date and account, no prompts)

**Path:** red list (AGENTS.md §5: payment approval chain, how money is posted)  
**Writer:** Claude (database) · Codex (screen) · **Reviewer:** Claude (app PR) · **Second review (red list):** ChatGPT  
**Branch:** `task/b35-record-past-payment` → implementation on `codex/b35-record-past-payment`  
**Version 1 (30 Dec 2026), draft.** No database change yet.

## Goal (MD's words)

> "Any payment we've already paid for that you can trace, either by my instruction of saying they have been paid for already or you have seen them in all the bank statement, then you have to enter them as paid." (MD, voice, 29 Dec)

Agreed the same day: a "record a past payment" step, **MD only, with the bank date and account, and no prompts to anyone** (master plan, b33 decisions). On 30 Dec the MD agreed that the backlog goes through this step rather than more one-off scripts like b33.

**Why it is needed.** Marking an old payment through the normal screens has two problems:
- it dates the expense **today**, not the day the bank paid it;
- it sends the accountant a "ready to disburse" prompt and an email (shown in b33's test S3).

So payments already made in the bank stay as "approved" in the app, and costs are understated.

**The backlog (live, 30 Dec):** 121 requests are approved but not recorded as paid. Some were paid; some may not be.

| Site | ICO-approved | MD-approved | Funded |
| --- | --- | --- | --- |
| Dutse | 56, ₦7,431,100 | 7, ₦8,025,000 | — |
| Kado | 14, ₦478,980 | 22, ₦1,457,550 | 1, ₦3,000 |
| Life Camp | — | 20, ₦1,009,850 (12 of them, ₦487,850, are b33's) | 1, ₦113,400 (00187, on hold) |

## Database contract

### Existing, verified live (30 Dec)

- **`advance_payment_request(p_request_id, p_action, p_reason, p_bank_account_id)`** (SECURITY DEFINER):
  - `md_approve` from `ico_approved` (MD);
  - `mark_funded` from `md_approved` (accountant or MD);
  - `mark_disbursed` from `funded` (accountant or MD). It needs a vendor or payee account unless cash, and a source bank account;
  - on disbursal it adds the amount to `order_items.cost_basis` when `order_item_id` is set;
  - one `payment_request_audit` row per step.
- **Triggers on `payment_requests`:**
  - `create_expense_on_disbursement`: one expense, dated `coalesce(transaction_date, current_date)`;
  - `fn_notify_payment_request`:
    - `md_approved` → accountant 'Payment request ready to fund' (`action_required`) plus requester info;
    - `funded` → accountant 'ready to disburse' (`action_required`);
    - `disbursed` → requester 'was disbursed' (type `approved`, in-app only);
  - `fn_pr_own_account`: if paid to the requester, evidence is due in 4 days;
  - `payment_request_guard`: status writes need `app.payment_request_guard`;
  - plus the site-lock triggers, default client fund, inactive category check and site resync.
- **Email:** `fn_notification_email_alert` queues an email for each `action_required` notice. `run_alert_emails` drops it if the notice is read first. The daily summary takes unread actions under 14 days old.
- **`backfill_payment_request[_at_site]`** already exists (34 uses, logistics manager). It creates a **new** request that is already paid. b35 is for **existing** approved requests; the two do not overlap.
- **Labour:** none of the 121 is linked to a roster today. Wage requests cannot be told apart by category: the Labour and Salaries categories are inactive, and the Life Camp wage requests have no category or "Others". Labour cost is recognised when the work is recorded (AGENTS §10), so recording a wage request as paid here would count it twice. Wage requests go through `record_wages_paid_outside` (b34).

### New

**`record_past_payment(p_request_id uuid, p_paid_on date, p_bank_account_id uuid, p_reason text, p_expense_category_id uuid default null, p_payee_name text default null, p_not_wages boolean default false)`** returns `payment_requests`.
- SECURITY DEFINER, `set search_path = public, pg_temp`.
- **MD only:** `get_user_role() = 'md'`. This is MD authority and cannot be delegated (AGENTS §7).
- `revoke execute … from public, anon`; `grant … to authenticated`.
- Locks the request `FOR UPDATE`. Each check below has a plain error the screen shows as written:
  1. status is `ico_approved`, `md_approved` or `funded` (see the open question). Not `draft`, because the ICO check comes first; not `queried`, `disbursed` or `closed`;
  2. `p_paid_on` is not after `lagos_today()`;
  3. `p_bank_account_id` is an active bank account;
  4. `p_reason` has at least 10 characters (late-entry rule, AGENTS §10), for example "Moniepoint statement 21 Nov";
  5. `p_not_wages` is true: the MD confirms this is not a wage payment for rostered workers;
  6. no roster is linked to the request, and no expense exists for it yet;
  7. the request ends with an active category: its own, or `p_expense_category_id`, which is then set;
  8. if not cash, a vendor, payee account or payee name is present. A missing payee name can be given as `p_payee_name`, taken from the bank statement. **This relaxes `mark_disbursed`, which needs a vendor or account.** The money has already gone, and the bank line is the evidence;
  9. no `ndc_periods` row (draft or approved) exists for the request's site and the month of `p_paid_on`. An SPV month must be voided before a cost is added to it.
- **Then, in one transaction:**
  1. set `transaction_date = p_paid_on`, `bank_account_id`, and the category and payee name when given;
  2. step through the remaining statuses with the guard: `md_approve` (only from `ico_approved`), then `mark_funded`, then `mark_disbursed`. Each step gets an audit row with the standard action, `actor_id` the MD and reason "Past payment: paid <date> from <account>. <p_reason>";
  3. the expense is posted by the existing trigger, dated `p_paid_on`;
  4. `order_items.cost_basis` is added to when `order_item_id` is set, as in `advance_payment_request` (0 in the backlog today);
  5. every `action_required` notice on this request that is unread at the end, older ones included, is marked read. So no one is prompted and no email goes out, because pending alerts for read notices are dropped. The requester's in-app "was disbursed" notice stays.
- The default client-fund rule still applies; the screen shows the fund and lets the MD change it (existing `set_payment_request_client_fund`).

**`undo_past_payment(p_request_id uuid, p_reason text)`** returns `payment_requests`.
- MD only, same grants. Only for a request whose latest audit row is a past-payment disbursal ("Past payment:" reason).
- **Refused if:**
  - anything is linked to the expense (receipt, supplier transaction, vehicle record, bank match);
  - anything is linked to the request (roster, stock, material, vehicle, fuel, haulage, evidence);
  - an SPV month exists for that site and month;
  - the reason is under 10 characters.
- **Then:**
  - deletes that one expense;
  - sets the request back to `md_approved` and clears the bank date and account;
  - reverses `cost_basis`;
  - writes an `undo_past_payment` audit row;
  - marks read the notices this creates.
- The MD's approval stands, and the request can be recorded again.

## Screens and behaviour (Codex)

**Payment Requests, request detail, MD only (`userProfile.role === 'md'`):**
- **"Record past payment"** button on `ico_approved`, `md_approved` and `funded` requests. It opens a `ConfirmDialog` with:
  - "Date paid": date input, default empty, max today;
  - "Paid from": active bank accounts;
  - "Category": required when the request has none;
  - "Paid to (as on the bank statement)": shown only when there is no vendor, payee account or name;
  - "Why it is recorded now": prefilled "Paid per bank statement", 10 characters minimum;
  - a checkbox, "This is not a wage payment for rostered workers";
  - a summary line: "Recorded as paid on <date>. The cost is dated <date>. No one will be asked to fund or pay it."
- **"Undo past payment"** on a request recorded this way, MD only, with a reason.
- Writes go through `checkedWrite`; RPC errors are shown as written.
- After saving, the request reloads and shows "Disbursed — past payment, <date>".
- **No change** to the role masks or to other roles' buttons. The accountant's and ICO's screens are unchanged.
- Phone layout (AGENTS §8): no sideways scroll at 360px, controls at least 44px, no native dialogs.

## Edge cases

- A request already paid by someone else through the screen → refused (status `disbursed`).
- Two MD taps at once → the second waits on the row lock, then is refused (an expense exists).
- A date in an SPV month → refused until the month is voided.
- 00187 (funded, possible duplicate) → the step works on it like any other, so the MD records it only once the bank shows a second payment.
- Paid to the requester → evidence is due in 4 days, as now.
- Cash → no bank account needed; it follows `mark_disbursed` (open: should cash past payments be allowed at all?).

## Tests to add

**Database: rolled-back `DO` blocks impersonating each role, with synthetic requests only.**
- **Roles:**
  - the MD can record from each allowed status;
  - the accountant, ICO, logistics manager and `anon` are refused;
  - an active role grant (`has_role`) does not make anyone the MD.
- **Refusals:** each check above has a case: draft, future date, inactive account, short reason, wages box, roster linked, existing expense, no category, no payee, SPV month.
- **Effects:**
  - the expense date is the paid date;
  - one audit row per step;
  - `cost_basis` is added to;
  - no unread `action_required` notice is left on the request;
  - no pending email for an unread notice;
  - the requester's notice is kept.
- **Undo:** each refusal case; then a full undo restores the request and removes the expense.
- **Unchanged:** the normal `advance_payment_request` path (b33's S3).

**App:** vitest for the dialog's validation and the MD-only buttons, plus the 360px and 1280px Playwright checks with mocked data.

## Affected roles

- **MD:** new buttons. Final check by the MD on production with one real past payment.
- **Accountant and ICO:** no new action, and fewer stale prompts. Final check: none needed beyond seeing that no new prompt arrives.
- **Requesters:** they get the in-app "paid out" notice as now.

## Out of scope / do not touch

- Wage requests (b34) and new backdated requests (`backfill_payment_request`, already exists).
- The default client-fund rule (its own follow-up).
- The batch of the backlog itself. Once b35 is live, Claude prepares the paid list from the bank statements and Kayode's sheet; the MD records each, or approves a reviewed batch run.
- b33's 12, which are recorded by b33 itself.

## Open question for the MD (one)

**From which statuses may a past payment be recorded?**
- **Recommended:** `ico_approved`, `md_approved` and `funded`. For an ICO-approved request, the MD's own approval is recorded as a separate step just before. The MD is the approver anyway, and the screens already let him approve and then mark funded and paid. This covers the 56 Dutse and 14 Kado ICO-approved requests without 70 extra approvals and prompts.
- **Alternative:** `md_approved` and `funded` only. The MD first approves each ICO-approved request on the normal screen, which sends the accountant a 'ready to fund' prompt and email each time.
- **Excluded either way:** `draft`, because the ICO's check must come first (separation of duties).

## Gates

1. MD answers the open question.
2. ChatGPT second review of this spec (red list).
3. MD go-ahead → Claude applies the migration with rolled-back role tests, then a `db/` record PR.
4. Codex builds the screen on `codex/b35-record-past-payment`; Claude reviews; ChatGPT second review; MD merges.
5. MD's final check on production with one real past payment.

## Done when

- The MD can record a past payment from the request screen. It is dated the bank date, from the chosen account, with no prompt or email to anyone.
- The undo works under its rules.
- The role tests pass. The `db/` and app PRs are merged, and the MD's final check is done.
