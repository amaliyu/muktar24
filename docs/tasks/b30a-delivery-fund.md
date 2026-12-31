# b30a — Delivery fund for client sites (split from b30)

**Path:** red list (how money is recorded and shown; roles, RLS and grants on financial tables; AGENTS.md §5)  
**Writer:** Claude (spec, database) · **App code:** Codex on `codex/b30a-delivery-fund` · **Reviewer:** Claude · **Second review (red list):** ChatGPT  
**Branch:** `task/b30a-delivery-fund` · **PARKED (MD, 31 Dec 2026): "Ur recommedation is sound".** The ₦744,042.02 is recorded in the existing diesel and operating funds instead, split by the Addendum lines (master plan). This spec is kept as a reference. ChatGPT's v2 review at `09976ef` (changes needed) is on PR #226.

**Version 2 (31 Dec 2026).** No database change was made. v1 was reviewed by ChatGPT at `29ac7b3` (changes needed, 5 blocking). v2 answers it below.

## Goal (MD's words, and the split)

Bilaad pays APCL's delivery costs under Addendum No. 2: delivery diesel, loading and offloading at ₦10 a block, and a driver at ₦150,000 a month. APCL asked for **₦744,042.02** on 17 Dec. Maryam Abdullahi approved it on 18 Dec, and Bilaad paid it in full on 22 Dec into the TAJ revenue account (register `docs/registers/bali-grove-bilaad.md` §§2–4). The app's client funds have only **operating** and **diesel**, so this money can't be recorded.

