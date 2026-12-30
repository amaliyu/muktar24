# b30a — Delivery fund for client sites (split from b30)

**Path:** red list (how money is recorded and shown; roles and grants on a financial table; AGENTS.md §5)  
**Writer:** Claude (spec, database) · **App code:** Codex on `codex/b30a-delivery-fund` · **Reviewer:** Claude · **Second review (red list):** ChatGPT  
**Branch:** `task/b30a-delivery-fund` · **Version 1 (30 Dec 2026).** No database change yet.

## Goal (MD's words, and the split)

Bilaad pays APCL's delivery costs under Addendum No. 2: delivery diesel, loading and offloading at ₦10 a block, and a driver at ₦150,000 a month. APCL asked for **₦744,042.02** on 17 Dec. Maryam Abdullahi (Bilaad Procurement Manager) approved it on 18 Dec, and Bilaad paid it in full on 22 Dec into the TAJ revenue account (register `docs/registers/bali-grove-bilaad.md` §§2–4). The app's client funds have only **operating** and **diesel**, so this money can't be recorded. Life Camp's fund statement is therefore short by ₦744,042.02.

**Split (MD, 30 Dec): "Ok. Do the split."**
- **b30a (this task):** a **Delivery** fund, chosen by hand only, plus recording the ₦744,042.02.
- **b30b (parked, PR #215):** invoices issued from the app. Until then, Claude makes invoices in APCL's format outside the app, and the register is the record.

ChatGPT's b30 review (21 Dec, PR #215, changes needed at `9e4fb78`) applies as follows:
- findings 1 (approval cap), 2 (receipt allocation) and the numbering/PDF part of 5 belong to **b30b**;
- finding 3 (access) and finding 4 (rollout compatibility) are answered here, as is the backfill part of finding 5.

## Live state (30 Dec, verified)

- **`client_fund_entries`:**
  - columns: site, requisition (FK, but nothing checks it is the same site), fund, kind, entry_date, amount numeric(14,2), bank account, reference, note, proof, voided, recorded_by(_name);
  - `fund` CHECK operating|diesel; `kind` CHECK asked|approved|received|adjustment; amount > 0 unless adjustment;
  - RLS read: `can_see_site(site_id) AND has_any_role(md, accountant, ico, production_manager, assistant_production_manager)`; no write policies;
  - table grants: anon and authenticated hold SELECT plus **TRUNCATE, REFERENCES, TRIGGER**. TRUNCATE is outside RLS;
  - rows: operating asked ₦725,909.44, diesel asked ₦658,000, operating received ₦725,909.44 (none voided).
- **`payment_requests.client_fund`** CHECK operating|diesel|NULL.
- **`record_client_fund(p_site_id, p_fund, p_kind, p_date, p_amount, p_bank_account_id, p_reference, p_note, p_requisition_id, p_proof_path)`**:
  - MD or accountant; adjustment MD only;
  - client sites only; fund operating|diesel;
  - received needs a reference;
  - no site-lock check, and no check that the requisition is the same site.
- **`void_client_fund_entry(p_id, p_reason)`:** MD (`has_any_role('md')`; `user_role_grants.no_md_delegation` means only the primary MD), reason ≥ 10 characters.
- **`set_payment_request_client_fund(p_payment_request_id, p_fund)`:**
  - MD, accountant or ICO; operating|diesel|NULL; client sites;
  - **writes no audit row**, and has no site-lock check.
- **`client_fund_summary(p_site_id)`:**
  - loops operating and diesel; spent = tagged `disbursed`;
  - **pending = tagged `draft, submitted, ico_approved, approved`.** `submitted` and `approved` are not statuses in use, so `md_approved` and `funded` are missed. Life Camp shows pending diesel ₦48,900 where the true figure is ₦514,900, and pending operating ₦0 where it is ₦484,300;
  - `closed` requests drop out of spent.
- **`client_fund_statement(p_site_id, p_fund)`:** any fund text is accepted; a tagged request is "spent" only when `disbursed`, so `closed` shows as "pending".
- **`fn_default_client_fund`:** at service-fee sites, the 'Production Fuel' and 'Delivery Fuel' categories or a diesel/fuel purpose go to `diesel`; equipment and repairs go to APCL (NULL); everything else to `operating`. **Unchanged in b30a.**
- **App (deployed `main`):**
  - `ClientFunds.jsx` picks funds by name (`['operating','diesel']`), so an extra fund in the summary is ignored, not broken;
  - `PaidFrom.jsx` offers APCL/operating/diesel only. A request tagged `delivery` would show the wrong option until the new screen ships.
- **Tagged requests (client sites):**
  - Life Camp: diesel 9 (1 disbursed ₦57,900; 1 funded; 1 ICO-approved; 6 MD-approved); operating 12 (4 disbursed ₦117,500; 8 MD-approved);
  - Kado: 1 operating (MD-approved ₦6,000; known anomaly, own follow-up).

## Database contract (one tracked migration)

1. **Fund values:**
   - `client_fund_entries.fund` CHECK becomes operating|diesel|delivery;
   - `payment_requests.client_fund` CHECK becomes operating|diesel|delivery|NULL;
   - both are swapped by DROP and ADD in the same migration (validated; current rows already pass).
2. **`record_client_fund`** (same signature, SECURITY DEFINER, `set search_path = public, pg_temp`). Changes only:
   - fund must be operating|diesel|delivery;
   - **delivery only at a service-fee site** (`site_contracts.contract_model = 'service_fee'`);
   - `can_see_site(p_site_id)` is required;
   - if `p_requisition_id` is given, it must belong to `p_site_id`;
   - everything else is unchanged.
3. **`set_payment_request_client_fund`** (same signature, `public, pg_temp`). Changes:
   - delivery is accepted only at a service-fee site, and `can_see_site` is checked on the request's site;
   - the request row is locked;
   - **when the fund changes, it writes a `payment_request_audit` row**: action `set_client_fund`, old and new status both the current status, reason "Paid from: <old or APCL> → <new or APCL>", actor and role from the caller's profile;
   - no row is written when the value is unchanged. Roles are unchanged (MD, accountant, ICO).
4. **`client_fund_summary`** (same signature and JSON shape, `public, pg_temp`):
   - loops operating, diesel, delivery;
   - spent = tagged `disbursed, closed, queried` (all were paid out);
   - pending = tagged `draft, ico_approved, md_approved, funded`;
   - the untagged line counts `disbursed, closed, queried`;
   - read predicate unchanged.
5. **`client_fund_statement`** (same signature and shape, `public, pg_temp`):
   - refuses a fund outside the three;
   - a request row is "spent" when `disbursed, closed, queried`, "pending" for `draft, ico_approved, md_approved, funded`, and other statuses are left out;
   - read predicate unchanged.
6. **`void_client_fund_entry`:** body unchanged. Only `search_path` is pinned to `public, pg_temp` (header-only change, listed separately in the record).
7. **Table grants on `client_fund_entries`:**
   - revoke TRUNCATE, REFERENCES and TRIGGER from anon, authenticated and service_role, and SELECT from anon;
   - authenticated keeps SELECT under the unchanged RLS read policy;
   - no write grants are added.

   The wider default-ACL issue (other tables) is its own follow-up.
8. **Grants on every replaced function:** revoke EXECUTE from public, anon; grant to authenticated (as now). Existing ACLs are kept as they are.
9. **Backfill, in the same migration, each row with its evidence.** All three are `client_fund_entries` inserts for Life Camp, fund `delivery`, `requisition_id` = REQ-LIFECAMP-BIL-001 (the delivery covers its 16,249 blocks), `recorded_by_name` 'Backfill b30a (Claude, MD go-ahead)':

   | Kind | Date | Amount | Bank | Reference / note |
   | --- | --- | --- | --- | --- |
   | asked | 2026-12-17 | ₦744,042.02 | — | "APCL delivery cost request email, 17 Dec 2026 (diesel 270.20 L ₦540,397.17; loading ₦162,490; driver ₦41,154.85)" |
   | approved | 2026-12-18 | ₦744,042.02 | — | "Bilaad approval email, Maryam Abdullahi, 18 Dec 2026" |
   | received | 2026-12-22 | ₦744,042.02 | TAJ revenue account | The transfer reference on the TAJ alert of 22 Dec 18:24, read by Claude from Gmail before the migration is written; note "Invoice APC-BG-DEL-2026-001; paid in full, no WHT" |

   - **Guarded:** the migration refuses if any non-voided delivery entry already exists for the site, or if the requisition is not Life Camp's REQ-001.
   - **Postconditions:** the summary's delivery fund shows asked = approved = received = ₦744,042.02, and the operating and diesel figures except "pending" are unchanged from the before-snapshot.
10. **Not changed:**
    - `fn_default_client_fund`: no automatic delivery tagging (decision D1 is deferred, see below);
    - no payment request is retagged by the migration;
    - no expense, revenue, invoice, receivable, stock or approval-chain change;
    - no change to who can read or record client funds.

## Rollout order (compatibility)

1. **DB migration.** Old screens keep working: the summary has a third fund the old screen ignores, and nothing is tagged `delivery`, so the old `PaidFrom` never meets it.
2. **Codex screen PR**, merged and deployed.
3. **Only then** may the MD, accountant or ICO set a payment request to "Delivery fund", by hand, with each change now audited. Claude lists Life Camp's delivery-cost requests (delivery diesel, loading/offloading, driver) for the MD to confirm, and the retagging is done on the screen.

Until step 2 ships, nobody sets `delivery` on a request: the old screen doesn't offer it and the migration doesn't do it.

## Screens (Codex, after the DB is applied)

- **`ClientFunds.jsx`** (service-fee sites only, as now):
  - funds Operating, Diesel, **Delivery**, each with its summary line and statement;
  - "Record money" offers Delivery as a fund;
  - same roles as now.
- **`PaidFrom.jsx`:**
  - adds "<Client> delivery fund" only where the site's contract is service-fee (pass the contract model in);
  - **an unknown fund value is shown as itself, never as APCL or blank**, and changing it needs a deliberate choice.
- **Statement wording:** "Spent" now includes closed requests, and "Pending" includes MD-approved and funded requests. No label changes.
- **Tests and checks:**
  - errors surfaced (no ₦0 on a failed load); `ConfirmDialog` only;
  - 360px and 1280px Playwright with mocked data;
  - vitest for the three funds, the delivery option's visibility and the unknown-value case.

## Tests (before applying; rolled-back DO blocks impersonating each role; synthetic rows only)

- **Roles:**
  - `record_client_fund`: MD and accountant can record operating, diesel and delivery at Life Camp; ICO, production manager, APM, site manager, BDM and anon are refused; adjustment is MD only;
  - `set_payment_request_client_fund`: MD, accountant and ICO can, others are refused;
  - summary and statement readable by exactly the five roles, with the site lock applied (an assigned APM at another site is refused);
  - void is MD only.
- **Boundaries:**
  - delivery refused at Kado (full supply) and at a non-client site;
  - a requisition from another site refused;
  - a statement for an unknown fund refused.
- **Audit:** a fund change writes exactly one audit row with old → new; the same value writes none.
- **Figures:**
  - summary and statement before and after for Life Camp and Kado: only "pending" changes (to the true md_approved/funded totals), plus the new delivery fund;
  - spent, received, balance and client_owes for operating and diesel are identical;
  - a synthetic closed tagged request counts as spent.
- **Backfill:** three rows, guarded; a second run refuses; postconditions as above.
- **Grants:** anon and authenticated hold no TRUNCATE, REFERENCES or TRIGGER on `client_fund_entries`; EXECUTE ACLs on all replaced functions as specified; read from the catalog.
- **Unchanged:** no rows written to expenses, income_records, invoices or stock; `fn_default_client_fund` output identical for every live request.
- **Rollback side effects:** none expected (no sequences, no notifications, no outbound mail). Checked before applying.

## Affected roles and final checks

| Role | Change | Final check (production, real work only) |
| --- | --- | --- |
| MD | Sees Delivery on Life Camp funds; records and voids as now | MD, after the screen deploys: Life Camp shows Delivery asked/approved/received ₦744,042.02 |
| Accountant | Can record Delivery and tag requests | **Gap:** DOXIX is not contacted (MD, 29 Dec). Claude checks read-only; the MD accepts the missing on-screen check in writing on the PR, or names someone |
| ICO | Can tag Delivery | Kayode, the next time he tags a Life Camp request |
| Production manager, APM | Read only, as now; new Delivery card | MD names the checker, or accepts the gap in writing |

## Deferred decision (to the MD later, not needed for b30a)

**D1:** should new delivery-fuel and loading/offloading requests at service-fee sites default to the Delivery fund? It needs the new screen live first, then a small follow-up migration.

## Out of scope

- b30b (app invoices: numbering, PDF, approval cap, receipt allocation).
- The default-fund rule (D1).
- Retagging old requests (done by hand after the screen ships, with audit).
- REQ-001 diesel money paid to U.K AND CO (not recorded, MD 23 Dec).
- The service-fee certificates.
- WHT.
- The wider default table ACLs.

## Gates

1. ChatGPT second review of this spec (red list).
2. MD go-ahead for the migration (DROP/ADD of two CHECK constraints; no data deleted).
3. Claude writes the migration and the rolled-back tests; ChatGPT reviews the SQL before apply; Claude applies, then the `db/` record PR (md5 = live `statements[1]`).
4. Codex builds the screen; Claude reviews; ChatGPT second review; the MD merges; read-only production check.
5. Final checks (table above). The register is updated: delivery money recorded.

## Done when

- Life Camp shows a Delivery fund with ₦744,042.02 asked, approved and received, from the evidence.
- Delivery can be chosen by hand on payment requests at service-fee sites, and every fund change is audited.
- Pending and spent figures are correct.
- No other money figure changed.
- Tests pass, the PRs are merged, and the final checks are done.
