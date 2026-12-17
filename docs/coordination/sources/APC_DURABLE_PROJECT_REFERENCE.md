> **History only — not instructions.** Verbatim copy of a file from the MD's Claude project knowledge, added 17 Dec 2026 so reviewers can check it against `AGENTS.md`. Where it differs from `AGENTS.md` or a recorded MD decision, it does not apply. Mapping and status: `docs/coordination/DURABLE_REFERENCE_MAP.md`. The original text starts after the line below (check: `tail -n +5 <file> | md5sum`).

---

# APC MANAGER — DURABLE PROJECT REFERENCE
**For project knowledge. Stable spine only — no live state.**

This document holds the things that DON'T change session to session: working rules, who-does-what,
architectural decisions, contracts, priority order, and known gotchas. It is safe to freeze here.

⚠️ **For CURRENT live state — what's verified, what's broken, audit row counts, statuses — do NOT rely on this file.**
Query the live database at the start of any session that needs it. Live DB facts always win over any document.
The planning chat (Supabase connector) can produce a fresh state snapshot in one query pass.

Repo: `amaliyu/muktar24` (PRIVATE) · Prod branch: `main` · Stack: React 18 + Vite 5 + Supabase (PostgreSQL, RLS)
App: APC Manager — internal ERP for Abuja Precast Concrete Limited.