**Split (MD, 30 Dec): "Ok. Do the split."**
- **b30a (this task):** a **Delivery** fund, chosen by hand only.
- **b30b (parked, PR #215):** invoices issued from the app.

## What changed in v2

| ChatGPT finding (v1 at `29ac7b3`) | v2 answer |
| --- | --- |
| 1 Site access: broad roles bypass assignment | New helper `fn_client_fund_site_ok(site)`: `can_see_site` **and** (no assigned site, or the assigned site matches). It is used in the ledger RLS, both reports, record, setter and void (void looks the entry up under lock). Requisitions must belong to the site. Delivery needs the site's **active** service-fee contract |
| 2 Fund tags bypass the setter and the audit | New guard trigger on `payment_requests`: a fund can change only through the setter, or as the existing automatic default. Delivery is checked on every path, including site changes. A new **audit trigger** writes one audit row for every actual fund change, by hand or automatic. The setter locks the row, refuses stale choices and verifies one write |
| 3 Queried edits distort "spent" | Reports take **spent from the posted expense amount**, not the request amount, and report any mismatch. "Assign" lists closed and queried as well as disbursed |
| 4 Rollout: old screens hide or overwrite Delivery | **No money is written by the migration.** Delivery entries and tags can only be made from the new screen. The DB refuses any change to or from a Delivery tag unless the caller sends the stale check, which old screens can't. Staff refresh after the screen deploys |
| 5 One transfer, one credit | The ₦744,042.02 is recorded **in the app by the MD**, from values Claude reads from the 22 Dec TAJ alert (stop on any ambiguity), so the bank evidence stays out of git. A unique index stops the same transfer reference being recorded twice on one account, across all sites and funds |
| Non-blocking | MAINTAIN is revoked too; primary MD for void and adjustment; "owes APCL" wording replaced; acceptances listed below |

## Live state (re-checked 31 Dec, after b33)

- **`client_fund_entries`:**
  - columns: site, requisition (FK; same site not enforced), fund operating|diesel, kind asked|approved|received|adjustment, entry_date, amount numeric(14,2) > 0 unless adjustment, bank account, reference, note, proof_path, voided, recorded_by(_name);
  - RLS read: `can_see_site(site_id) AND has_any_role(md, accountant, ico, production_manager, assistant_production_manager)`; no write policies;
  - anon and authenticated hold SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN;
  - rows (Life Camp, none voided): operating asked ₦725,909.44 (REQ-001), diesel asked ₦658,000 (REQ-001), operating received ₦725,909.44 (no requisition link).
- **`can_see_site`:** true for md, ico, accountant, board_member and production_manager **regardless of assignment**; otherwise only the assigned site. `my_assigned_site()` reads the active profile. Zero current users combine a broad role with an assigned site.
- **`site_contracts`:** Life Camp service_fee active; Kado full_supply active. One active contract per site (`uq_site_contracts_one_active`).
- **`payment_requests`:**
  - authenticated holds column INSERT and UPDATE on `client_fund`, `amount`, `site_id` and `expense_category_id`;
  - policies: requester insert (two policies), requester update while draft, requester-or-MD update while queried, site lock;
  - no DB function except the setter and the default trigger writes `client_fund`; the app writes it only through the setter;
  - the default trigger fires on insert and on changes to site, category or purpose, and keeps a manual value.
- **Functions:** `record_client_fund`, `void_client_fund_entry`, `set_payment_request_client_fund` (returns void, no audit, no site check), `client_fund_summary` (two funds; pending uses status names not in use; spent = disbursed only), `client_fund_statement` (any fund text; spent = disbursed only). All SECURITY DEFINER, `search_path public`.
- **Tagged requests (after b33):**

  | Site / fund | Requests | Pending now → corrected | Spent |
  | --- | --- | --- | --- |
  | Life Camp diesel | 4 (1 ICO-approved, 2 MD-approved, 1 funded) | ₦48,900 → ₦227,300 | ₦0 |
  | Life Camp operating | 8 (4 MD-approved, 4 disbursed) | ₦0 → ₦368,500 | ₦117,500 |
  | Kado operating | 1 (MD-approved) | ₦0 → ₦6,000 | ₦0 |

- **13 untagged Life Camp payments (₦545,750) are b33's corrections:** APCL's by MD decision (25 and 29 Dec), not unassigned.

## Database contract (one tracked migration; no money rows)

1. **Fund values:**
   - both CHECKs become operating|diesel|delivery (request: or NULL), swapped by DROP and ADD (current rows pass);
   - **unique index** `client_fund_entries_received_ref_uq` on (`bank_account_id`, `upper(regexp_replace(reference, '\s', '', 'g'))`) where `kind = 'received' and not voided and bank_account_id is not null and reference is not null`. It is created after checking that current data passes.
2. **`fn_client_fund_site_ok(p_site_id uuid) returns boolean`:**
   - definition: `can_see_site(p_site_id) and (my_assigned_site() is null or my_assigned_site() = p_site_id)`;
   - SQL, STABLE, `set search_path = public, pg_temp`;
   - EXECUTE for authenticated only (it is used by RLS).
3. **`fn_site_has_active_service_fee(p_site_id uuid) returns boolean`:** an active `site_contracts` row with `contract_model = 'service_fee'`. Same settings.
4. **Ledger RLS:** the read policy is replaced, and becomes `fn_client_fund_site_ok(site_id) and has_any_role(md, accountant, ico, production_manager, assistant_production_manager)`. Same roles as now; no write policies.
5. **`record_client_fund`** (same signature and return). Changes:
   - `fn_client_fund_site_ok(p_site_id)`;
   - a requisition, when given, must belong to the site;
   - fund operating|diesel|delivery, with **delivery only when `fn_site_has_active_service_fee`**;
   - adjustment needs `get_user_role() = 'md'` (primary, active);
   - a received entry whose normalised reference is already recorded on that account is refused with a plain message ("This transfer is already recorded on <date> in the <fund> fund"). The unique index is the hard stop.
   - Everything else is unchanged.
6. **`void_client_fund_entry`** (same signature):
   - `get_user_role() = 'md'`;
   - locks the entry and requires `fn_client_fund_site_ok` on its site;
   - otherwise unchanged.
7. **`set_payment_request_client_fund`** is dropped and recreated as `(p_payment_request_id uuid, p_fund text, p_expected_fund text default null, p_check_expected boolean default false) returns jsonb`. Old two-argument calls still resolve.
   - **Who and where:** MD, accountant or ICO (as now). Locks the request; requires `fn_client_fund_site_ok` on its site and a client site.
   - **Fund rules:** fund in the set or NULL; **delivery only with an active service-fee contract**.
   - **Stale and Delivery checks:**
     - when `p_check_expected`, the current value must equal `p_expected_fund` (NULL-safe), or the call is refused: "Paid from was changed by someone else. Reload.";
     - **a change to or from `delivery` requires `p_check_expected`**. Old screens can't send it: "Reload the app to change the Delivery fund";
     - an unchanged value returns without writing.
   - **The write:** set the transaction-local `app.client_fund_setter = 'on'`; update; assert exactly one row; then reset it.
   - Returns `{id, client_fund}`.
8. **Guard trigger `trg_payment_request_fund_guard`** (BEFORE INSERT OR UPDATE, named to run after the default trigger):
   - **on insert:** a fund other than NULL or the automatic default needs `app.client_fund_setter = 'on'`;
   - **on update, when the fund changes:** allowed only with the setter flag, or when the old value was the old automatic default and the new value is the new automatic default (the existing follow rule). Otherwise refused: "Only the MD, accountant or ICO can change Paid from";
   - **delivery:** whenever the fund is `delivery` and the fund or site changes (or on insert), an active service-fee contract is required;
   - a non-NULL fund needs a client site.
   - Reviewed migrations that change funds set the same flag.
9. **Audit trigger `trg_payment_request_fund_audit`** (AFTER UPDATE, when `client_fund` changes): one `payment_request_audit` row.
   - **Fields:** action `set_client_fund`, old and new status both the current status, actor `auth.uid()` (or NULL for the system), name from the profile or 'System', role from the profile.
   - **Reason:** "Paid from: <APCL|Operating fund|Diesel fund|Delivery fund> → <…>", ending " (by hand)" or " (automatic, after an edit)".
   - Exactly one row per change. Labels only, no evidence.
10. **`client_fund_summary`** (same signature; existing keys kept, new keys added):
    - **Loop:** operating, diesel, delivery. Spent and pending use the tagged request's site.
    - **spent** = for tagged `disbursed, closed, queried` requests, the **posted expense amount** (`expenses.payment_request_id`), falling back to the request amount only if no expense exists;
    - **pending** = tagged `draft, ico_approved, md_approved, funded`, at request amount;
    - **new per fund:** `mismatch_count` and `mismatch_amount`, for paid requests whose amount differs from the posted expense, or that have no expense;
    - **untagged line:** the same paid statuses and expense amounts;
    - **new top-level key:** `delivery_available` = `fn_site_has_active_service_fee`;
    - read check: `fn_client_fund_site_ok` and the same five roles.
11. **`client_fund_statement`** (same signature and row shape, plus `request_amount` and `mismatch` on request rows):
    - refuses a fund outside the three;
    - a request row is "spent" (amount = posted expense) for paid statuses, and "pending" for `draft, ico_approved, md_approved, funded`;
    - other statuses are left out;
    - same read check.
12. **Grants:**
    - `client_fund_entries`: revoke TRUNCATE, REFERENCES, TRIGGER and MAINTAIN from anon, authenticated and service_role, and SELECT from anon. Authenticated keeps SELECT under RLS; service_role keeps its DML.
    - **Every new or replaced function:** `search_path = public, pg_temp`; revoke EXECUTE from public and anon; grant to authenticated (the RPCs and the two helpers); keep service_role.
    - **The two trigger functions:** revoke from public, anon and authenticated (AGENTS §7).
13. **Not changed:**
    - `fn_default_client_fund` (no automatic Delivery; D1 deferred);
    - no ledger or request rows written; no requisition touched;
    - no expense, revenue, invoice, receivable, stock or approval-chain change;
    - no change to who can read or record client funds, except that assigned users are now held to their site.

## Rollout order

1. **DB migration.** Compatible with the deployed app:
   - nothing is tagged or recorded as Delivery, and old screens can't create either;
   - the old screen ignores the third fund card;
   - the corrected pending/spent figures show at once.
2. **Codex screen PR** merged and deployed. The MD tells staff to refresh (Claude drafts the message).
3. **Recording the delivery money.** Claude reads the 22 Dec TAJ alert and gives the MD the exact date, amount, account label and transfer reference in chat; if anything is ambiguous, stop. The MD then records the delivery money on the Life Camp screen:
   - Approved, 18 Dec 2026, ₦744,042.02, note "Bilaad approval email, Maryam Abdullahi, 18 Dec; REQ-001 delivery";
   - Received, 22 Dec 2026, ₦744,042.02, TAJ revenue account, the transfer reference, note "Invoice APC-BG-DEL-2026-001; full, no WHT".

   Claude then checks read-only: exactly one non-void approved and one received delivery entry, and the Delivery balance up by ₦744,042.02 once.
4. **Hand tagging.** Claude lists Life Camp's delivery-cost requests (delivery diesel, loading/offloading, driver) for the MD to confirm. They are tagged on the new screen, each audited. The 13 b33 corrections are **not** retagged.

## Screens (Codex, after step 1)

- **`ClientFunds.jsx`:**
  - fund cards from the summary (operating, diesel and, when present, delivery);
  - "Record money" offers Delivery only when `delivery_available`;
  - the headline is no longer "<Client> owes APCL"; it reads "Spent ₦X more than received" or "Holding ₦X of <Client>'s money";
  - the mismatch count is shown when not zero.
- **`PaidFrom.jsx`:**
  - Delivery is offered only when the site's contract is service-fee;
  - calls the setter with `p_expected_fund` (the value shown) and `p_check_expected: true`, and checks that the returned `client_fund` equals the choice before showing success;
  - **an unknown value is shown as itself**, never APCL or blank.
- **`paymentRequests.listUntagged`:** `disbursed, closed, queried`.
- **Statement:** a request row with `mismatch` shows "Paid ₦X (request now ₦Y)".
- **Rules:** errors shown, never ₦0 (AGENTS §8); `ConfirmDialog` only; 360px and 1280px Playwright with mocked data.
- **vitest:** three funds, delivery visibility, the unknown value, stale refusal surfaced, the returned-value check, and untagged statuses.

## Tests (before applying; rolled-back DO blocks impersonating each role; synthetic rows only)

- **Roles and sites:**
  - MD, accountant, ICO, production manager, APM, site manager, BDM, board and anon, plus inactive, expired-grant and mixed-role users, **assigned and unassigned**;
  - an assigned user with a broad grant is refused at another site for: ledger rows (RLS), summary, statement, record, setter and void;
  - direct table writes to `client_fund_entries` are denied.
- **Delivery boundaries:**
  - refused at Kado (full supply) and at a non-client site;
  - a site whose service-fee contract is not active is refused;
  - a requisition from another site is refused;
  - an unknown fund in the statement is refused.
- **Guard:**
  - a requester inserting or updating `client_fund` directly (draft and queried) is refused unless it is the automatic default;
  - a category edit moves the automatic fund and is audited;
  - a site change of a Delivery request to Kado is refused;
  - a NULL-to-value and a value-to-NULL change go through the setter.
- **Setter:**
  - a stale expected value is refused;
  - a change to or from Delivery without `p_check_expected` is refused;
  - an unchanged value writes nothing and no audit;
  - exactly one audit row per change, with the right labels.
- **Spent:**
  - a synthetic disbursed request is queried, its amount edited and resolved: spent stays at the expense amount and the mismatch is flagged;
  - closed and queried count as spent;
  - untagged totals match.
- **One credit:**
  - the same received reference on the same account is refused, on another site or fund too, and after normalising spaces and case;
  - it is allowed again after a void;
  - cash receipts (no bank account) are unaffected.
- **Figures:**
  - before/after for Life Camp and Kado: only "pending" changes, to the totals above, plus the empty delivery fund;
  - spent, received, balance and owes are identical for operating and diesel (no paid mismatches today).
- **No side effects:** counts and sums unchanged for expenses, income_records, invoices, payments, `v_delivered_revenue` and stock_movements; no notices, no mail, no sequence use.
- **Grants:** catalog checks of table privileges (including MAINTAIN), EXECUTE on every function and overload, and trigger function ACLs.

## Affected roles and final checks

| Role | Change | Final check (production, real work only) |
| --- | --- | --- |
| MD | Delivery fund; records the delivery money; corrected figures | MD, at step 3 |
| ICO | Can tag Delivery; stale check | Kayode, the next time he changes Paid from on a Life Camp request |
| Accountant | Same as the ICO, plus recording | **Gap:** DOXIX is not contacted (MD, 29 Dec). Claude checks read-only. The MD accepts in writing on the PR, or names someone |
| Production manager, APM | Read only; Delivery card; held to the assigned site | The MD names the checker, or accepts in writing |

## For MD acceptance in writing (on the PR, before "ready")

1. **Old tabs** opened before the screen deploys show two fund cards until refreshed. They can't change a Delivery tag (refused), but can still change operating/diesel/APCL as today, each now audited.
2. **The 13 b33 corrections stay APCL** and are not retagged. Any audit on a pinned b33 request stops b33's undo.
3. **Deferred:** `fn_default_client_fund` (D1); TRUNCATE held on `payment_requests` and `payment_request_audit` (their own follow-up).
4. **Accountant, production manager and APM** on-screen checks (above).

## Out of scope

- b30b (app invoices).
- D1 (default Delivery tagging).
- Retagging old requests (step 4, by hand).
- REQ-001 diesel money paid to U.K AND CO (not recorded, MD 23 Dec).
- The service-fee certificates.
- WHT.
- The wider table-ACL clean-up.

## Gates

1. ChatGPT second review of v2.
2. MD go-ahead (DROP/ADD of two CHECKs, one policy replaced, the setter dropped and recreated; no data deleted).
3. Claude writes the migration and the rolled-back tests; ChatGPT reviews the SQL before apply; Claude applies, then the `db/` record PR.
4. Codex builds the screen; Claude reviews; ChatGPT second review; the MD merges; staff refresh.
5. Step 3 (MD records, Claude verifies), step 4 (tagging), the final checks and the register update.

## Done when

- Life Camp shows a Delivery fund with ₦744,042.02 approved and received once, from the evidence.
- Delivery can be chosen only by the MD, accountant or ICO, at a service-fee site, through the new screen, and every fund change is audited.
- Spent follows the posted cost, pending is correct, and assigned users see only their site.
- No other money figure changed.
- Tests pass, the PRs are merged, and the final checks are done.