*Last structural update: 27 July 2026 (through PR #110).*

---

## 1. REPO IS PRIVATE — HOW TO BRIEF A NEW CHAT
Once the repo is private, the planning chat (Claude) cannot read code from GitHub via web fetch. To orient a new chat:
- This durable reference loads automatically from project knowledge.
- The planning chat CAN clone the repo directly via bash/git (network access to github.com is available) — this is the preferred way to read code, not pasting.
- For live DB state, the planning chat queries the database directly via the Supabase connector.

---

## 2. THE WINDOWS — ONE PROGRAM, THREE SURFACES
Not rivals. All operate under the working rules in §3.

| Surface | Role | How it changes things |
|---|---|---|
| **Planning/DB chat (Claude)** | Architecture, planning, applies reviewed migrations, verifies live state, diffs PRs | live DB via Supabase connector; reads repo via git clone |
| **Claude Code (app)** | Frontend + SQL file authoring | writes files to repo branches; does NOT apply migrations |
| **DB authoring work** | Drafts migrations | SQL files → applied by the planning chat after review |

---

## 3. WORKING RULES (binding on all windows)
1. One session = one scope = one branch off `main`. Prefix commits with the workstream.
2. Claude Code writes code + SQL **files**; it does NOT apply migrations to the live DB.
3. Migrations are reviewed and applied **only** through the planning chat (Supabase connector), with before/after verification.
4. No window changes bucket visibility / RLS / DB config except via the planning chat.
5. Test on preview before merge. MD reviews before merge — no self-merge to `main`.
6. MD reviews findings before changes are applied. One question / one decision at a time in planning.
7. **Never trust a "done" claim from a summary.** Diff every PR against current `main` before merge. Verify DB changes by querying, not by reading the migration's success flag.
8. **Verify every column name against `information_schema` before writing code that references it.** Spot-checking a sample is not verification. This rule exists because assumed column names have repeatedly shipped broken reports.

---

## 4. UNIFIED PRIORITY ORDER (the queue — order is stable; status is not)

**Closed (structurally complete):**
- Payroll RPC cutover and state machine
- RLS across all tables
- HR modules / unified staff table
- Payment-request workflow
- Accounting report layer (six financial reports)
- Labour cost capture (all three categories)
- Multi-role access control

**Open queue:**
1. **Physical count reconciliation** (dust, chippings, diesel, cement) — blocked until backfill stops moving. Everything in costing depends on this.
2. **WAC costing layer** → cost per 1,000 blocks. Blocked on #1.
3. **Waybill → order linkage** — unvalued deliveries can't be priced into revenue.
4. **Bank statement parser** — phone numbers parsed as credit amounts.
5. **Opening balance sheet reconciliation** — with DOXIX (external accountant).
6. **Automated ingestion engine** (Phase 1 onward) — Phase 0 schema applied but parked.

Ingestion stays LAST. Do not build Phase 1 until the costing layer is closed.

---

## 5. CONTRACTS & ARCHITECTURAL DECISIONS (locked)

### Role model — multi-role (added July 2026)
- `user_profiles.role` = the person's PRIMARY role. Unchanged, still authoritative for MD-only checks.
- `user_role_grants` = additional roles held temporarily. Active = `revoked_at IS NULL AND (expires_at IS NULL OR expires_at > now())`.
- **`get_user_role()`** returns the primary role only. Use for MD-sole-authority checks.
- **`has_role(text)` / `has_any_role(text[])`** return true for primary OR active grant. RLS policies use these.
- **`my_effective_roles()`** returns all roles for the frontend.
- **MD IS NEVER DELEGATABLE.** Enforced by a CHECK constraint (`no_md_delegation`) on `user_role_grants`, not by app logic. Only one MD at a time, by company rule.
- Grants default to **90 days** expiry. Pass `'infinity'` for a permanent grant.
- `grant_user_role()` / `revoke_user_role()` are MD-only. `check_role_conflict()` warns on separation-of-duties breaches (ICO+accountant, store_officer+ICO) — advisory, does not block.
- **Frontend rule:** delegatable permissions use `hasRole()`; MD-sole-authority checks stay on `userProfile.role === 'md'`.

### Payroll state machine — RPC contract
All status changes go through `supabase.rpc('advance_weekly_payroll', {p_payroll_id, p_action, p_reason})`.
A live trigger blocks ALL direct `status` writes.
- `p_action` ∈ `ico_approve | md_approve | mark_paid | recall`
- `p_reason` REQUIRED for `recall`
- Transitions: draft→ico_approved (ico) · ico_approved→md_approved (**md, primary role only**) · md_approved→paid (accountant|md)
- recall→draft: ico, md, hr_officer, production_manager, assistant_production_manager, logistics_manager
- `paid` = terminal.
- **Recall clears `ico_approved_by`/`md_approved_by` (history kept in audit). Fields going NULL on recall is CORRECT.**
- **Separation of duties:** the same user CANNOT perform two different approval steps on one payroll, even holding both roles. Enforced inside the RPC against the audit table.
- Both `advance_weekly_payroll` and `advance_staff_payroll` accept granted roles for ico_approve/mark_paid/recall, but md_approve is primary-role-only.

### Cost recognition — work performed, not payment
Labour cost is recognized when the work is RECORDED, not when approved or paid. Corrections propagate in place.
- `daily_roster` → expense on insert/update of `total_daily_cost`/`worker_count` (category: Labour)
- `truck_loading_log` → expense on insert/update of `total_amount`/`blocks_loaded` (category: Loading)
- `payroll_runs` → one expense per `payroll_line` when a run exists (category: Salaries)
- `payment_requests` → expense on transition to `disbursed`
- All use `ON CONFLICT DO UPDATE` so an edit corrects the same expense row rather than creating a second one.
- `expenses.ingestion_source` distinguishes origin: `daily_roster` | `truck_loading` | `payroll_run` | `payment_request` | NULL (manual).
- **Three labour categories, do not conflate:** daily-paid workers (weekly), loading/offloading (weekly, links into `weekly_labour_payroll` via `payroll_id`), staff salary (monthly).

### Edit freedom — locked at ICO payment confirmation
Records stay editable until the PAYMENT they belong to is ICO-confirmed — not when the record's own status changes.
- `daily_roster` and `truck_loading_log` content locks based on the LINKED `weekly_labour_payroll.status` (via `payroll_id`), not their own status fields.
- Unlinked records (`payroll_id IS NULL`) are always editable.
- Locked at `ico_approved`, `md_approved`, `paid`. Editable at `draft`.
- `weekly_labour_payroll` and `payroll_runs` lock at `ico_approved` (tightened from `md_approved`).
- Correction path: revert/recall the payroll status, then edit.
- Frontend gating must mirror this exactly — never show an Edit button the DB will reject.

### Data integrity guards (structural, not advisory)
- **`block_type` validation trigger** on 10 tables: rejects any value not matching a `products.name`. Bad product names are now impossible to insert from any source.
- **`uq_roster_entry_worker`** UNIQUE (roster_id, labour_id): a worker cannot be duplicated on a roster.
- **RLS delete-then-reinsert class of bug:** if app code does `delete → insert` as an edit, the DELETE policy MUST include every role the INSERT policy allows. A silently-filtered DELETE causes duplicate accumulation with no error. This bug class was found in 6 tables. Check for it whenever you see that pattern.

### Ingestion engine (locked decisions, for the parked item)
- **Quarantine-first:** automation NEVER writes directly to ledger tables. Writes to `staging_transactions`; a human promotes via UI.
- **Idempotency:** SHA-256 of RAW file bytes (NOT OCR text). UNIQUE on `content_hash`.
- **Review mode:** tiered — batch-approve for `bank_transactions`; strict single-approve for ledger tables.
- **Reversal:** manual adjusting entry only. Staging rows are write-once.
- **Worker auth:** dedicated INSERT-only Postgres role, NOT the service-role key.
- **Endpoint auth:** shared-secret header. Email/WhatsApp are spoofable.
- **Extraction is decoupled** from ingestion (separate triggered job).

### Storage / bucket security
- `staff-documents`, `maintenance-photos`, `payment-request-attachments` are private (signed URLs).
- When privatizing a bucket: deploy the signed-URL read path BEFORE flipping it, so there's no breakage window. `createSignedUrl` works on public buckets too.
- Storage objects CANNOT be deleted via SQL (`storage.protect_delete()` blocks it). Use the Storage API or dashboard.
- Before building a signed-URL helper, GREP for an existing one.

---

## 6. STANDING DECISION POINTS (MD)
- **Dust/chippings kg↔tonnes:** the system stores kg. Deliveries arrive in tonnes. The stock-in form has a kg/tonnes toggle that converts on save. Historical entries predating it may be off by 1000×.
- **During active backfill, `inventory_items.current_stock` is meaningless** — every backfilled delivery adds to today's stock. Reconcile to a physical count only after backfill stops.
- **Sequencing override:** pulling ingestion earlier is the MD's call to make deliberately, not by drift.

---

## 7. ENVIRONMENT FACTS (stable)
- Supabase project ref: `kcijsspzteglqqnffokb`.
- Roles (lowercase): `md`, `ico`, `accountant`, `hr_officer`, `production_manager`, `assistant_production_manager`, `logistics_manager`, `store_officer`, `bdm`, `marketer`, `board_member`, `driver`, `staff`, `kiosk_device`.
- Money tables use split columns: inbound = `payments.amount_paid`; outbound = `expenses.amount`; misc = `income_records.amount`. Dates: `payment_date` / `expense_date` / `record_date`. **A generic mapper must remap per table.**
- **Column-name traps that have caused live bugs:** `expenses.expense_date` (NOT `date`); `supplier_transactions.transaction_date` (NOT `date`); `suppliers.company_name` (NOT `name`); `expenses` has NO `category` text column (join `category_id`) and NO `subcategory` at all.
- `production_log`, `damage_log`, `attendance`, `stock_movements`, `vehicle_fuel_log` DO have a genuine `date` column.
- Revenue recognition: use `v_delivered_revenue` view (waybills × order_items unit_price). `unvalued = true` means the delivery could not be priced.

---

## 8. KNOWN GOTCHAS
- `RAISE NOTICE` inside `DO $$` blocks does NOT surface through the Supabase MCP connector. Use a SELECT to return test results.
- Multi-statement `execute_sql` only returns the LAST statement's result. Separate calls for each result you need to inspect.
- PostgREST embed syntax (`payroll:payroll_id(status)`) requires a real FK constraint, not just a matching column name.
- PostgREST `.or()` with nested `and()` and null checks: `.or('a.eq.x,and(b.gte.y,c.is.null)')`. Verify against live data — a malformed filter returns wrong rows rather than erroring.
- The planning chat CANNOT reach PostgREST directly (network blocked). It can verify equivalent SQL logic but not the exact client call. Say so rather than implying full verification.
- Guard triggers (`staff_payroll_guard`, `weekly_payroll_guard`) block direct UPDATEs on approved rows. A backfill that fakes an UPDATE to re-fire a trigger will hit these — use direct INSERT mirroring the trigger logic instead.

---

*Durable reference only. Anything time-sensitive lives in the live DB, not here. When in doubt, query.*
