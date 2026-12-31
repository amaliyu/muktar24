# APC MANAGER — UNIFIED MASTER STATE & PLAN
**Single source of truth. Supersedes all prior handoffs on points of conflict.**

Repo: `amaliyu/muktar24` (PRIVATE) · Prod branch: `main` · Stack: React 18 + Vite 5 + Supabase (PostgreSQL, RLS) + Vercel
App: APC Manager — internal ERP for Abuja Precast Concrete Limited
**Header refreshed: 2026-12-17.** The sections run to Dec 2026: since Oct, work is logged in §12 (audits) and §13 (site recording), with the **newest entries at the end of §13**. Standing rules for AI assistants: `AGENTS.md` (approved 17 Dec 2026); §6 is kept as the earlier wording. Live board: `docs/coordination/NOW.md`.
**Last session-log entry: 2026-10-21 (Session 24 — Phase 7 design-lock + 7A DB applied; 7A frontend PR)**
**Status: BETA. A physical/manual backup system runs in parallel — NO downtime pressure.**
**Operating mode: SLOW AND VERIFIED** — the steps are in `AGENTS.md` §5 and §9. *The earlier wording, "test on the branch's Vercel preview as the affected role", is retired: nobody writes through a preview (MD, 17 Dec 2026); the affected-role check is `AGENTS.md` §5.*

---

## 0. HOW THIS DOCUMENT IS USED
- This is the master for state and history. On conflict, use the order in the **Conflict resolution** line below (`AGENTS.md` §4); live DB facts still win first.
- **Doc-ownership split:** THIS document is authoritative for **SESSION HISTORY and CURRENT STATE** — what was built when, in which PR, and where things stand.
- **Working rules (from 17 Dec 2026): `AGENTS.md`** in the repo root. It replaces the old author split below (MD, 17 Dec 2026; `docs/coordination/README.md` §11D). *Until 17 Dec this line read: "`APC_DURABLE_PROJECT_REFERENCE.md` (held in Claude project knowledge, NOT in this repo) is authoritative for WORKING RULES, ARCHITECTURAL CONTRACTS, and KNOWN TRAPS".*
- **Durable reference: pending reconciliation, not retired.** Verbatim copy in `docs/coordination/sources/`; what moved where in `docs/coordination/DURABLE_REFERENCE_MAP.md`. Until the MD retires it, it applies where `AGENTS.md` is silent; where they differ, `AGENTS.md` and recorded MD decisions win. **Conflict resolution:** live database first, then recorded MD decisions, then `AGENTS.md` for rules, then this document for state and history (`AGENTS.md` §4).
- Repo is PRIVATE. The planning chat reads the code by cloning the repo directly via git/bash with credentials (not web fetch) — this is how every PR is diffed against `main` before review. Live DB state comes from the Supabase connector. So both the code and the live database are directly readable from the planning chat.
- Division of labour: see `AGENTS.md` §2 (Claude: specs, the only database writer, review; Codex: app code; ChatGPT: read-only audits and the red-list second review; the MD merges). *The earlier split — Claude Code writes code and SQL files and opens PRs — is history.*
- Preview = branch code against the PRODUCTION database (one Supabase project). So nobody writes through a preview (`AGENTS.md` §3, MD 17 Dec 2026).

---

## 1. SESSION HISTORY (most recent first)

### 🔵 SESSION 24 (2026-10-21) — PHASE 7 DESIGN-LOCK + 7A DB
**Phase 7 (mobile plant line & investor SPVs) design-locked with the MD. It is a deliberate priority override of the §3 queue. 7A DB applied and verified by the planning chat (migrations `phase7a_production_sites_foundation` + `phase7a_inventory_material_key`; tracked record in `supabase/migrations/20261021000000_phase7a_production_sites_foundation.sql`). The 7A frontend (site & machine tagging) is in a PR. Full design, decision log, sub-phase map and open items: see §11.**

### ✅ SESSION 23 (2026-07-15 → 2026-08-07) — PHASE 6A/6B BUILD + ACCOUNTING-REPORT REBUILD + DATA-INTEGRITY FIXES + MULTI-ROLE ACCESS
**PRs: #92–#110 (19 PRs), all merged. This is the first build session after the Phase 6 design-lock (Session 22, §9). It combines the first two Phase 6 sub-phases (6A maintenance, 6B curing sign-off) with a large, unplanned accounting-report and data-integrity clean-up that surfaced while building — several confidently-"done" earlier features were found silently broken on inspection (see the recurring bug patterns catalogued in §10). No DB migrations were applied from this window; the few schema touches these PRs relied on (production_log audit columns, inventory unit fields) are noted per-PR and were applied via planning-chat where required.**

**Session-numbering note:** Session 21 and Session 22 are BOTH dated 2026-07-14 and are distinct — S21 was the build session (PRs #84–#88, logged in §1 above); S22 was a design-only Phase 6 planning session (see the S22 entry below and §9), landed via docs-only PR #91. S22 previously had no §1 entry (only the §9 planning section, mirroring how Session 13's Phase 5 re-plan carries both a §1 stub and §8); that stub is now added below. This build session is therefore Session 23.

**A. Phase 6A — Maintenance & downtime (PRs #92, #93)**
- **Maintenance page (PR #92):** new Maintenance section — per-asset PM checklist (daily/weekly/monthly/annual items with assigned role and completion logging) plus a downtime log capturing every machine/truck stoppage with start/end, reason category (breakdown, changeover, power outage, material shortage, awaiting parts), and resolver. This is the top-priority Phase 6 sub-phase per the §9 research report — it is what makes a real, measured OEE figure possible instead of the current ~35–50% estimate.
- **Staff-picker team filter (PR #93):** the maintenance staff/assignee picker was listing all staff; fixed to show only the asset's own team by filtering on `reports_to_staff_id` (the reporting-line FK), so a PM assigning a checklist sees only their own crew rather than the whole company.

**B. Phase 6B — Curing sign-off (PRs #94, #95, #96)**
- **Batches product + curing sign-off (PR #94):** the Batches form gained a product dropdown writing `product_id` (previously free-text block type only), an explicit "Batch Date" field, and an advisory curing sign-off — a Store Officer "ripe for picking" affirmation shown against the batch's age. Advisory-only at this stage (no hard block), the groundwork for the §9 6B minimum-curing-age check.
- **Role-gating (PR #95, branch `claude/batches-product-curing-signoff`, stacked on #94):** Batches Edit/Delete were ungated in the UI while the DB RLS restricted them; the client now gates those actions to the same roles RLS enforces, so the buttons no longer appear for roles whose writes would silently fail.
- **Process recovery (PR #96):** commit `b9f06d6` (part of the #95 work) landed on the #94 branch rather than a fresh branch off main. Rather than rewrite history, PR #96 opened a new PR from that branch (`claude/batches-product-curing-signoff`) against main to re-land the change cleanly. #95's content effectively re-landed as #96. Recorded as a process lesson, not a code defect.

**C. Data-integrity incident — production/roster (PRs #97, #98, #99 + follow-up `fbdad15`)**
- **Production edit audit trail + duplicate warning (PR #97):** production-log edits now stamp `updated_at`/`updated_by`; the entry form warns when a same-day, same-product row already exists (duplicate-entry guard). Bug caught pre-merge: `onClick={handleSave}` passed the React event object as the `skipDupCheck` argument — fixed to `onClick={() => handleSave()}`.
- **Auto-deduct dust/chippings fix (PR #98):** `autoDeductProduction` matched inventory items by keyword (`find('granite')`), which never matched the real item named "DUST" — so dust and chippings consumption was never deducted from stock on production. Fixed to match the actual item records; the form field and column were wired through so the deduction fires. This is the "keyword-match inventory lookup" bug class (see §10).
- **Roster upsert-dedupe (PR #99 + follow-up `fbdad15`):** roster edits used delete-then-reinsert, but the DELETE RLS policy was narrower than the INSERT policy — the delete silently no-op'd for some roles and duplicate worker rows accumulated. Replaced with `upsert(rows, { onConflict })` plus a duplicate-worker guard. Follow-up commit `fbdad15` fixed a PostgREST `NOT IN` filter that broke on unquoted hyphenated UUIDs by quoting each value (`"uuid1","uuid2"`). The removed-worker row count could not be empirically re-confirmed from this window (no credentialed preview / REST access — see method note in §6); the DB-level logic was verified via service-role round-trip and disclosed in the PR.

**D. Messaging nav + notification states (PR #100)**
- Messages had become unreachable for some roles because it was missing from their `ROLE_PAGES` entries; the page was re-added to the affected roles. The notification bell's empty/blank states were fixed so an empty inbox renders a proper "no notifications" state rather than a blank dropdown.

**E. Inventory & production stock-event correctness (PRs #101, #102, #105)**
- **Production-delete inventory reversal (PR #101):** deleting a production entry did not reverse the stock it had consumed/produced; `deleteEntry` now reverses the linked inventory movement so stock returns to its pre-entry level.
- **Inventory kg/tonnes toggle + recorder (PR #102):** inventory movement entry gained a kg⇄tonnes unit toggle (storing a consistent canonical unit) and a read-only "Recorded By" field showing who logged the movement.
- **editMovement double-deduct + role-gate (PR #105):** editing an inventory movement re-applied the deduction using the *new* movement type instead of reversing the *old* one first, double-counting stock; fixed to reverse using `oldMovement.movement_type` before applying the edit. The movement action buttons were also role-gated to match who may write.

**F. Payment-request attachment read-back (PR #103)**
- Attachments uploaded to a payment request were not shown back on the request after save (write-only). The detail view now reads back and lists the stored attachment(s) so reviewers can open the evidence they were asked to check.

**G. Accounting audit — six financial reports rebuilt (PRs #104, #106, #107)**
- **Reports date-column + error-swallow fix (PR #104):** `fetchExpensesRange` filtered on a non-existent `date` column instead of `expenses.expense_date`, so expense reports over any range returned nothing; fixed. Separately, 13 report fetchers used the `const { data } = await q; return data || []` pattern, swallowing every PostgREST error into an empty result (a report that failed looked identical to a report with no data). All 13 now surface the error instead of hiding it. This is the "swallowed-error" bug class (see §10).
- **P&L accrual rebuild (PR #106):** the Profit & Loss report was rebuilt as a proper accrual income statement (revenue earned vs. expenses incurred in the period), replacing the earlier cash-mixed logic.
- **Expense/supplier/cash-flow/balance-sheet rebuild (PR #107):** the remaining statements were rebuilt with every column re-verified against `information_schema.columns` first (per the rule in §6). Column traps fixed and catalogued in §10 — notably `expenses.expense_date` (not `date`), `expenses` has no `category`/`subcategory` text column (join `category_id`), `supplier_transactions.transaction_date`, and `suppliers.company_name` (not `name`) — while confirming that `production_log`/`damage_log`/`attendance`/`stock_movements`/`vehicle_fuel_log` genuinely do have a `date` column and must NOT be "fixed."

**H. Edit-freedom / payroll-lock gating (PRs #108, #109)**
- **Roster/loading payroll-lock gating (PR #108):** roster and truck-loading rows Edit/Delete are now gated on the linked payroll's status — rows belonging to a payroll that has advanced past draft (approved/paid) are locked to protect payroll integrity; unlinked or draft-linked rows stay editable.
- **Truck Loading date-range filter (PR #109):** the Truck Loading log gained a from/to date-range filter and a null-date toggle (to surface undated legacy rows), plus a signpost pointing to the payroll flow — reusing the range-picker pattern built for payroll in Session 20.

**I. Multi-role access control (PR #110)**
- Introduced effective-roles: a user's primary role plus any active (non-revoked, non-expired) grants, returned by the `my_effective_roles()` RPC and attached to the profile via `attachEffectiveRoles`. New `src/lib/roles.js` exports `effectiveRolesOf(userProfile)` (falls back to `[userProfile.role]`) and `hasRole(userProfile, ...roles)` (checks primary OR grant — for *delegatable* permissions only).
- Nav is now the UNION of the pages allowed by every effective role; the ICO/BOARD read-only CSS masks are relaxed on `grantedPages`. New MD-only `RoleGrantsManager` screen (list/grant/revoke, with a `check_role_conflict` separation-of-duties warning) backed by `authService.listActiveGrants/checkRoleConflict/grantRole/revokeRole`.
- **Deliberately left as PRIMARY-role checks (NOT converted to `hasRole`):** MD-only authority, the approval-chain actor gates, and the button-level checks in four files (Labour, Reports, Maintenance, FinancialStatements). These were itemised in the PR as intentionally deferred so a granted role cannot silently inherit money-authority; converting them is a future scoped task (see §4).

---

### 🔵 SESSION 22 (2026-07-14) — PHASE 6 DESIGN-LOCK: OPERATIONAL EXCELLENCE (PLANNING ONLY, PR #91)
**No code/schema. Design only. Full locked design in §9. Landed via docs-only PR #91 (adds §9 to this document).**
- Out of an MD-commissioned external benchmarking pass (precast operation vs. global/Nigerian standards — OEE/TPM, NIS 87, imported-parts lead times, Abuja demand), the MD ratified a five-sub-phase Phase 6 roadmap (6A maintenance/downtime, 6B curing enforcement, 6C spare parts, 6D fleet status, 6E role-KPI dashboard/reminders) with a priority-ordered sequencing keyed to the report's own gap ranking. Enforcement/penalty design and the "phase 3" scorecard are explicitly out of scope for this phase.
- Numbered as its own session (like Session 13's Phase 5 re-plan) because it is a distinct, MD-ratified design event even though it shipped no code. Build began the following session (Session 23, PRs #92 onward).

---

### ✅ SESSION 21 (2026-07-14) — DEAD TABLE CLEANUP + LABOUR DASHBOARD + STAFF MESSAGING + NOTIFICATION BELL
**PRs: #84 (dead deliveries table cleanup), #85 (labour & loading dashboard widget), #86 (staff messaging system), #87 (notification bell), #88 (messages shortcut button). All merged. DB changes applied via planning-chat migrations (deliveries table drop; messaging schema; notifications schema + triggers; user_profiles_directory is_active column; fn_is_conversation_participant SECURITY DEFINER function; fn_resolve_user_by_name helper).**

**A. Dead deliveries table cleanup (PR #84 + planning-chat DB migration)**
- `Reports.jsx`'s damage report section was querying `delivery:delivery_id(waybill_number)` — a PostgREST embed through the legacy `deliveries` table using a `damage_log.delivery_id` FK. The `deliveries` table had zero rows and no `waybill_number` column at all (structurally stale, not merely empty), so this query silently returned null for every waybill number on every damage row. The actual waybill linkage — `damage_log.waybill_id` pointing directly to `waybills.id` — was added in Session 18 and had 5 populated rows, but was never wired into the query. Fixed to use `waybill:waybill_id(waybill_number)` — 5 damage rows now show real waybill numbers instead of null.
- `deliveriesService` export removed from `src/services/deliveries.js` (26 lines confirmed dead: zero call sites found anywhere in the app via global search before deletion). The co-located `waybillsService` in the same file was not touched — it remains in active use throughout the codebase.
- After the code PR merged: planning-chat applied a DB migration dropping `damage_log.delivery_id`, `waybills.delivery_id`, and the `deliveries` table itself. The §4 and §7 "known dead table" item is now fully closed.

**B. Labour & Loading dashboard widget (PR #85)**
- Four new `StatCard` elements added to the main `Dashboard` component in `src/App.jsx`, forming a "Labour & Loading" section below the existing stat rows:
  - **Blocks Loaded This Week** — total `quantity_loaded` from `truck_loading_log` for the current Sunday–Saturday week (week convention: most recent Sunday via `d.setDate(d.getDate() - d.getDay())`, consistent with Labour.jsx's existing convention).
  - **Active Loaders Today** — distinct `labour_id` values from `truck_loading_loaders` joins on today's loading log rows.
  - **Pending Payroll** — count of `weekly_labour_payroll` rows in `['draft', 'ico_approved', 'md_approved']` states. Card is clickable (wrapper div `onClick` — `StatCard` has no `onClick` prop); navigates to the Labour page.
  - **Roster Headcount Today** — count of `daily_roster_entries` rows for today's `daily_roster` date. DB structure verified before implementation: `daily_roster` is one aggregate header row per date; per-worker detail lives in `daily_roster_entries` (confirmed live query before approving the PR).
- All four cards gated to `production_manager, assistant_production_manager, logistics_manager, hr_officer, ico, md, board_member`. The section is hidden entirely for roles outside this list. Data fetched in parallel via `Promise.all` inside the existing dashboard stats load effect, guarded by `can(...)` before the fetch.

**C. Staff messaging system (PR #86 + two DB-only fix rounds)**
- New messaging schema (applied via planning-chat before PR): `conversations` (id, is_group, name, created_by), `conversation_participants` (conversation_id, user_id, last_read_at — per-participant read tracking, not per-message), `messages` (id, conversation_id, sender_id, body, created_at). Supports both 1:1 DMs and named group threads. Open messaging: any staff member can message any other, confirmed with MD before build.
- Design note: an earlier 1:1-only schema using `sender_id`/`recipient_id` directly on `messages` was redesigned (before any app code was written against it) once group messaging was raised as a requirement.
- **New files:** `src/services/messages.js` (7 methods: `getAllUsers`, `getInbox`, `getTotalUnread`, `getMessages`, `sendMessage`, `markAsRead`, `findExistingDM`, `createDM`, `createGroup`) and `src/components/Messages.jsx` (full messaging UI: inbox list, thread view, new-conversation modal for DM and group creation). Registered in `App.jsx` nav (Account section) and pages map; unread badge in sidebar via `unreadMsgCount` state polled every 30s.
- **Bug caught before merge (RLS):** the initial implementation resolved names via PostgREST FK embeds through `user_profiles` and queried `user_profiles` directly in `getAllUsers`. `user_profiles` is RLS-restricted to `id = auth.uid() OR role = 'md'`, making the feature functional only for the md role — all other roles would see empty pickers, "Unknown" for every inbox conversation partner, and no sender names in threads. Fixed by routing all cross-user name lookups through `user_profiles_directory` (the established RLS-unrestricted view used throughout the app for exactly this case) with a batched `.in()` resolve-and-merge pattern. PostgREST FK embeds removed entirely for name fields (views do not carry FK metadata for auto-embedding).
- **Follow-up (user_profiles_directory is_active):** after the RLS fix, the user picker still showed deactivated staff (confirmed: EMMANUEL IGBUDU, deactivated). `user_profiles_directory` was extended via planning-chat migration to expose `is_active`; `.eq('is_active', true)` filter added to `getAllUsers()`.
- **Two post-merge DB-only fixes (no app code changes):**
  - (1) Infinite recursion in `conversation_participants` RLS policy: the SELECT policy subqueried `conversation_participants` from within a policy on that same table, causing Postgres to re-apply the policy to its own subquery indefinitely. Fixed via a `SECURITY DEFINER` helper function `fn_is_conversation_participant(conv_id, uid)` that runs outside RLS, used in the SELECT policies for all three tables (`conversations`, `conversation_participants`, `messages`).
  - (2) A conversation creator could not see their own freshly-created conversation immediately after insert: PostgREST's insert-then-select-back pattern failed RLS on `conversations` because the `conversation_participants` row (which the SELECT policy checked) did not exist yet at insert time. Fixed by adding `created_by = auth.uid()` as an alternative allowed condition in the `conversations` SELECT policy, so the creator sees the row before their participant row is written.

**D. Notification system — Phase 2 of 3 (PRs #87 + #88)**
- DB schema (applied via planning-chat before PR #87): `notifications` table (`id, recipient_id, type, title, body, related_table, related_id, read_at, created_at`) with RLS restricting each user to their own rows and a trigger blocking all column updates except `read_at` (prevents notifications from being altered after delivery).
- Event triggers wired into four existing approval chains, firing on status transitions:
  - `payment_requests`: notifies the next actor's role on each status advance (e.g. md when ICO approves), and the original requester on terminal outcomes (disbursed, queried, recalled, rejected). `requested_by` on this table is a UUID, resolved directly.
  - `weekly_labour_payroll`: notifies on status transitions through the approval chain plus the requester on paid/rejected outcomes.
  - `lpo_orders`: notifies the MD on submission (INSERT), and the submitter on the MD's decision (approved/rejected). `submitted_by` is a text name, resolved via `fn_resolve_user_by_name`.
  - `delivery_schedules`: notifies the schedule-approvals role on submission, the requester on approval/rejection.
- **`fn_resolve_user_by_name` helper:** three of the four tables (`lpo_orders.submitted_by`, `weekly_labour_payroll.prepared_by`, `delivery_schedules.created_by`) store the requester as a text name rather than a UUID. The helper does a case-insensitive `full_name` lookup in `user_profiles_directory`, returns `null` on zero or ambiguous matches, and the trigger silently skips the recipient notification rather than risk notifying the wrong person. All triggers verified live with real insert/transition tests before the UI spec was written.
- **PR #87 — notification bell (`src/services/notifications.js` + `src/components/NotificationBell.jsx`):** fixed-position bell icon (top-right, desktop `right: 28px` / mobile `right: 12px`; `zIndex: 400`) with red unread count badge. Polls unread count every 45s. Dropdown shows most recent 30 notifications, colour-coded by type (`action_required` amber / `approved` green / `rejected` red / `info` blue), with relative timestamps, 2-line body clamp, and a "Mark all read" shortcut. Clicking a notification marks it read and navigates to the relevant page: `payment_requests → payment_requests`, `weekly_labour_payroll → labour`, `lpo_orders → lpo_approvals`, `delivery_schedules → schedule_approvals`. Navigation is page-level only — no deep-link to a specific record (none of the four target pages support selected-record routing yet; noted in PR description rather than built around).
- **PR #88 — messages shortcut button (`src/components/MessagesBell.jsx`):** fixed-position chat icon button immediately left of the notification bell (`right: 74px` desktop / `right: 56px` mobile — 36px button + 10px/8px gap from the bell's right edge). Same visual language as `NotificationBell` (36×36px surface button, identical badge pill). Badge shows `unreadMsgCount` if > 0 — reuses the existing state already powering the sidebar Messages badge; no new polling, no new service calls. Click navigates to the messages page via the same `onNavigate` handler. Does not replace the sidebar nav item or its badge — this is an additive quick-access shortcut.
- **Phases 1 and 3 explicitly discussed and deferred:** Phase 1 (role-responsibility reminders — nudge each role when items are overdue for their action) and Phase 3 (performance tracking dashboards from notification data) were both raised and parked. Phase 1 needs a real, agreed definition of expected response times per role and per notification type before building — guessing wrong risks notification fatigue and the feature being disabled entirely. Phase 3 needs real usage data from the running Phase 2 system first. Both recorded as forward goals in §4 (not resolved, explicitly parked).

---

### ✅ SESSION 20 (2026-07-13) — SIDEBAR REGROUP + PAYROLL RANGE/DRAFT REBUILD + PAYMENT-REQUEST FILTER + CURING DAMAGE TRACKING
**PRs: #78 (sidebar-regroup, docs-only nav change), #79 (payroll-week-nav), #80 (payroll-range-picker), #81 (payment-requests-status-filter), #82 (curing-damage-kpi-and-batches). All merged. DB changes applied via planning-chat migrations: weekly_labour_payroll period columns + payroll_id FKs (PR #80 schema); damage_log curing stage + batch_id FK (PR #82 schema); advance_weekly_payroll() cascade + backfill (PR #80 follow-up).**

**A. Sidebar navigation regroup (PR #78)**
- The old Operations section had grown to 11 unrelated items. Restructured `navItems` into five domain sections: Overview / Production / Logistics / HR & Workforce / Finance (Sales/Approvals/Analytics unchanged).
- Every `id`, `label`, and `icon` value is byte-identical to before — pure regroup with zero logic change. `ROLE_PAGES` is keyed on `id` so all role-visibility rules were unaffected.
- Staff, Labour, Disciplinary, Attendance Kiosk, Attendance Flags, Leave Requests, Salary Advances all moved under **HR & Workforce**. Advances and Leave moved from Finance. Finance retains Accounting and Payment Requests.

**B. Payroll week navigation UX (PR #79)**
- Added `shiftWeek(dateStr, weeks)` helper function in `src/components/Labour.jsx` near the other date helpers: shifts a Saturday date string by `weeks × 7` days, returns `YYYY-MM-DD`.
- `WeeklyPayrollTab` date-selector row gained **prev (‹) / next (›) buttons** flanking the date input. Each calls `setWeekEnding(shiftWeek(weekEnding, ±1))`; the existing `useEffect` on `loadWeekData` fires automatically.
- **Status badge** shown inline after "Load Week", derived from `payrollRecords` filtered to the current `subTab` payroll_type. States: No payroll (gray) / Draft (amber) / Paid (green) / verbatim fallthrough for other real states (ico_approved, md_approved, etc.).

**C. Flexible date-range payroll selection, production + loading (PR #80; DB via planning-chat migration)**
This was the major build item of the session.

*Schema changes (applied via planning-chat before PR merge):*
- `weekly_labour_payroll` gained `period_start date` and `period_end date` columns (additive; `week_ending` is still populated as `period_end` for backward compatibility with PDF/XLSX/status-board code that reads it).
- `UNIQUE(week_ending, payroll_type)` constraint on `weekly_labour_payroll` was dropped — custom date ranges can share a Saturday week_ending.
- `daily_roster.payroll_id uuid FK → weekly_labour_payroll.id` and `truck_loading_log.payroll_id uuid FK → weekly_labour_payroll.id` added as the real "already linked to a payroll" guard, replacing week-bucket matching.

*UI rebuild (PR #80):*
- `WeeklyPayrollTab` rebuilt with a **date-range picker** (From / To date inputs replacing the single week-ending input), prev/next buttons shifting both ends by 7 days, and a "Load Range" button.
- **Row-level checkbox selection:** all `daily_roster` / `truck_loading_log` rows in the fetched range are shown in a source-rows table above the worker summary. Unassigned rows (`payroll_id IS NULL`) pre-selected; rows linked to the current draft pre-selected + badged "This Draft"; rows in other payrolls dimmed + checkbox disabled + badged "Other". Select-all checkbox in header; worker aggregation recomputes live from checked rows only.
- **Draft-edit mode:** if a `weekly_labour_payroll` draft record is detected, the "Generate Payroll" button becomes **"Update Draft"** — saves recalculated totals to the existing record without creating a new INSERT. A "— editing draft" indicator shown next to the status badge. This allows adding or removing rows from an existing draft rather than starting over.
- **Generate Payroll:** staleness guard re-fetches `payroll_id` on selected rows before inserting; aborts if any were claimed since page load. On success: INSERTs `weekly_labour_payroll` with `period_start`, `period_end`, `week_ending = rangeTo`; UPDATEs each selected `daily_roster` / `truck_loading_log` row to set `payroll_id = newId`.
- **Recent Payrolls list:** "Period" column now shows `period_start – period_end` range for new records; falls back to `week_ending` for old ones. `openPayroll()` from the list restores `rangeFrom` / `rangeTo` from the clicked record.
- **Historical badge on `RosterCreateForm`** date input: amber "Historical" badge when the selected roster date is before today.

*Bug caught and fixed before merge:*
- Initial implementation detected an existing draft using `.eq('week_ending', rangeTo)` — still week-bucket matching, defeating the feature for the most common real case (widening a draft's range after creation). Fixed to two-step detection: (1) fetch `daily_roster` / `truck_loading_log` rows for the range; (2) collect distinct `payroll_id` values from those rows; (3) fetch `weekly_labour_payroll` by `.in('id', linkedIds)`. A visible warning is surfaced if a range spans multiple distinct draft payrolls for the same type (edge case; admin resolution required).

*Follow-up DB fix (planning-chat, after PR merge):*
- `advance_weekly_payroll()` RPC previously never cascaded a payroll reaching `paid` status to the linked `daily_roster` / `truck_loading_log` rows' own `payment_status` column — those rows stayed `'unpaid'` regardless of their payroll's status.
- Fixed inside the RPC: when a payroll is marked paid, it now updates `payment_status = 'paid'` on all rows whose `payroll_id` matches.
- Backfilled: 17 rows (5 `daily_roster`, 12 `truck_loading_log`) whose payrolls were already paid but hadn't inherited the status.

**D. Payment request status filter + Outstanding Disbursement card (PR #81)**
- **Full 7-status filter bar** (`draft` / `ico_approved` / `md_approved` / `funded` / `disbursed` / `queried` / `closed`) added for every role, including initiators — who previously had no filtering at all. Filter takes precedence over the existing Action Queue / All / Queried 3-way toggle when active; selecting "All" restores the toggle's normal behavior. The existing toggle is not modified.
- Each status button shows a count badge for non-zero statuses. Empty-state message is status-aware ("No ico_approved requests." instead of the generic queue message) when a filter is active.
- **Outstanding Disbursement stat card** showing total ₦ sum + request count whenever `status = 'funded'` requests exist. Positioned between the page header and the create/backfill forms. Scoped automatically: initiators see `listMine()` results (their own funded-but-undisbursed total with "(your requests)" label); reviewer roles see company-wide. Interpretation: `funded` = accountant has run `mark_funded`, money is committed, `mark_disbursed` has not yet been called — flagged in PR description for MD confirmation.
- `recalled` and `cancelled` statuses visible in `statusColor` map but not confirmed as live state machine values — left out of the filter buttons, accessible under "All".

**E. Trading Margin Report ICO access — decision only, no code change**
- Confirmed: ICO stays excluded from `get_order_trading_margin()`. Current RLS/RPC already reflects this (gated to `bdm`, `md`, `accountant`, `board_member` only). Open S17 decision item closed with no migration or code change required.

**F. KPI stacking-stage split + curing damage entry (PR #82; DB via planning-chat migration)**

*Schema changes (applied via planning-chat before PR):*
- `damage_log.stage` CHECK constraint gained a `'curing'` value: Store Officer custody window (from batch handover through curing/picking/loading until they sign the waybill). `'stacking'` now means specifically pre-handover, PM/Assistant PM custody only.
- `damage_log.batch_id uuid FK → batches.id` added for curing-stage entries. `production_log_id` left unchanged for production/stacking-stage entries.
- 7 existing `damage_log` rows reclassified from `'stacking'` to `'curing'` (those logged after their batch's `created_at` = the handover moment). Done; no further data action required.
- `damage_log.recorded_by` FK retargeted from `staff(id)` to `user_profiles(id)` — the app only has `userProfile.id` (auth UUID from `user_profiles`) on hand at runtime; `staff.id` is a separate UUID in this schema and would have been a dangling reference. Confirmed zero existing rows had `recorded_by` populated, so no migration of existing data was needed.

*KPIDashboard.jsx fix (PR #82):*
- Damage aggregation previously only recognized `['production','stacking']` and `'delivery'` stages — curing-stage rows were silently invisible in all KPI totals, including the 7 newly reclassified rows.
- Added `dmgCuring = dmgLog.filter(d => d.stage === 'curing').reduce(...)`. `dmgProduction` definition left exactly as-is (PM/APM combined total, still correct).
- New **"Curing/Yard Damage (Store Officer)"** KPICard in the Production tab's Damage Analysis section (purple accent, % of produced sub-text). Grid widened from 3 to 4 columns.
- Added to PDF export table under PRODUCTION alongside the existing Production Damage row.

*New Batches page feature (PR #82):*
- `Batches` component now receives `userProfile` prop; render call updated accordingly.
- **"Log Damage" button** added per active batch row — visible only when `['store_officer', 'md'].includes(userProfile?.role)`. Role casing confirmed `'store_officer'` (lowercase underscore) from `ROLE_PAGES` at line 136, consistent with all other role checks in the file. Button hidden on exhausted batches (no remaining stock to deduct from).
- Opens a **modal** with: quantity damaged (required), date (defaults to today, amber "Historical" badge if backdated — same pattern as `RosterCreateForm`), optional notes.
- On submit: `productionService.logDamage({ stage: 'curing', batch_id, block_type, quantity_damaged, date, notes, recorded_by: userProfile.id })` — no `production_log_id` set on this path; calls `batchesService.reduceStock(batch.id, qty)` (existing service method that decrements `qty_remaining`, clamps at 0, flips status to `exhausted` when zero — same code path used by waybill/delivery picking); calls `finishedGoodsService.decrease(block_type, qty)` (fire-and-forget pattern already used by batch edit and delete in the same component).

---

### ✅ SESSION 19 (2026-07-13) — DELETION AUDIT TRAIL + TRUCK LOADING CLEANUP + LOADING/WAYBILL REDESIGN
**PRs: #71 (invoice-and-order-delete), #72 (truck-loading-cleanup), #74 (truck-loading-features), #75 (store-officer-dropdown-fix), #76 (waybill-driver-filter). DB-only changes applied via planning-chat migration: deletion_log table + triggers; duplicate truck_loading_log row cleanup + UNIQUE INDEX on waybill_id; '9 Inch 3 Hole Block' product split + loading rate. PR #73 was docs-only (partial S19 notes, superseded by this entry).**

**A. Deletion audit trail (DB — planning-chat migration; code via PR #71)**
- `deletion_log` table: captures deleted-row snapshots for invoices, payments, orders, waybills, and truck_loading_log. Columns: table_name, record_id, snapshot (jsonb), deleted_by, deleted_at.
- Trigger fires on DELETE from each covered table and writes a row to `deletion_log` before the row is removed — durable audit record without relying on application logic.
- All triggers (covering all five tables) were applied via planning-chat migrations — entirely DB-only work, separate from PR #71's app-code changes.

**B. Invoice deletion + order deletion (PR #71)**
- Single-invoice delete added (MD-only, confirm-gated). Guard: if the invoice has any linked payments, deletion is blocked with a clear message — must clear or void payments first.
- Order deletion added with the same payment-guard on both the client side (UI blocks before submit) and DB side (enforced even on direct API calls).
- Before this PR, the only removal path was deleting the whole parent order — cascading all other invoices, payments, and waybills on the order. A targeted single-invoice delete resolves that.

**C. Truck loading duplicate cleanup + unique index (DB — planning-chat migration)**
- 9 waybills had duplicate `truck_loading_log` rows: the S18 waybill→loading sync trigger ran against pre-existing waybills that already had a manual log entry, creating one extra row per affected waybill.
- Duplicate rows posed ~₦28,800 in phantom payroll exposure — loaders would have been paid twice for those trips on the next loading payroll run.
- Duplicates cleared; `UNIQUE INDEX` added on `truck_loading_log(waybill_id)` to prevent recurrence. Any future INSERT that would create a second log row for the same waybill surfaces as Postgres error 23505 — caught in the TruckLoadingPage UI with a clear message (PR #74).
- Live verification: zero duplicate rows post-cleanup; unique constraint proven by attempted duplicate INSERT.
- **Also confirmed via this audit:** zero duplicate active rows exist in `truck_loader_assignments` — the S18 URGENT flag for BWR-100XB is fully closed (see §4).

**D. Dead code removal + rates-tab crash fix (PR #72)**
- `TruckLoadingTab`, `AssignLoaderForm`, `LoadingLogForm`, `LoadingWeeklySummary` and their render branch removed from `src/components/Labour.jsx` (~443 lines). These components had been unreachable since the S17 payroll consolidation (PR #68) and contained a hardcoded ₦8/block rate predating the per-product rate table.
- Rates tab crash fixed: `truckLoadingService.getRates()` called `.order('created_at')` — `truck_loading_rates` has no `created_at` column (only `updated_at`). Fixed to `.order('updated_at')`.

**E. '9 Inch 3 Hole Block' product split (DB — planning-chat migration)**
- New product record created for '9 Inch 3 Hole Block', separated from '9 Inch (Nigeria Standard)' (the local-resale catalog entry from the S17 naming-collision fix). Own truck loading rate configured.
- No app-code change required — the product appears in all product dropdowns via the existing products table query.

**F. Loading/waybill redesign (PR #74)**
- **Loader picker on Waybills form:** searchable multi-select. On vehicle selection, auto-populates loaders from `truck_loader_assignments` (standing crew for that vehicle). Per-trip override: any user change triggers `truckLoadingService.syncLoaders()` after save. Semantics: `waybillLoaders = null` = don't override the S18 trigger's auto-population; any array (even empty) = explicit selection, sync after save.
- **`signed_by_name` field:** free-text "Receiver's Signature (Name)" — the person who physically signed at the delivery site; distinct from `receiver_name` (the customer's registered name). Writes to `waybills.signed_by_name`.
- **Store officer FK:** replaced the old free-text `store_officer` field with a `store_officer_id` FK dropdown bound to `staff.id`.
- **Edit action on loading log entries:** edit form on TruckLoadingPage. Blocked when `payment_status = 'paid'` — paid entries locked to protect payroll integrity, consistent with the S18 trigger's paid-entry lock.
- **Waybill picker + backfill mode:** log form on TruckLoadingPage gains a waybill selector, filtered to waybills not yet linked to any existing log entry (client-side Set lookup on `waybill_id`). Backfill toggle allows logging a historical trip not auto-created by the S18 trigger. Postgres 23505 on duplicate waybill_id surfaces as a clear UI message.

**G. Store officer and driver dropdown fixes (PRs #75, #76)**
- Both dropdowns were listing all staff unfiltered. Root cause: `staff.role` stores `'Store Officer'` and `'Driver'` (capitalized, space-separated) but the filter code compared against lowercase enum-style values — returning no matches.
- Fix: `staff.filter(s => s.role?.trim().toLowerCase() === 'store officer')` and `=== 'driver'` respectively. Case-insensitive match against the actual stored string, same pattern used throughout the codebase for role filters.
- PR #75 also relabeled the waybill field from "Signed By (On-Site)" → "Receiver's Signature (Name)" and updated the placeholder. PR #76 dropped the `({s.role})` suffix from driver option labels (redundant once the list is role-filtered).
- Both PRs merged.

**H. KPI tracking goal — chain of custody (recorded, not yet built)**
- Goal: tie block breakage to whoever had custody at the time. Chain per MD: Production Manager/Assistant PM (batching through yard stacking count) → Store Officer (from batch-number handover through supervising loading, until they sign the waybill) → Driver (from waybill signature through delivery, until customer sign-off).
- Stacking-stage attribution gap: `damage_log.stage = 'stacking'` conflates two different custody holders (pre-handover PM/APM vs. post-handover Store Officer) into one label. Needs either a split stage value or a handover timestamp before any KPI can attribute stacking-stage damage correctly. See §4 for detail.
- Not yet scoped as a build item.

---

### ✅ SESSION 18 (2026-07-12) — WAYBILL→TRUCK LOADING SYNC + TRANSIT-DAMAGE DRIVER LINKAGE (DB ONLY)
**No code PRs — all changes applied directly by the planning chat via `apply_migration`. No app code changed.**

**A. Waybill → Truck Loading sync trigger**
- New trigger function `fn_sync_waybill_to_truck_loading()` on the `waybills` table (fires on INSERT, UPDATE, DELETE).
- On INSERT/UPDATE: auto-generates or refreshes a `truck_loading_log` row for the waybill, sourcing the crew list from `truck_loader_assignments` (active assignments for the vehicle at the time of the waybill). Also writes the corresponding `truck_loading_loaders` rows.
- On DELETE: removes the linked `truck_loading_log` row (and its loader rows via cascade) unless the log entry has already been included in a paid payroll run — paid entries are locked from overwrite/deletion to protect payroll integrity.
- Helper function `apc_map_block_type_to_product_id()` maps block type strings to `products.id` for the log insert.
- **Effect:** every waybill save now automatically keeps truck loading records in sync without manual double-entry.

**B. FK fix — `truck_loading_log.waybill_id` ON DELETE action**
- The foreign key `truck_loading_log_waybill_id_fkey` was missing an `ON DELETE` clause (defaulted to RESTRICT), which would have blocked deletion of any waybill that had a linked loading log row.
- Fixed to `ON DELETE SET NULL` — waybill deletion now nulls the `waybill_id` on the loading log rather than being blocked.

**C. Transit-damage driver linkage**
- Added `damage_log.waybill_id` column — a proper FK to `waybills` (nullable; not all damage is transit damage).
- Backfilled 5 existing delivery-stage damage records against their respective waybills.
- New trigger `fn_autolink_delivery_damage()` on `damage_log` (INSERT): inspects the `notes` text for a waybill reference and auto-populates `waybill_id` on future transit-damage entries.
- **Effect:** driver-level damage reporting is now possible via the join chain `damage_log → waybills → driver_id → staff`. Previously there was no programmatic link between a transit-damage record and the driver who made the delivery.

**D. Known issues logged (not yet fixed)**
- **Duplicate active row in `truck_loader_assignments`** for one loader on vehicle BWR-100XB — this loader would receive double credit on any loading payroll run that covers that vehicle. Other trucks have not been audited for the same pattern. Needs an audit query and dedup before the next payroll cycle that touches BWR-100XB.
- **`damage_log.delivery_id` / `deliveries` table confirmed dead** — `deliveries` has 0 rows; the `delivery_id` FK on `damage_log` is a legacy column from an earlier design that was never used. Candidate for cleanup in a future housekeeping pass.

### ✅ SESSION 17 (2026-07-10/11) — PHASE 5b/5c COMPLETE + TRUCK LOADING REBUILD + HISTORICAL BACKFILL
**PRs: #59 (payment-requests-history), #60 (payment-request-edit), #61 (payment-request-closure), #62 (truck-loading-page — initial standalone build), #63 (bank-statement-reconciliation), #64 (pr-bank-matching), #65 (disbursement-source-account), #66 (backfill-payment-requests), #67 (trading-margin-report), #68 (truck-loading-consolidation — final rebuild). All merged. DB changes applied via planning-chat migrations as usual.**

**A. Phase 5b closure logic (PRs #59–61)**
- `advance_payment_request` now handles `close` and `override_close` actions.
- Closure is evidence-gated per category's `closure_mechanism`: stock-movement link required for `stock` category; vehicle-log link for `vehicle`; truck-loading-log link for `loading`; external-haulage-log link for `haulage`; receipt attachment for `receipt`. Service/cash categories expect a receipt — policy-based, not a hard block.
- Override close is a dual-actor mechanism (accountant OR MD); each override is logged with actor so accountant-overrides-own-disbursement is visually distinguished (self-review mitigation, per Decision 13).
- A self-review override reporting view (`payment_request_override_report` or equivalent) surfaces all logged overrides to MD/ICO.
- **History view (PR #59):** the payment-request detail modal gains a full audit trail (status transitions, actors, timestamps) — same pattern as payroll/advance/disciplinary audit tables.
- **Edit-while-draft (PR #60):** initiators can edit a payment request while it is in `draft` status; edit is locked once it moves to ICO review.

**B. Truck loading rates + payroll — built, then partially rebuilt (PRs #62, #68)**
- **Initial build (PR #62, Stage B):** Per-product trip-tiered rate table (`truck_loading_rates`) added, fixing a flat hard-coded ₦8/bag rate that had left the feature unused since beta. A new dedicated payroll-approval table (`truck_loading_payroll`) and its RPCs (`generate_truck_loading_payroll`, `advance_truck_loading_payroll`) were built and the Payroll tab wired up in the standalone TruckLoadingPage.
- **Redundancy identified same session:** The new payroll table duplicated a proven, already-in-use mechanism — `weekly_labour_payroll` with `payroll_type='loading'`, with 4 completed real cycles pre-existing and correctly used by the existing `WeeklyPayrollTab` in `Labour.jsx`. Critically, the existing P&L and cost-per-unit reports already read from `weekly_labour_payroll` specifically; the new table would have been invisible to cost reporting if left in place.
- **Consolidation (PR #68):** New redundant payroll table, its RPCs, and the old broken `TruckLoadingTab` entry-logging UI in `Labour.jsx` all removed. Rate/pricing logic and the standalone `TruckLoadingPage` kept. All payroll flow consolidated onto the one proven `weekly_labour_payroll` path via `WeeklyPayrollTab`. Delete capability added for initiators (entry deletion is blocked once a payroll run covering it has moved past draft). Historical-entry badge added: if `log.date < log.created_at.split('T')[0]` the row is flagged amber "Historical" — confirms a back-entered trip rather than a same-day punch.

**C. Phase 5c — bank reconciliation (PRs #63, #64)**
- **Account hygiene (DB — planning-chat migration):** duplicate bank account records removed; real Moniepoint account number recorded in `bank_accounts`. Live account count now correct.
- **Match-state machine (RPC-guarded — planning-chat migration):** `suggested` → `confirmed` / `rejected` with full audit trail. The existing client-side unguarded writes to `bank_transactions` are replaced by `suggest_bank_match(p_bank_transaction_id, p_matched_to_type, p_matched_to_id)` and `confirm_bank_match(p_bank_transaction_id, p_action, p_reason)` RPCs. A confirmed match cannot be re-matched without a reject first.
- **Whole-file reconciliation gate on statement import (PR #63):** opening + credits − debits = closing, verified before the import batch is written. Prefers the bank's own stated totals over row-summation when present (Moniepoint header totals; Taj TRANS SUMMARY). If the check cannot run at all (data missing), the user receives an explicit acknowledgment prompt — never silently skips. Any arithmetic mismatch rejects the entire file; partial ingestion is forbidden.
- **Reference-based auto-matching (PR #64):** `APC-PR-#####` embedded in bank narrations is matched against `payment_requests`. **Amount-agreement gate is strict:** a reference match with a mismatched amount is flagged as a discrepancy, never auto-confirmed. Matching creates a `suggested` match; accountant confirms. UI surfaces all suggested matches in a review queue.
- **`payment_requests.bank_account_id` required on non-cash disbursement (PR #65):** the disbursement modal now requires selecting the source bank account before the `disbursed` action can be submitted. `advance_payment_request` receives `p_bank_account_id` and records it on the request row.

**D. Historical backfill (PR #66)**
- `payment_requests.transaction_date` column added — the actual date money moved, separate from `created_at` (when the digital record was entered).
- `backfill_payment_request()` RPC: lands directly in `disbursed` status (skips the live approval chain, since real approval already happened informally before the system existed). Open to initiator roles + md. A mandatory historical note field is required on every backfill submission.
- `query` and `resolve_query` actions on `advance_payment_request`: ICO or accountant can flag a backfilled entry for correction without triggering a live dispute; the initiator can submit a corrected note/amount; the querying role resolves. Keeps back-data corrections auditable without a full re-submission cycle.
- On-behalf-of user picker uses `user_profiles_directory` (the RLS-safe view accessible to all authenticated roles), not the raw `user_profiles` table which is restricted to HR/MD.

**E. Trading/resale corrections (DB — planning-chat migrations)**
- "9 Inch" product (leftover test-data debris, not a real product) renamed to "9 Inch (Nigeria Standard)" and repurposed as the actual local/Nigeria-standard resale catalog entry — resolves the S16 naming-collision deferral.
- A real live order (APC-INV-2026-2381) found mis-tagged as `source_type='manufactured'` when it was actually a resale order — corrected.
- `order_items.cost_basis` auto-sync trigger: whenever a linked Trading Purchases payment request reaches `disbursed`, its `amount` is added to (not overwrites) `cost_basis` on the linked `order_item`. Accumulates across partial/installment payments — supporting the 50%-now-50%-on-delivery pattern.

**F. Full landed-cost margin — resolves S16 deferral (PR #67)**
- `order_trading_margin` view + `get_order_trading_margin(p_order_id uuid DEFAULT NULL)` RPC (role-gated: `bdm`, `md`, `accountant`, `board_member`). Attributes fuel and loading costs to a specific order via the existing `waybills → vehicle_fuel_log / truck_loading_log` link (no new columns on waybills). External-haulage cases use `external_haulage_log.order_id` (new column).
- **TradingMarginReport UI in `App.jsx`:** gross margin (sale − purchase_cost) vs. true margin (sale − landed_cost) side by side. RPC returns raw cost columns only; all derived fields (`gross_margin`, `landed_cost`, `true_margin`) computed client-side at `setRows` using stable aliased names — prevents repeated field-name divergence across components.

**G. Miscellaneous real fixes (DB — planning-chat migrations)**
- **`suppliers_select` RLS widened:** initiator roles (production_manager, logistics_manager, bdm, hr_officer) were unable to see any active vendors at all when creating a payment request — oversight-role-only was an oversight in the original policy. Fixed to grant `status='active'` vendor SELECT to all authenticated roles (the payee's company name and bank details are not sensitive).
- **Staff self-service ID card download:** `staff_photos_read` only ever covered oversight roles (HR/MD) reading others' photos; staff accessing their own photo for their own ID card download were blocked. Self-access rule added (`auth.uid() = owner`-style) so any linked employee can download their own ID card without HR having to do it.
- **NULL-role-bypass security sweep:** A pattern where `get_user_role() NOT IN ('list', 'of', 'roles')` silently evaluates to TRUE when the role resolves to NULL (unauthenticated/broken profile), found first in `get_kiosk_pin_sync` during an earlier fix that itself introduced the same bug. Swept across the entire schema — 9 pre-existing functions had the same latent vulnerability; all patched to `get_user_role() IS NOT NULL AND get_user_role() NOT IN (...)` or equivalent safe guard. Verified clean.
- **`reconcile_attendance_punches` access tightened:** the RPC was callable by any `authenticated` user, not just the pg_cron service role. `REVOKE EXECUTE FROM authenticated` applied; `service_role` retains access for the nightly job.

### 🔵 SESSION 16 (2026-07-09) — PHASE 5a BUILD: EXPENSE CATEGORIES + PAYMENT REQUESTS + TRADING/RESALE
**PRs: #51 (docs — Decision 10 Moniepoint empirics), #52 (docs — Decision 11 initiator roles), #53 (Phase 5a payment-request lifecycle frontend), #54 (trading/resale order items). Code PRs carry no DB changes. All DB changes applied via planning-chat migrations.**

*(Pre-note: S15 closed all four §8 pre-schema verification items — real Moniepoint xlsx empirics confirming both bulk-single-debit and per-beneficiary patterns + partial BULK_TRF_RFD refund edge case (Decision 10 updated); MD's initiator-roles ruling (Decision 11 recorded). Docs PRs #51/#52 merged against main after PR #50 landed. S16 is the first Phase 5a build session.)*

**A. expense_categories restructure (DB — planning-chat migration)**
- Cost-centre grouping: parent/group rows added to `expense_categories` so categories are organised by domain in the payment-request creation form.
- **Labour/Salaries deactivated** (`is_active = false`) — payroll and labour outflows are Decision 4 boundary items, governed by their own state machines; they must never appear as user-selectable options in the payment-request form. ICO/MD can reactivate if the boundary rule changes.
- New categories seeded consistent with the §8 Seeds list; notably **Trading Purchases** as the anchor category for resale cost links (§C below).
- Closure mechanism: the existing `is_active` flag (Decision 5) is the instrument; this restructure applies it to the Labour/Salaries group and documents the deactivation convention going forward — any category that falls inside an existing state-machine flow must be deactivated here, not deleted.

**B. Payee/vendor system (DB already live before S16; frontend — PR #56, separate from Phase 5a lifecycle PR #53)**
- `payment_requests.supplier_id` / `payee_name` / `payee_bank_name` / `payee_account_number` / `payee_account_name` / `category_other_note` columns live on DB. `create_supplier_from_payment_request(p_company_name, p_bank_name, p_bank_account_number, p_bank_account_name, p_contact_person, p_phone)` RPC live.
- **Save-as-vendor flow:** the creation form toggles between "Existing Vendor" (dropdown of `status='active'` suppliers, sets `supplier_id`) and "New Payee" (free-text payee fields). In New Payee mode a "Save as vendor for next time" checkbox calls the RPC on submit → new `suppliers` row created with `status='pending_verification'`, returned ID used as `supplier_id` on the request instead of free-text fields.
- **pending_verification gate:** pending vendors are surfaced in a "Pending Vendors" section within PaymentRequestsPage (md/ico/accountant only); approve button flips `status` to `active`. Pending vendors are excluded from the active-vendor dropdown but the payment request itself is not blocked — gate is on vendor promotion, not submission.
- **Others category note:** when the "Others" expense category is selected, a required free-text "Please describe" field bound to `category_other_note` is shown; client-side validation blocks submission without it.
- **Blocking issue (S16):** the DB constraint requiring `supplier_id IS NOT NULL OR payee_name IS NOT NULL` was live before the frontend shipped it — every submission through PR #53's form was failing. PR #56 is the unblocking fix.

**C. Trading/resale order items (DB already live before S16; frontend — PR #54)**
- `order_items.source_type` (text, NOT NULL, default `'manufactured'`; values `'manufactured'` | `'resale'`) — distinguishes APCL-produced stock from blocks bought in from a third-party partner for resale.
- `order_items.cost_basis` (numeric, nullable) — what APCL pays the partner for the resale item. Captures purchase cost only; full landed-cost margin deliberately deferred (see §4).
- `payment_requests.order_item_id` (uuid, nullable FK to `order_items`) — links a Trading Purchases payment request to the specific order item being funded, enabling future cost reconciliation.
- **Frontend (PR #54):** source-type toggle (Mfg / Resale) on every line item in the new-order and order-edit forms; resale rows highlighted amber; order detail shows a `Resale` badge with cost basis where set. BDM payment-request creation form surfaces an optional order → order-item linking panel when "Trading Purchases" is selected — order dropdown (all orders with resale items) filters to a per-order item sub-dropdown. Both dropdowns are optional; a Trading Purchases request can be submitted without an order link.
- `paymentRequestsService.create()` updated to thread `order_item_id` through to the insert.

**Two items explicitly deferred — not built, recorded in §4 to prevent re-invention:**
- Products table naming collision: "9 Inch" ambiguity between APCL-manufactured and local/Nigeria-standard resale variant (not yet a distinct product record).
- Full landed-cost margin on resale trades: delivery logistics cost attribution to a specific trade is wanted but deliberately not built — `cost_basis` is the foundation; the link to a waybill/delivery for freight attribution is the remaining piece.

### ✅ SESSION 14 (2026-07-07) — STORAGE-POLICY CLEANUP (planning-chat SQL, no code PR)
**Scope: storage-policy cleanup only. Phase 5 schema is the thread after this one — not started here.**

**Kiosk fix verified live (first check this session):** newest `attendance_punches` row (2026-07-06 05:11:06) has `photo_storage_path` populated (`has_photo = true`); the four rows immediately before it (2026-07-04, pre-fix) are null. Confirms the camera-capture fix from the attendance kiosk work is landing correctly in production, not a fluke.

**Storage RLS cleanup — replaced 4 permissive `public_*` policies + 3 receipts-specific leftovers with per-bucket role-scoped policies, one bucket at a time, additive-then-tighten (S6 pattern):**
- Bucket-level state checked first: all 5 target buckets (`receipts`, `lpo-documents`, `supplier-documents`, `vehicle-documents`, `attendance-photos`) were already `public: false` — no unauthenticated exposure at the bucket level. The gap was entirely at the `storage.objects` RLS layer: `public_insert` had **zero bucket restriction at all** (any authenticated user could write to any bucket, including `staff-documents`), and `public_select`/`update`/`delete` excluded only `staff-documents` — meaning any authenticated user (driver, marketer, etc.) could read/write/delete receipts, LPO docs, supplier docs, and vehicle docs directly via the storage API, bypassing the app UI entirely.
- Role scoping — corrected via planning-chat follow-up after initial migration (marketer/MD-write on LPO were confirmed by MD; two SELECT gaps found and fixed — bdm/accountant couldn't view supplier-documents after uploading, logistics_manager same on vehicle-documents):
  - `receipts` → write+delete md/accountant (ALL), view +ico/board_member
  - `lpo-documents` → write/update md/bdm/marketer, view +ico/accountant/board_member (same as write roles), delete md-only
  - `supplier-documents` → write/update md/bdm/accountant, view same three +ico/board_member, delete md-only
  - `vehicle-documents` → write/update md/logistics_manager, view same two +ico/board_member, delete md-only
  - `attendance-photos` → md/hr_officer (ALL), no other viewer
  - Deletion on lpo/supplier/vehicle is MD-only by design — an MD-confirmation request workflow (non-MD roles request, MD approves) was discussed and explicitly deferred, not built; flag as a future scoped feature if needed, not assumed.
- **Side-effect finding:** dropping the four generic policies also closed two loopholes on buckets outside this scope — `staff-documents`' own folder-ownership INSERT policy and `staff-photos`' own role-scoped policies were both being silently bypassed by the generic `public_insert`/`select`/`update`/`delete` (the former excluded `staff-documents` for 3 of 4 ops but not INSERT; the latter never excluded `staff-photos` at all). Both buckets already had complete, correct dedicated policies — removing the generic override was sufficient, no new policies needed for them.
- **Verification method:** live DB, not a browser session (container has no Supabase credentials to log in as each role). Instead: (1) isolated the exact role-matching boolean logic per bucket and checked it against real `user_profiles` rows for all 8 app roles; (2) after dropping the generic policies, ran real `SELECT`/`INSERT` queries against `storage.objects` inside rolled-back transactions, switching to the `authenticated` Postgres role and setting `request.jwt.claim.sub` per simulated user (the same GUC `auth.uid()` reads) — confirmed the full 8-role × 7-bucket SELECT matrix matches design exactly (e.g. `driver` = 0 rows on every bucket; `bdm` = access to `lpo-documents` only; `hr_officer` = access to `attendance-photos`/`staff-photos`/`staff-documents` only), plus a positive INSERT (accountant → receipts, succeeds) and negative INSERT (driver → receipts, throws `new row violates row-level security policy`).
- Applied as tracked migration `storage_policy_cleanup_role_scoped_buckets` (20260707185124) via `apply_migration`, idempotent (`DROP POLICY IF EXISTS` + `CREATE POLICY` pairs) so the migration history matches the already-verified live state exactly.
- **Stale doc item closed:** the §7 "Receipts storage bucket PUBLIC" row (open since S13) is now fully resolved — bucket flipped private (PR #44), extended to the other 3 doc buckets (PR #45), and the RLS layer tightened this session. See updated §7 row.

### 🔵 SESSION 13 (2026-07-03) — PHASE 5 RE-PLAN (payment-request + ingestion) — DESIGN LOCKED
**No code/schema this session — design only. Full locked design in §8. Schema NOT started (blocked on §8 Pre-schema verification).**
- MD ratified 13 decisions + a 5-sub-phase map (5a–5e) for the EXPENDITURE-side payment-request + statement-ingestion engine. Revenue matching is committed as **5d** (not a deferral). Old §3 "(revenue)" label was stale — Phase 5 is expenditure-first.
- **WR#1 gate satisfied:** the audit Category-4 code PR (#41, role-exemption fixes) is **merged** — Phase 5 is unblocked to begin scheduling.
- **Pre-schema verification (WR#8):** items 1 & 2 discharged by Claude Code this session (live column shapes for `stock_movements`/`staging_transactions`; Phase 0 parser wiring in App.jsx — see §8). Items 3 (accountant posting-behaviour reconfirm) & 4 (real Moniepoint xlsx through SheetJS) remain open — need a human/the file. Schema session stays blocked until all four close.
- Live-DB re-verified this session (matches §8 claims exactly): `bank_accounts`=4 (dedupe pending), `bank_transactions`=1,277, `expenses`=43, `expense_categories`=13, `expenses` guard trigger=**0** (confirms it is a soft-status column, not a state machine).

### ✅ SESSION 12 (2026-07-02) — BACKEND AUDIT (pre-#5) + AUDIT CODE FIXES
**PRs merged: #39 (audit report + anon-view REVOKE), #40 (My HR scoping filters, Cat-3), #41 (role-exemption gaps, Cat-4). Audit stream CLOSED.**
- Executed the five-category backend audit (see §3 scope). Report: private audit report (kept outside the repo).
- **1 confirmed unauthenticated exposure fixed on discovery:** `order_items_delivery` (postgres-owned view, bypassed RLS) was anon-selectable — REVOKEd (also `disciplinary_self`); recorded in migration `audit_s12_revoke_anon_order_items_delivery`.
- **DB fixes applied** (migration `audit_s12_disposition_db_fixes`): `staff_leave_balances` `'hr'`→`'hr_officer'`; `weekly_payroll_audit` read restricted to management; anon EXECUTE revoked across 15 SECURITY DEFINER funcs (now zero). **LPO approval MD-only** now DB-enforced via `trg_guard_lpo_md_decision` (migration `audit_s12_lpo_md_only_decision_guard`).
- **Code fixes:** Cat-3 My HR scoping (PR #40 — `advancesService.listMine`/`leaveService.listMine`/`getMyAttendance(staffId,…)`); Cat-4 role-exemption gaps (PR #41 — shared `ICO_EXEMPT_PAGES`/`BOARD_EXEMPT_PAGES` constants + 8 button/exemption fixes).
- **MD rulings recorded:** marketer dashboard all-orders visibility = INTENDED; LPO approval = MD-only (DB-enforced).

### ✅ SESSION 11 (2026-07-01/02) — LEAVE YEAR-END CONTROLS + ATTENDANCE KIOSK (Phase 4d) + FIXES
**PRs merged: #33 (year-end controls), #34 (docs revert), #35 (attendance kiosk), #37 (leave-balance scoping fix). #36 closed UNMERGED (stale base — see near-miss note below). Frontend only — DB is fully live.**

**Leave year-end controls (PR #33, merged):**
- `src/services/leaveBalance.js`: added `runRollover(fromYear)` → RPC `run_annual_leave_rollover(p_from_year)` and `expireCarryover(year)` → RPC `expire_annual_carryover(p_year)`.
- `src/components/StaffHR.jsx` (`LeaveBalancesTab`): MD-only "Year-end Controls" card — `runRollover` button (confirm-gate) + `expireCarryover` button (confirm-gate), same pattern as existing Activate/Deactivate.

**Attendance kiosk — Phase 4d (merged: PR #34 revert + PR #35 kiosk):**

**Scope:** Permanent/salaried staff only. Daily workers remain fully manual/analog — this system does not touch Labour.jsx or labour payroll in any way.

**DB (already live — no DB changes this session):**
- `attendance_punches` table: staff_id, punch_time, punch_type (IN/OUT), verification_method, photo_storage_path, device_source, recorded_by_user; deduplicated via `punch_minute` column (trigger-populated).
- `staff_pin_cache`: staff_id, pin_hash (SHA-256 hex), is_active. Partial unique index on `pin_hash WHERE is_active = true` prevents duplicate PINs across active staff — both set-PIN RPCs surface this as a clear error.
- `attendance` table: existing table extended with flagged, flag_reason, flag_response, flag_responded_at.
- RPCs:
  - `get_kiosk_pin_sync()` — returns staff_id, employee_number, pin_hash for all active staff (used by kiosk on startup/sync)
  - `reconcile_attendance_punches(date)` — **RESOLVED: pg_cron job `reconcile-attendance-punches-nightly` runs nightly at 20:00 UTC (21:00 WAT)**
  - `submit_attendance_flag_response(p_attendance_id, p_response)` — employee submits explanation
  - `set_staff_pin(p_staff_id, p_pin)` — HR-managed PIN assignment (md/hr_officer); validates 4–6 digits, hashes server-side
  - `set_my_kiosk_pin(p_pin)` — self-service PIN; resolves caller's own staff_id server-side; same validation
- `attendance-photos` storage bucket: live.
- **pgcrypto schema note:** On this project, pgcrypto lives in the `extensions` schema (not `public`). Any future SECURITY DEFINER function using `digest()` or `crypt()` must include `SET search_path = public, extensions` in its definition or it will throw "function digest() does not exist". Both set-PIN RPCs already handle this.

**Identification method:** The existing staff ID card barcode (CODE128, encodes `employee_number`) is the primary punch method — no new badges required. PIN is the fallback when the barcode is unavailable or the BarcodeDetector API is not supported.

**Frontend (this session):**
- `src/services/kioskService.js` (new): 7 methods — `syncPins`, `uploadPunches`, `uploadPhoto`, `getFlagged`, `resolveFlag`, `getMyAttendance`, `submitFlagResponse`.
- `src/components/AttendanceKiosk.jsx` (new): full offline-first kiosk component.
  - IndexedDB (`apc_kiosk_v1`): `staff_cache` (keyPath: staff_id) + `punch_queue` (autoIncrement local_id).
  - SHA-256 offline PIN verification via Web Crypto API (`crypto.subtle.digest`). `pin_hash` is confirmed stored as SHA-256 hex.
  - BarcodeDetector API (CODE128, `{ formats: ['code_128'] }`) in rAF scan loop. Falls back to PIN pad if API unavailable.
  - Front-camera (`facingMode: 'user'`), photo captured via canvas-toBlob (JPEG 75%) on each punch.
  - Photo stored in IDB with punch; uploaded to `attendance-photos/punches/{staff_id}/{punch_time}.jpg` on flush.
  - Sync: `online` event + `visibilitychange` + 5-min `setInterval` poll; IDB queue accumulates offline punches.
  - HR manual override (hr_officer/md): fetches live `staff_public`, submits directly online; `recorded_by_user = userProfile.id`, `verification_method = 'hr_manual_override'`.
  - Toast overlay (2.5s auto-dismiss, green/red).
  - Status bar: online/offline indicator, queue count, last-sync time, manual sync button.
  - Debounce: 3s between barcode detections (same physical scan).
  - PIN pad: 4–6 digit entry; dots display; SHA-256 checked at ≥4 digits; accepts up to 6 before clearing with error.
- `src/components/StaffHR.jsx`: "Set PIN" button added to Staff Directory Actions column (md/hr_officer only). Opens modal calling `set_staff_pin(p_staff_id, p_pin)` — numeric-only, 4–6 digits, Enter-key support, auto-close on success. Recovery path for staff who forget their PIN and cannot self-service a reset.
- `src/App.jsx`:
  - Imports: `kioskService`, `AttendanceKiosk`.
  - ROLE_PAGES: `attendance_kiosk` + `attendance_flags` added to `hr_officer`; `attendance_flags` added to `production_manager` + `assistant_production_manager`; `md` gets both via `'all'`.
  - Nav: two new items under Operations — "Attendance Kiosk" and "Attendance Flags".
  - `AttendanceFlagsPage` (inline): HR management view of flagged attendance (last 60 days); resolve with `hours_worked` + `present` fields; shows employee response if submitted. Flag resolution: staff explanation via self-service is optional — HR/MD can resolve regardless of whether a response was submitted. No new approval state machine.
  - `MyHRPage`: "My Attendance (Last 30 Days)" table (flagged-row response textarea → `submitFlagResponse`); "Kiosk PIN" card — self-service PIN set/reset via `set_my_kiosk_pin(p_pin)`, numeric input, 4–6 digits, hashed server-side. ICO users can fully use this page (leave, advance, Kiosk PIN — see ICO fix below).
  - Page routing: `attendance_kiosk` → `<AttendanceKiosk>`, `attendance_flags` → `<AttendanceFlagsPage>`.
  - **ICO read-only fix (pre-existing gap, surfaced during kiosk testing):** The `data-ico-view` CSS mask and the read-only banner never exempted `my_hr`, locking ICO out of their own leave/advance/self-service page. Fixed by adding `my_hr` to both exemption lists (same pattern already used for `advances` and `leave`). This is a pre-existing bug unrelated to the kiosk feature.

**Constraints honoured:** DO NOT touch Labour.jsx / payrollService labour.js. DO NOT touch disciplinary module. Frontend only — no DB changes applied. MD merges.

**My HR leave-balance scoping fix (PR #37, merged):**
- Bug: `getMyBalance(year)` in `src/services/leaveBalance.js` filtered only by `leave_year` — no `staff_id` filter. RLS correctly grants md/ico/accountant (plus hr) global read on `staff_leave_balances` (needed for the management-side all-staff balance table), so the app-level filter was the only guard — and it wasn't there. Result: My HR "My Leave Balance" showed EVERY staff member's balance rows in a repeated grid for those roles.
- Fix: `getMyBalance(staffId, year)` with `.eq('staff_id', staffId)`; call site in `MyHRPage.loadAll()` guards on `staff?.id` and passes it.
- **Bug class: missing scoping filter — second occurrence.** First: `getMyStaff()` `.limit(1)` bug (S9, PR #30). This class is now audit category (3) in the Full backend audit stream (§3).

**PR #36 — closed UNMERGED (near-miss, process lesson):**
- The same fix was first built on a stale branch base forked from main at `07df8b3` — before PRs #34/#35 merged. Merging it would have deleted the entire kiosk feature (946 deletions).
- Caught by diffing the PR against current main before merge. Rebuilt clean as PR #37 on a fresh branch off current main (2 files, 15 lines).
- **LESSON (now Working Rule #9):** every PR must be diffed against current main before MD review — branch base verified, not assumed.

**Data hygiene (live DB, S11):**
- `date_hired` gaps resolved: EMP-017 (Boniface) corrected to 2026-03-18; the other flagged records confirmed correct by MD.
- "Demo hr" test staff record deleted from live DB with all child rows (onboarding checklist, advance requests, leave requests, leave balances, user profile).

### ✅ SESSION 10 (2026-06-30) — HR 4c DISCIPLINARY / QUERY MODULE
**HR 4c declared COMPLETE. PR #32 merged (with fix-commit).**

**DB (migration `hr4c_disciplinary_module`, applied before PR):**
- Tables: `disciplinary_cases` (management-facing, includes `management_review_notes`) + `disciplinary_audit` (action, actor_role, note, created_at).
- View: `disciplinary_self` (employee-safe; hides `management_review_notes`; orders by `issued_at`).
- RPCs: `issue_disciplinary_case` (p_staff_id, p_type, p_title, p_allegation, p_incident_date, p_response_deadline) + `advance_disciplinary` (p_case_id, p_action, p_text, p_sanction).
- Status-guard trigger blocks invalid state transitions.
- RLS: md + hr_officer read/write `disciplinary_cases`; employee reads own cases via `disciplinary_self` only; no other role sees any row.

**Lifecycle:**
- `formal_query`: `issued → responded → reviewed → closed`. Respond = subject via My HR; Review = md/hr_officer; Close = MD-only with sanction selection.
- `verbal_warning_log` / `written_warning`: logged straight to `closed` (no response phase). Employee acknowledges in My HR.
- Sanctions (5): none / verbal_warning / written_warning / final_warning / termination. **Wall: sanction is RECORDED only — never changes `employment_status`, `is_active`, or payroll.** Proven live (closed case, written_warning sanction, subject remained active).

**Frontend (PR #32 + fix-commit):**
- `src/services/disciplinary.js`: listAll (staff_public join), getMine (disciplinary_self, ordered by issued_at), getAudit, issue, advance.
- `DisciplinaryPage`: issue form (response_deadline conditional on formal_query), case list with status badges, inline Review/Close action panels, expandable audit trail (actor_role · action · note · date).
- "Queries & Warnings" section added to `MyHRPage`: respond textarea for formal_query at `issued`; Acknowledge button for any case without `acknowledged_at`.
- Verified end-to-end in production preview.

**Open items (as of S10):** B-2 carry-over automation + future-hire pro-ration deferred. (`date_hired` gaps RESOLVED in S11 — see Session 11 data-hygiene note and §4.)

### ✅ SESSION 9 (2026-06-28) — HR BUG-FIX PACK + SELF-SERVICE ROLLOUT
**PRs #20–#25 all confirmed merged. HR 4b Phase B declared COMPLETE (B-2 activation live-proven).**

**HR bug-fix pack (PR #30, merged):**
- ICO read-only CSS mask (`[data-ico-view] button:not([data-ico-allow]) { display:none }`) now exempts `advances` and `leave` pages — ICO Approve/Reject buttons are no longer hidden there.
- `advancesService.list()` and `leaveService.list()`: replaced PostgREST `staff:staff_id(full_name)` embed with a separate `staff_public` query joined in JS — ico and accountant now see staff names on request lists.
- `meService.getMyStaff()`: replaced `.limit(1)` with a lookup via `auth.getUser()` → `user_profiles.staff_id` → `staff.id` — MD now sees their own profile in My HR, not a random colleague. Null guard added: accounts with no linked staff record see "No staff profile is linked to this account."

**Self-service rollout (PR #31, merged):**
- `canSee('my_hr')` decoupled from role — now gated on `!!userProfile.staff_id`. Any employee-linked account (any role: store_officer, driver, logistics_manager, production_manager, etc.) sees "My HR" in the sidebar and can file their own leave/advance requests.
- Unlinked accounts (board chairman intentionally unlinked) do not see My HR.
- `staff` role added to `APP_ROLES` dropdown for the add/edit-user modal. `ROLE_PAGES.staff` (`['my_hr','my_profile']`) was already present.
- `user_profiles.staff_id` link status: 10 of 11 accounts linked. MD → APC-EMP-001 and logistics_manager → APC-EMP-015 linked this session. Board chairman intentionally unlinked.

**Pending:**
- `date_hired` missing for APC-EMP-015, 016, 019, 006.
- Deferred B-2 items: carry-over automation (Jan boundary) + future-hire pro-ration.
- HR 4c — disciplinary/query module. Open decision: do employees see their own queries in My HR?

### ✅ SESSION 8 (2026-06-26) — HR 4b PHASE B: PAYROLL DEDUCTIONS + LEAVE-BALANCE UI
**Scope: B-1 (payroll deductions) complete; B-2 (leave-balance tracking) underway this session.**
- **Migration 1 (applied before PR-1):** Added `payroll_lines.advance_deduction numeric not null default 0`; backfilled from `deductions`.
- **Migration 2 (applied before PR-2):** Switched `realize_advance_repayments` to read `advance_deduction` — advance settlement ignores leave withholding.
- **PR-1 (PR #26, merged):** `handleCalculate` sets `advance_deduction = installment`; `handleApprove` persists it.
- **PR-2 (PR #27, merged):** Unpaid-leave deduction on calendar-day basis. `deductions = advance_deduction + leaveDeduction`; breakdown shown in step-2 review and payment table.
- **B-2 Migration (applied before PR-3):** Inert leave-balance ledger — `leave_policy_settings` (active=false), `staff_leave_balances`, RLS, `seed_leave_balances_draft`, `set_leave_entitlement`, `set_leave_policy_active` RPCs, `md_approved` trigger (no-ops while active=false).
- **PR-3 (this PR — `claude/b2-leave-balances`):** `src/services/leaveBalance.js` wraps the six DB objects. `LeaveBalancesTab` added to StaffHR: MD policy panel (status, Seed Draft, editable entitlement table, Activate/Deactivate confirm); manager read-only balance table (entitled/used/balance, overdraw ⚠ flag — visual only, never blocks). `MyHRPage` gains "My Leave Balance" card: annual + sick entitled/used/balance, or "Leave balances not yet activated" if inactive or no row. Payroll handleCalculate/handleApprove untouched.
- **MD activation complete:** `set_leave_policy_active(true)` triggered; 38 rows seeded (19 annual @15 days / 19 sick @12 days). End-to-end proven: an `md_approved` annual leave request decremented the ledger correctly.
- **Deferred — carry-over automation:** Year-boundary carry-over script and future-hire pro-ration not yet built.

### ✅ SESSION 7 (2026-06-26) — PAYROLL STATE MACHINE, ADVANCES, LEAVE, SELF-SERVICE FOUNDATION
- **Staff payroll (`payroll_runs`) state machine (PR #20).** draft → ico_approved → md_approved → paid (+recall) via `advance_staff_payroll` SECURITY DEFINER RPC + `trg_staff_payroll_guard` + `staff_payroll_audit`. UI gates per role: accountant creates (draft), ICO approves, MD approves, accountant/MD records payments. Net-pay default fixed (PR #22): `openRun` now pre-fills `amount_paid` as `max(0, amount_due − deductions)` so advance deductions are not double-counted; payment table shows read-only Deduction column.
- **Salary advances — HR 4b-i (PR #21).** `salary_advances` table: `requested → ico_approved → md_approved → disbursed → settled` + `rejected` / `cancelled`. State machine via `advance_salary_advance` RPC + guard trigger + audit table. Repayment: `payroll_lines.deductions` column + AFTER-paid trigger `realize_advance_repayments` auto-settles on `mark_paid`. One outstanding disbursed advance per staff enforced by guard. Chain: HR officer/accountant/MD records request → ICO approves → MD approves → accountant/MD disburses. `AdvancesPage` in App.jsx; `src/services/advances.js`.
- **Leave requests — HR 4b-ii (PR #23).** `leave_requests` table: `requested → ico_approved → md_approved` + `rejected` / `cancelled`. State machine via `advance_leave_request` RPC + guard + audit. Types: annual/sick/unpaid/compassionate/maternity; `is_paid` per request. Chain: HR/MD records → ICO approves → MD approves. `LeavePage` in App.jsx; `src/services/leave.js`. Attendance/payroll integration (Phase B — auto-deduct from salary on leave days, carry-over balance tracking) deferred.
- **Self-service foundation (PR #24).** `user_profiles.staff_id` is the employee link; `current_staff_id()` resolver. Self-scoped RLS on `salary_advances` / `leave_requests` / `staff` (own-row SELECT + self-INSERT) — verified: own rows visible, others blocked. `on_auth_user_created` defaults new logins to role `staff`. `MyHRPage` (self-service, no staff picker, no approve buttons): profile header with name/title/employee number, ID Card + Business Card download, Request Advance form, Request Leave form, own advances and leave lists (all RLS-scoped). `src/services/me.js` (`getMyStaff()` via RLS). Role `staff` now routes to `my_hr` as landing page. Scope: permanent/salaried staff; daily workers remain HR-mediated.
- **Also completed this session:** receipts UNIQUE + retry (PR #16), number-generator sweep (PR #15), `supabase.js` fail-loud on missing env vars (PR #18), LPO partial-state hardening (PR #17), invoices/payments amount leak (PR #14).
- **Decisions recorded:** self-service for permanent staff only; logins tied to employee via `user_profiles.staff_id`; FUTURE: replace the 7 working role logins with official `@abujaprecast.com` manager emails (MD/ICO/BDM/logistics/production/store).

### ✅ SESSION 6 (2026-06-25) — SECURITY LEAK CLOSURES + LATENT-BUG GENERATOR SWEEP
A focused hardening session executing the §4 latent-bug sweep and closing two RLS leaks the plan had not known about. All items per-role verified; DB changes applied via `apply_migration`.

**A. Staff-PII leak closed (PR #12 + earlier-session migrations).** A permissive `staff_select` exposed salary/bank/NIN/addresses to all 12 authenticated roles. Created definer views `staff_public` (safe columns, all authenticated) and `staff_payroll` (finance-only); repointed every non-HR staff read to `staff_public`; tightened `staff_select` to `md`/`hr_officer`. Verified per-role (hr_officer reads 19; accountant/logistics base 0, safe views full).

**B. LPO invoice number + ICO empty staff page (PR #13).** LPO auto-invoice used an in-memory `count+1` for a separate `APC-LPO-` series with no retry. Repointed to `invoicesService.getNextNumber()` + 23505 retry, unified to the `APC-INV-` series. Removed `'staff'` from `ico`/`operations` `ROLE_PAGES` (would render an empty Staff page after the staff RLS tighten).

**C. Invoices/payments amount leak closed (PR #14 + migrations).** `invoices_select`/`payments_select` were `USING(true)` — every role (incl. driver/marketer) saw revenue and payment amounts. Created money-free definer views `invoices_safe`/`payments_safe` (exclude `total_amount`/`amount_paid` AND `pdf_url`/`proof_url` — the documents carry the amount). UI-gated the Customers-screen money figures behind `canSeeAmounts` (md/accountant/ico/board_member/bdm/marketer), then tightened both policies to that set. Verified per-role: amount roles read 28/20; logistics/hr_officer read 0 but safe views still serve (Customers screen keeps working money-free).

**D. Number-generator collision sweep (PR #15).** waybill/batch/supplier/employee inserts used last-row-max on UNIQUE columns with no retry. Added regenerate-and-retry to all four (employee via the `get_next_employee_number` RPC at save).

**E. Receipts integrity (PR #16 + migration).** Added a 23505 retry to `receiptsService.upload()` FIRST, then added `receipts_receipt_number_key UNIQUE` (0 duplicates confirmed before applying).

**F. LPO partial-state hardening (PR #17).** `handleDecide` now creates the invoice BEFORE advancing the order to `in_progress`; a non-23505 invoice failure stops with an actionable message instead of leaving an approved-but-uninvoiced order.

**Sweep result — generator audit COMPLETE.** The only number generators in the app are invoice, waybill, receipt, supplier, batch, employee. No quote/proforma/PO generator exists. All now have collision handling.

**Process notes.** (i) The repo default branch was wrongly set to a stale `claude/*` branch, mis-basing PRs and producing phantom merge conflicts — switched default to `main`. (ii) Vercel occasionally does not auto-deploy a merge whose tree matches an already-built preview; a manual "Promote to Production" fixes it.

### ✅ SESSION 5 (2026-06-18) — PHASE 4D CARDS, INVOICE FIX, LOGISTICS ACCESS
A long, multi-workstream session. All items below tested and merged unless noted.

**A. Phase 4D — Staff ID cards, business cards, photo upload (PR #7, merged).**
- Photo upload to private `staff-photos` bucket; `staff.photo_path`; uploading marks the 'photo' checklist item complete.
- ID card (front+back) and business card (front+back) generated as PDFs from live staff data.
- Incomplete-profile flag (DERIVED, not stored): warns when job_title, photo_path, or phone is missing; self-clears.
- Bugs fixed during 4d: (i) staff INSERT was sending `is_active: true` to the GENERATED column — removed; (ii) `job_title` not saving — fixed + trimmed; (iii) ID card sidebar job_title not rendering — fixed with role fallback.

**B. Card visual polish (PR #10 / branch claude/card-design-polish).**
- Root-caused a BLANK-CARD regression: an async logo-crop helper (`fetchLogoIconAsDataUrl`) rejected on load failure and threw through the await, drawing only the card background. Fix: helper never rejects (returns null on error/timeout), logo placement guarded, content renders regardless.
- Replaced fragile runtime logo-cropping with a pre-made ICON-ONLY logo file (`public/logo-icon.png`, no text/RC number) — permanently ends the RC-text-bleed on cards.
- Iterated layout toward the reference samples (name colour dark-navy for readability, name larger than role on business card, grey→blue divider, header sizing). Cards are functional/professional; final pixel polish accepted as "close enough."

**C. Invoice numbering duplicate-key bug (PR #8, merged).**
- `invoice_number` is UNIQUE; the generator derived the next number from a row count, colliding with existing numbers (two inconsistent series existed: APC-INV-2026-0xx and -23xx).
- Fix: `invoicesService.getNextNumber()` queries the live DB, parses the NUMERIC max suffix across all APC-INV numbers, increments (4-digit suffix going forward), with a 23505 unique-violation retry. Verified live: generates APC-INV-2026-2362+ cleanly. Existing 22 numbers left untouched. (Session 6 added the same retry to the LPO path, which had been bypassing this service.)

**D. Logistics-manager delivery access + waybill loophole (PR #9, merged).**
- Bug: logistics_manager couldn't create waybills ("No customers with active invoices") because `ordersService.getAll()` joined raw `order_items(*)` and the role lacked SELECT on `orders`/`order_items`; the failing query was silently swallowed.
- Requirement: logistics sees DELIVERY details only (NO money), sees new orders/approved LPOs, customer records & statements; CANNOT write invoices or receipts; CANNOT approve LPOs (only views approved ones); generates waybills/statements.
- Fix (DB): created money-free view `order_items_delivery` (id, order_id, block_type, quantity, created_at — NO unit_price/subtotal); added logistics_manager + store_officer to `orders_select` (orders has no money columns); logistics NOT added to raw order_items (money stays hidden). Frontend routes logistics to the view.
- Waybill loophole closed: removed the broad `waybills_write` FOR ALL policy that OR'd ico/production_manager/bdm into write access. Waybill write is now md/logistics_manager/store_officer only (insert/update), md-only delete.
- Verified: truck/loading-labour functions (truck_loading_log, truck_loading_loaders, truck_loader_assignments, delivery_schedules, delivery_schedule_items) all confirmed INTACT for logistics_manager.

**E. Housekeeping.** Test staff repeatedly created during preview testing were cleaned (rows + cascaded checklist; photo files in storage must be cleared via Supabase dashboard — SQL delete is blocked). Staff settled at 19 (18 active + RANSOM ABANG OSANG APC-EMP-018 correctly in 'onboarding' pending activation).

**LESSONS (carried forward):**
- Multiple LATENT bugs surfaced this session (invoice numbering, orders_select auth.users from Session 4, logistics RLS gaps). The app has a backlog of these from earlier dev; expect more to surface. (Session 6 executed the recommended sweep — see §4.)
- When an error names a specific Postgres table, trust that over env/build theories.
- Claude Code's in-chat "test render" is NOT the real app — only the Vercel preview in a browser is proof.
- Several confident fix proposals this session rested on unverified DB assumptions that were FALSE; DB verification from the planning chat caught each. Keep verifying before applying.
- Per-role testing (Working Rule #7) is the cheapest catch for RLS bugs.

### ✅ SESSION 4 (2026-06-16) — PHASE 4A FRONTEND + PRODUCTION OUTAGE FIX
- Phase 4a frontend merged (onboarding defaults, OnboardingTab, status badges, eligibility-error handling).
- Production outage fixed: `orders_select` RLS referenced `auth.users` (unreadable by `authenticated`), throwing "permission denied for table users" across many screens. Rewrote to resolve staff id via `user_profiles`. Migration `fix_orders_select_auth_users_perm`. (Note: Session 5's logistics work later replaced orders_select again — current version includes logistics_manager + store_officer.)

### ✅ SESSION 3 (2026-06-15) — PHASE 4A DB LAYER
- `staff.employment_status` NOT NULL + CHECK (onboarding|active|suspended|terminated); `is_active` now GENERATED.
- `onboarding_checklist_templates` (now 7 items incl. 'photo') + `staff_onboarding_checklist`.
- Eligibility triggers on attendance + payroll_lines; onboarding gate trigger on staff.

### ✅ SESSION 2 (2026-06-15) — PAYROLL
- `advance_weekly_payroll` RPC cutover, live-proven (first ICO approval by Kayode Ojo). Dedupe + UNIQUE(week_ending,payroll_type). RLS sweep: dropped 26 `allow all` overrides.

### ✅ SESSION 1 (2026-06-11/12) — SECURITY BASELINE
- RLS to authenticated; storage locked; role write policies; staff-documents bucket private.

---

## 2. VERIFIED LIVE STATE

### Snapshot 2026-07-27 (latest — planning-chat live query)
- **Schema scale:** 99 tables. **325 RLS policies, of which 234 are multi-role-aware** (post PR #110 effective-roles rollout — a policy is "multi-role-aware" when it admits a set of roles rather than a single hard-coded role).
- **Expenses:** 456 expense records totalling **₦15,811,143**.
- **⚠️ TOTALS ARE IN FLUX — HISTORICAL BACKFILL TO JANUARY IN PROGRESS.** Inventory and financial totals (expenses, P&L, balance sheet, cash flow, stock levels) are being back-populated with real Jan–2026-onward data and are **not yet a settled opening position**. Do NOT treat any inventory or financial aggregate as final, and do NOT "reconcile to zero" or raise discrepancy alarms off these figures until the backfill is declared complete and a physical count has been taken (see §3 queue item 1 and §5). Reports built this session (P&L/balance-sheet/cash-flow/supplier/expense — PRs #104/#106/#107) are structurally correct but read from data that is still moving.
- All financial reports now surface PostgREST errors instead of swallowing them (PR #104) — an empty report now reliably means "no data," not "the query silently failed."

### Snapshot 2026-06-25 (baseline)
- Staff: 19 (18 active, 1 onboarding — Ransom APC-EMP-018). Invoices: 28. Payments: 20. Receipts: 8.
- **0 policies reference auth.users. 0 allow-all overrides.**
- **Staff PII:** `staff_select` = md/hr_officer only. Definer views `staff_public` (all authenticated), `staff_payroll` (finance-only) live.
- **Invoice/payment money:** `invoices_select` / `payments_select` restricted to `md,accountant,ico,board_member,bdm,marketer`. Definer views `invoices_safe` / `payments_safe` (no amounts, no document URLs) serve all authenticated.
- **Number integrity:** UNIQUE on invoice_number, waybill_number, supplier_number, batch_number, employee_number, and NEW `receipts_receipt_number_key`. All generators have 23505 regenerate-and-retry.
- Money-free `order_items_delivery` view: live. Waybills: insert/update md+logistics+store, delete md. No `waybills_write` loophole.
- Payroll engine intact (trg_weekly_payroll_guard enabled, advance_weekly_payroll RPC, weekly_payroll_audit RPC-write-only).
- Card support: `staff.job_title`, `staff.photo_path`, private `staff-photos` bucket, `public/logo-icon.png` (icon-only logo).

### ⚠️ ARCHITECTURE NOTE
`weekly_labour_payroll` is a status header only (one row per week_ending+payroll_type). Worker lists/amounts come from daily tables joined by week+type: production `daily_roster_entries`; loading `truck_loading_log`/`truck_loading_loaders`. The `attendance` table is for STAFF attendance; daily-labour attendance lives in roster/loading tables.

### Migrations (tracked)
- **Session 6:** staff-PII views/policy (`staff_public`, `staff_payroll`, `staff_select` tighten); `add_money_free_invoice_payment_views` (`invoices_safe`, `payments_safe`); `restrict_invoices_payments_select_to_amount_roles`; `add_receipts_receipt_number_unique`.
- **Session 5:** `logistics_delivery_view_and_orders_read`, `waybills_remove_broad_write_loophole`.
- Plus Session 3 staff/onboarding migrations, Session 4 `fix_orders_select_auth_users_perm`, Session 2 dedupe/sweep, Session 1 baseline.

---

## 3. UNIFIED PRIORITY ORDER
| # | Work | State |
|---|---|---|
| 0 | Payroll RPC + state machine | ✅ COMPLETE & live-proven |
| 1 | G.1 quick-fixes | ✅ COMPLETE |
| 2 | Payroll client cutover | ✅ COMPLETE |
| 3 | RLS for remaining tables | ✅ baseline complete; **2 deeper leaks (staff-PII, invoices/payments) found & CLOSED in Session 6** |
| 4 | HR modules | ✅ **CLOSED** — 4a ✅ (S3/S4), 4b ✅ incl. B-1/B-2 (S7/S8), 4c ✅ (S10, PR #32), 4d ✅ cards (S5) + attendance kiosk (S11, PRs #34/#35). Remaining HR-adjacent deferrals are standalone line items in §4, not under this stream |
| 4.5 | **Full backend audit (pre-#5)** | ✅ **CLOSED (S12)** — executed, report private audit report (kept outside the repo); all fixes applied (PRs #39/#40/#41 merged + DB migrations). See audit scope below. |
| 5 | **Payment-request (EXPENDITURE) + ingestion engine** | **5a/5b/5c ✅ live (S17).** 5d (revenue matching) + 5e (treasury funding) queued per §8. **5c ingestion engine is deliberately LAST in the current queue (below) — parked behind the backfill/costing work.** |
| 6 | **Phase 6 — Operational Excellence (6A–6E)** | **DESIGN LOCKED (S22, §9). BUILD STARTED (S23):** 6A maintenance/downtime ✅ (PR #92/#93), 6B curing sign-off ✅ advisory (PR #94/#95/#96). 6C spares, 6D fleet, 6E role-KPI dashboard/reminders NOT started. |

### Current work queue (as of 2026-08-07 — supersedes the abstract table above for day-to-day priority)
Closed/settled and NOT in the active queue: payroll RPC cutover (#0/#2), RLS baseline rollout (#3), the whole HR module stream (#4). The active queue, in order:
0. **Phase 7 (mobile plant line) — MD priority override 2026-10-21, see §11.** The items below continue for Dutse/Conmach after 7A ships.
1. **Physical count reconciliation (post-backfill)** — once the historical backfill to January (see §2 warning) is declared complete, take a real physical inventory count and reconcile it against the system's computed stock. Nothing downstream that depends on true stock levels is trustworthy until this is done. **Blocks item 2.**
2. **WAC (weighted-average-cost) costing → cost per 1,000 blocks** — implement weighted-average unit costing on inventory consumption to produce a real cost-per-1,000-blocks figure. **Blocked on (1)** — WAC is meaningless on stock quantities/values that are still being backfilled and not yet physically verified.
3. **Waybill → order linkage** — close the remaining gap tying a waybill (delivery) back to its originating order, so delivery/fulfilment can be reconciled against what was sold.
4. **Bank statement parser** — the Taj-PDF / Moniepoint-Excel parser hardening (the single-point-of-failure Taj parser flagged in §8) as the practical next step toward real statement ingestion.
5. **Opening-balance reconciliation with DOXIX** — reconcile the opening balances against the external DOXIX figures; specifically explain the ~₦147.8m opening-balance gap (₦233m fixed assets recorded vs. zero recorded debt) — see §5.
6. **Ingestion engine (Phase 5c continuation) — LAST / parked** — the full statement-ingestion + match-state-machine build stays at the back of the queue behind the backfill, costing, and reconciliation work above.

### Phase 4 sub-roadmap — ✅ STREAM CLOSED (S11)
All four sub-phases shipped. HR-adjacent deferrals moved to standalone line items in §4 (carry-over automation, future-hire pro-ration, EMP-018 activation, orphaned photo cleanup, card header polish).
- 4a lifecycle/onboarding — ✅ DONE.
- 4d ID + business cards + photo — ✅ DONE (merged, S5). Attendance kiosk (barcode + PIN) — ✅ DONE (merged, S11, PRs #34/#35).
- 4b leave & salary-advance requests — ✅ **COMPLETE** (Session 7–8). B-1 unpaid-leave payroll deduction live. B-2 leave-balance ledger live (38 rows, activation proven end-to-end).
- 4c disciplinary/queries + staff self-service portal — ✅ **COMPLETE (Session 10, PR #32).** Self-service rollout (S9, PR #31) + disciplinary/query module (S10): issue_disciplinary_case RPC, advance_disciplinary RPC, guard trigger, disciplinary_self view, DisciplinaryPage (md/hr_officer), "Queries & Warnings" in My HR (employee responds/acknowledges). Decision resolved: employees see own cases via disciplinary_self (safe view, no management_review_notes).

### Full backend audit (pre-#5) — scope (S11)
Bounded audit, five categories:
1. **All RLS policies vs the role matrix** — every table's policies checked against who should read/write.
2. **All SECURITY DEFINER function grants** — check for anon/PUBLIC EXECUTE grants.
3. **Frontend queries for missing scoping filters** — the PR #37 bug class (query relies on RLS that is intentionally permissive for some roles; app-level filter absent).
4. **Role-exemption lists for missing pages** — the ICO `my_hr` bug class (page added but never added to a role's mask/banner exemption list).
5. **State-machine guard coverage on money/HR tables** — every table holding money or HR state has a guard trigger or RPC-only write path.

**Out of scope:** runtime/UI behavior — covered separately by the MD role-based smoke test.
**Method:** findings are collected into a single report for MD decision — EXCEPT confirmed security exposures (data leak / unauthenticated access), which are fixed on discovery **by the planning chat** (the discovering window reports the exposure; the planning chat executes the DB fix via `apply_migration`) and reported after. _Clarified after S12: the S12 `order_items_delivery` anon REVOKE was applied directly via the Supabase connector from the discovering window — this stays consistent with Working Rules #2/#4, which reserve DB changes for the planning chat. Discover-and-report in the window; planning chat applies._
**Position:** runs BEFORE #5 scoping. #5 and all downstream roadmap items get re-planned after audit close. **✅ Done — audit closed S12; #5 re-planned S13 (see §8).**

---

## 4. KNOWN GAPS / FORWARD ITEMS

**— Session 23 additions —**
- **⚠️ Interlock/kerb curing standard NOT set (Phase 6B open).** The curing sign-off (PR #94) is advisory only and has no configured minimum curing age for interlock and kerb products — the NIS 87-derived default the §9 6B design calls for has not been entered/ratified. Until the MD confirms the interlock/kerb curing days, the sign-off cannot become a real system check (it stays a judgment prompt). See §5.
- **truck_loading_log auto-expense trigger fires on the WRONG fields.** The trigger that projects a truck-loading row into an expense fires on changes to `total_amount` / `blocks_loaded`, NOT on `date`. Consequence: back-dating or correcting a loading row's `date` does not refresh the linked expense's effective period, so a corrected date can leave the expense sitting in the wrong reporting period. Flagged, not yet fixed — needs a planning-chat trigger change; do not "fix" in app code.
- **Multi-role button-level conversions deferred in 4 files (PR #110).** The button/action gates in **Labour.jsx, Reports.jsx, Maintenance, and FinancialStatements** were deliberately left as PRIMARY-role checks rather than converted to `hasRole()` — so a *granted* (non-primary) role does not silently inherit those actions. Converting them (where safe and delegatable) is a future scoped task; MD-only authority and approval-chain actor gates should stay primary-role forever.
- **36 unvalued deliveries.** 36 delivery/waybill rows carry no value (no price/cost attached), so any margin or fulfilment-value report understates by those rows. Part of the same data-completeness stream as the January backfill (§2) — likely closes as the backfill and waybill→order linkage (§3 queue item 3) proceed. Do not treat delivery-value totals as complete until these are valued.
- ✅ **Phase 6A maintenance/downtime — DONE (S23, PR #92/#93).** Maintenance page (PM checklists + downtime log) live; staff-picker filtered to the asset's team via `reports_to_staff_id`. First real OEE data source now exists. Real-world usage check worth doing once crews start logging.
- ✅ **Phase 6B curing sign-off — PARTIAL (S23, PR #94/#95/#96).** Product dropdown + `product_id`, Batch Date, and advisory Store-Officer curing sign-off live; Edit/Delete role-gated to match RLS. **Remaining:** wire the sign-off to a configured minimum curing age once the interlock/kerb standard is set (item above) to make it an enforceable check rather than advisory.
- **Phase 6C spare-parts register — NOT started (§9).** Critical-spares register with criticality tier, on-hand qty, reorder threshold, Turkish-parts lead time, reorder alerts.
- **Phase 6D fleet status tracking — NOT started (§9).** Active/down per truck (extends `vehicles`), repair log + expected-return date; closes the "2 of 4 trucks down with no system-visible capacity impact" blind spot.
- **Phase 6E role-KPI dashboard + reminders — NOT started (§9).** Depends on 6A–6D data; this is where the parked Session-21 "phase 1" role-responsibility reminders become concretely buildable.

**— Standing items —**
- ✅ **Latent-bug sweep — DONE (Session 6).** All six number generators (invoice/waybill/receipt/supplier/batch/employee) audited and given collision handling; no quote/proforma/PO generator exists. Two RLS leaks (staff-PII, invoices/payments) found and closed. Per-role RLS verified for each.
- ✅ **Silent Supabase client fallback — DONE (PR #18, Session 6/7).** `src/lib/supabase.js` now throws immediately on missing `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY` instead of falling back to placeholder.
- ✅ **Staff payroll state machine — DONE (PR #20, Session 7).** `advance_staff_payroll` RPC + `trg_staff_payroll_guard` + `staff_payroll_audit`. Approval chain: accountant creates (draft) → ICO → MD → accountant/MD marks paid. Advance deductions integrated into `payroll_lines.deductions`; net-pay fix in `openRun`.
- **HR 4b Phase B — COMPLETE.** B-1 (unpaid-leave deduction, `advance_deduction` column) and B-2 (leave-balance ledger, 38 rows, activation trigger proven) both live.
- **Carry-over automation (Jan year-boundary roll)** — deferred; standalone item (HR stream #4 is closed; formerly under 4b).
- **Future-hire leave pro-ration** — deferred; standalone item (formerly under 4b).
- **Card header polish** — optional visual nit; standalone item (formerly under 4d cards).
  - Deleted branch `claude/card-design-polish-hgb4r1` held commits debef70/7063d56; if revived, rebuild on fresh branch, cherry-pick cardGenerator.js visuals only, redo StaffHR.jsx by hand against current main.
- ✅ **`date_hired` gaps — RESOLVED (S11).** EMP-017 (Boniface) corrected to 2026-03-18; the other flagged records confirmed correct by MD. "Demo hr" test staff record and all child rows (onboarding checklist, advance/leave requests, balances, user profile) deleted from live DB.
- ✅ **Disciplinary/query module (HR 4c) — COMPLETE (S10, PR #32).** Full lifecycle live. Sanction wall enforced by convention (DB trigger does not auto-update employment_status; that step remains manual/HR-mediated).
- ✅ **Leave year-end controls — COMPLETE (S11, PR #33).** `run_annual_leave_rollover` and `expire_annual_carryover` RPCs wired to MD-only buttons in StaffHR LeaveBalancesTab.
- ✅ **Attendance kiosk — Phase 4d (S11, merged: PR #34 revert + PR #35 kiosk).** `src/services/kioskService.js` + `src/components/AttendanceKiosk.jsx` + App.jsx plumbing (flags page, My HR attendance+PIN sections, ICO exemption fix). DB fully live. pg_cron resolved: `reconcile-attendance-punches-nightly` runs at 20:00 UTC. `pin_hash` confirmed SHA-256 hex. No outstanding items.
- **Manager email migration (future).** Current manager logins use personal emails. Planned: replace 7 role accounts with official `@abujaprecast.com` addresses (MD/ICO/BDM/logistics/production/store/HR).
- ✅ **Products naming collision — RESOLVED (S17, item E).** "9 Inch" ambiguous product renamed "9 Inch (Nigeria Standard)" and repurposed as the real local-block catalog entry. The live mis-tagged order (APC-INV-2026-2381) corrected.
- ✅ **Full landed-cost margin on resale trades — RESOLVED (S17, item F).** `order_trading_margin` view + `get_order_trading_margin()` RPC live. TradingMarginReport UI in App.jsx shows gross and true (landed-cost) margins side by side. See item F above.
- ✅ **Stock movement linkage — RESOLVED (S18, item A).** Investigation confirmed Waybills already correctly decrements stock via `quantity_loaded`. The actual gap was Truck Loading non-adoption (broken ₦8 flat rate, fixed S17). The S18 waybill→truck_loading sync trigger closes the loop: every waybill save auto-generates the corresponding loading log entry. No manual double-entry required; no stock event missing.
- ✅ **Duplicate active loader assignment — BWR-100XB (RESOLVED — S19).** Verified this session: zero duplicate active rows exist in `truck_loader_assignments`. The S19 audit also added a `UNIQUE INDEX` on `truck_loading_log(waybill_id)` to prevent the related double-log issue. No action required before next payroll.
- ✅ **`damage_log.delivery_id` / `deliveries` table dead (S18 open item, RESOLVED — S21, PR #84 + DB).** `damage_log.delivery_id`, `waybills.delivery_id`, and the `deliveries` table itself all dropped via planning-chat migration after PR #84 merged. `Reports.jsx` damage query fixed to use `damage_log.waybill_id` (the real S18 relationship) instead — 5 rows now show actual waybill numbers.
- **Dashboard widget for labour/loading activity (NEW — S17).** No existing connection to preserve; would be a new addition to the KPI/dashboard aggregations pulling from `daily_roster_entries` and `truck_loading_log`.
- ✅ **Invoice deletion — RESOLVED (S19, PR #71).** Single-invoice delete added (MD-only, confirm-gated, payment-guarded). Order deletion added with the same guard (client + DB-side). `deletion_log` audit trail captures all deleted invoice/order/payment rows.
- **Payroll week navigation UX (NEW — S17).** `WeeklyPayrollTab` has only a raw date picker — no prev/next buttons, no status badge on the selector showing whether the week has a payroll and what state it is in. Flagged as the concrete answer to a real "labour tabs are hard to use" complaint. Not yet built.
- **Payment request list filtering (NEW — S17).** Status grouping (pending vs actioned vs disbursed) and an outstanding-disbursement summary are not yet built in the PaymentRequestsPage list view.
- ✅ **Trading Margin Report access for ICO (NEW — S17, CLOSED — S20).** ICO stays excluded from `get_order_trading_margin()`. MD confirmed: current gating (`bdm`, `md`, `accountant`, `board_member` only) is correct. Existing RLS/RPC already reflects this; no migration or code change was needed. Decision item closed.
- **HANDOFF.md accuracy (NEW — S17).** During S17, at least two items claimed outstanding in `HANDOFF.md` were already live in the DB — the SQL blocks listed as pending had already been applied. `HANDOFF.md` needs a pass to re-sync with actual current DB state rather than just the plan document's outstanding list. (Note: `APP_FULL_DOC.md` was updated in the S17 docs round-up session — the accuracy gap is specifically in `HANDOFF.md`.)
- **Orphaned staff photo files** in `staff-photos` bucket from deleted test staff — harmless; clear via Supabase dashboard (SQL delete blocked).
- **Ransom (APC-EMP-018)** in onboarding — HR to complete checklist + activate when ready.
- Original payroll trigger/RPC/audit objects not in tracked migration history (pre-discipline). Live & verified. Optional: capture as no-op migration.
- ✅ **KPI tracking — stacking-stage split (S19 goal, RESOLVED — S20 DB + PR #82).** The `damage_log.stage = 'stacking'` conflation (pre-handover PM/APM vs. post-handover Store Officer in one label) has been resolved by adding a `'curing'` stage value and retargeting 7 existing rows. `damage_log.batch_id` added for curing entries. KPIDashboard.jsx now tracks `dmgCuring` as its own KPI metric with a dedicated card and PDF export row. The broader goal — attributing damage to specific custody holders via dashboards, scorecards, or HR/disciplinary flows — is not yet scoped; the schema split is the foundation.
  - **⚠️ New entry point worth real-world validation (S20):** The "Log Damage" button in Batches is the first time a store_officer has an interface for this. It has not been used in production yet — worth a check next session that (a) the role gate works as tested, (b) `qty_remaining` deduction is visible and correct, and (c) the KPI card reflects new curing-stage entries promptly. Flag this rather than assuming it's fully bedded in until a real entry has been made and verified end-to-end.
- **Waybill schema additions (S19, DB — planning-chat migration, no PR).** `waybills.signed_by_name` (on-site signer at delivery, distinct from `receiver_name` which is the customer's registered name) and `waybills.store_officer_id` (FK → `staff.id`, replacing free-text `store_officer`) — both live.
- **Notification Phase 1 — role-responsibility reminders (NEW — S21, explicitly parked).** Goal: proactively nudge each role when items are overdue for their action (e.g. ICO has a payment request awaiting approval for 48h). Parked because this requires a real, agreed definition of expected response times and duty scope per role and notification type before building — guessing wrong risks notification fatigue and the feature being disabled. Pre-requisite: MD defines and ratifies per-role SLAs before implementation begins.
- **Notification Phase 3 — performance tracking (NEW — S21, explicitly parked).** Goal: dashboards and reporting derived from notification/response-time data (e.g. median approval lag per role, overdue-action rates). Explicitly deferred until Phase 2 (event-driven notifications from approval chains, now live via PR #87) has produced enough real usage data to build meaningful metrics from. Not a near-term item.

---

## 5. DECISIONS / MILESTONES PENDING (MD)

**— Open, needs an MD decision (Session 23) —**
- ⬜ **Deactivate Peter Gomina's staff record.** Confirmed as a record to be deactivated (no longer active); awaiting MD go-ahead to flip `employment_status`/`is_active`. Deactivation only — not a delete (preserve history/child rows).
- ⬜ **Confirm interlock & kerb curing days.** Phase 6B's curing sign-off (PR #94) cannot become an enforceable check until the MD confirms the minimum curing age for interlock and kerb products (NIS 87 gives a default, but the MD-configurable value must be ratified). Blocks the §4 Phase-6B remaining item.
- ⬜ **DOXIX opening-balance reconciliation — explain the ~₦147.8m gap.** The opening position carries **₦233m in fixed assets recorded against zero recorded debt**, an implausible combination that needs explaining before opening balances can be trusted. MD/DOXIX to reconcile: either the debt side is un-recorded (liabilities missing) or the asset valuation needs revisiting. This is §3 queue item 5 and gates any final financial-statement sign-off.

**— Settled / historical —**
- ✅ **Staff-payroll approval chain — DECIDED & BUILT (Session 7).** accountant creates (draft) → ICO approves → MD approves → accountant/MD marks paid + records per-line amounts.
- Go-live data re-entry milestone (parked) — clean opening balances; resolves dust kg→tons (~16.3t) gap & beta errors.
- Correction-as-adjustment-movement rule (LOCKED) — corrections are new logged offsetting entries, never silent edits.
- ✅ **Attendance kiosk — merged (PR #34 revert + PR #35 kiosk, S11).** Offline-first barcode + PIN kiosk with IDB queue, front-camera photo, sync triggers. pg_cron decision RESOLVED: `reconcile-attendance-punches-nightly` runs nightly at 20:00 UTC (21:00 WAT). Note: face-as-token (enrolled photo match) was descoped; ID-card barcode + PIN covers the MVP.
- ✅ **Leave year-end controls — BUILT (S11, PR #33).**

---

## 6. WORKING RULES (binding)
1. One session = one scope = one branch off `main`. Keep unrelated fixes on separate branches/PRs.
2. Claude Code writes code + SQL files; does NOT apply migrations.
3. Migrations applied from the planning chat via `apply_migration` (tracked), before/after verified.
4. No window changes bucket visibility / RLS / DB config except via the planning chat.
5. Test on preview before merge. **MD merges — no self-merge to main by Claude Code.** MD's live test counts as review.
6. End every session by updating THIS document.
7. After any RLS/policy change, smoke-test the app AS EACH affected role before promoting.
8. Verify fix proposals against the live DB before applying — several "confident" diagnoses have been wrong on the facts.
9. Every PR must be diffed against current main before MD review — branch base verified, not assumed. (Added after the PR #36 near-miss: a fix built on a stale pre-#34/#35 base would have deleted the entire kiosk feature — 946 deletions — if merged.)
10. **Never trust a "done" claim — verify by inspection, both sides.** A feature described as working may be silently broken. Before treating anything as done: (a) diff the actual PR/code against current main, and (b) verify behaviour against the live DB by querying — do not rely on the plan doc, a commit message, or a prior "✅". Session 23 alone found dust deduction that never fired (PR #98), roster deletes that silently no-op'd (PR #99), expense reports filtering a non-existent column (PR #104), and 13 report fetchers swallowing every error (PR #104) — all previously "done." See §10 for the recurring patterns.
11. **Verify every column against `information_schema.columns` before writing a query.** Do not assume a column name from convention or another table. Confirm the exact name/type in the target table first. This rule exists because assumed column names caused real production bugs (`expenses.date` did not exist; the real column is `expense_date`). Corollary: some tables genuinely DO have a `date` column (`production_log`, `damage_log`, `attendance`, `stock_movements`, `vehicle_fuel_log`) — verifying protects against "fixing" those by mistake too. Full trap catalogue in §10.

**Method note — verification access from the coding window (Session 23):** This window can verify DB-level facts (schema, RLS logic, row round-trips) via the Supabase connector, **but that connector runs as the service role — it bypasses RLS and PostgREST parsing**, so it cannot prove how a query behaves *as a specific role through the app*. There is also **no credentialed Vercel-preview login** available here and the agent proxy blocks direct REST/curl to the Supabase host. Net effect: role-scoped, end-to-end "as the affected role in the browser" testing (Working Rule #7) cannot be fully executed from this window. Where a claim could only be proven that way, it was verified as far as possible via service-role round-trips and **the residual gap was disclosed in the PR body** rather than overstated (e.g. the removed-worker row-count re-check in PR #99). MD's live per-role test remains the authoritative check.

---

## 7. STATUS BOARD
| Stream | State | Next |
|---|---|---|
| Payroll RPC (#0/#2) | ✅ live-proven | — |
| RLS sweep (#3) | ✅ complete + 2 leaks closed | — |
| Staff-PII leak | ✅ closed & verified (S6) | — |
| Invoices/payments money leak | ✅ closed & verified (S6) | — |
| Number-generator sweep | ✅ complete (S6) | — |
| Receipts integrity | ✅ retry + UNIQUE (S6) | — |
| LPO partial-state | ✅ hardened (S6) | — |
| HR 4a lifecycle | ✅ live | — |
| HR 4d cards/photo | ✅ merged | optional header-size polish |
| HR 4b advances | ✅ DB+UI (S7, PR #21/#22) | — |
| HR 4b leave | ✅ DB+UI (S7, PR #23) | — |
| HR 4b Phase B-1 (unpaid deduction) | ✅ live (S8, PR #26/#27) | — |
| HR 4b Phase B-2 (leave-balance ledger) | ✅ live + activated (S8, PR #29; 38 rows proven) | carry-over automation + future-hire pro-ration deferred |
| HR bug-fix pack | ✅ merged (S9, PR #30) | — |
| HR 4c self-service rollout | ✅ merged (S9, PR #31) — any linked employee gets My HR | — |
| HR 4c disciplinary/query module | ✅ COMPLETE (S10, PR #32) — full lifecycle, sanction wall proven | — |
| Leave year-end controls | ✅ COMPLETE (S11, PR #33) — rollover + expire-carryover MD buttons | — |
| Attendance kiosk (Phase 4d) | ✅ MERGED (S11, PR #34 revert + PR #35 kiosk) — barcode+PIN, IDB offline, photos, flags page, My HR attendance+PIN self-service, ICO exemption fix. pg_cron live (20:00 UTC nightly); pin_hash confirmed SHA-256 | — |
| My HR leave-balance scoping (PR #37) | ✅ MERGED (S11) — getMyBalance now staff_id-scoped; PR #36 predecessor closed unmerged (stale base near-miss → Working Rule #9) | — |
| **HR modules stream (#4)** | ✅ **CLOSED** — 4a, 4b (incl. B-1/B-2), 4c, 4d all shipped; deferrals moved to standalone §4 items | — |
| **Full backend audit (pre-#5)** | ✅ COMPLETE — DB fixes S12; Category-4 code fixes merged as PR #41 | — |
| Invoice/logistics/waybill | ✅ fixed & live | — |
| Silent supabase fallback | ✅ fixed (PR #18) | — |
| Staff-payroll state machine | ✅ live (S7, PR #20) | — |
| expense_categories restructure (S16) | ✅ DONE — cost-centre grouping, Labour/Salaries deactivated, Trading Purchases + seeds seeded per §8 | — |
| Payee/vendor system (S16, PR #56) | ✅ MERGED — `supplier_id`/payee fields/Others note, save-as-vendor RPC, pending-vendors section | — |
| Phase 5a payment-request lifecycle (S16, PR #53) | ✅ MERGED — role-differentiated frontend (initiator form, ICO/MD/accountant queues), 23505 collision retry | — |
| Trading/resale order items (S16, PR #54) | ✅ MERGED — source_type toggle + cost_basis in order forms; Resale badge in detail; BDM order-item link in payment requests | — |
| Payment-request History view (S17, PR #59) | ✅ MERGED — full audit trail on detail modal | — |
| Payment-request Edit-while-draft (S17, PR #60) | ✅ MERGED — initiator can edit before ICO review; locked after | — |
| Phase 5b closure logic (S17, PR #61) | ✅ MERGED — `close`/`override_close` actions, evidence-gated per closure_mechanism, dual-actor override log, self-review reporting view | — |
| Truck loading per-product rates (S17, PR #62 + #68) | ✅ MERGED — trip-tiered `truck_loading_rates` table, live editable per product, fixes the broken ₦8 flat rate; delete capability (blocked once payroll moves past draft); Historical badge on backfilled entries | — |
| Truck loading payroll consolidation (S17, PR #68) | ✅ MERGED — redundant `truck_loading_payroll` table, its RPCs, and old broken Labour.jsx truck tab all removed; consolidated onto proven `weekly_labour_payroll` path | — |
| Phase 5c reconciliation gate (S17, PR #63) | ✅ MERGED — whole-file opening+credits−debits=closing gate; explicit acknowledgment when check cannot run; no silent partial ingestion | — |
| Phase 5c reference matching (S17, PR #64) | ✅ MERGED — APC-PR-##### auto-match against payment_requests; amount-agreement gate (mismatch = discrepancy, never auto-confirm); suggested-match review queue | — |
| Phase 5c disbursement source account (S17, PR #65) | ✅ MERGED — `bank_account_id` required on non-cash disburse; recorded on request row; RPC receives `p_bank_account_id` | — |
| Phase 5c match-state machine (S17, DB) | ✅ LIVE — `suggest_bank_match` / `confirm_bank_match` RPCs; `suggested`→`confirmed`/`rejected` with audit trail; replaces unguarded client-side writes | — |
| Historical backfill (S17, PR #66) | ✅ MERGED — `transaction_date` column, `backfill_payment_request` RPC (lands in `disbursed`, mandatory note), `query`/`resolve_query` actions, on-behalf-of picker via `user_profiles_directory` | — |
| Trading/resale corrections (S17, DB) | ✅ LIVE — "9 Inch (Nigeria Standard)" product fixed; APC-INV-2026-2381 source_type corrected; cost_basis accumulating auto-sync trigger on disbursed Trading Purchases requests | — |
| Full landed-cost margin (S17, PR #67) | ✅ MERGED — `order_trading_margin` view + `get_order_trading_margin()` RPC; TradingMarginReport UI (gross vs true margin); client-side field normalization at setRows | — |
| suppliers_select RLS fix (S17, DB) | ✅ LIVE — initiator roles can now see active vendors; was oversight-roles-only | — |
| Staff self-service ID card (S17, DB) | ✅ LIVE — `staff_photos_read` self-access rule added; any linked employee can download own ID card | — |
| NULL-role-bypass security sweep (S17, DB) | ✅ LIVE — 9 functions patched; `NOT IN (...)` now null-safe across schema | — |
| `reconcile_attendance_punches` access (S17, DB) | ✅ LIVE — REVOKE from authenticated; service_role only | — |
| Waybill→truck loading sync (S18, DB) | ✅ LIVE — `fn_sync_waybill_to_truck_loading()` trigger; `apc_map_block_type_to_product_id()` helper; paid entries locked from overwrite | — |
| `truck_loading_log` waybill FK ON DELETE (S18, DB) | ✅ FIXED — was RESTRICT (would block waybill deletion); now SET NULL | — |
| Transit-damage driver linkage (S18, DB) | ✅ LIVE — `damage_log.waybill_id` FK added; 5 records backfilled; `fn_autolink_delivery_damage()` trigger on INSERT | — |
| Duplicate loader assignment — BWR-100XB (S18) | ✅ RESOLVED (S19) — zero duplicate active rows confirmed in `truck_loader_assignments`; `UNIQUE INDEX` on `truck_loading_log(waybill_id)` also added | — |
| `deliveries` table / `damage_log.delivery_id` (S18) | ✅ RESOLVED (S21, PR #84 + DB) — `delivery_id` FK dropped from damage_log + waybills; deliveries table dropped; Reports.jsx damage query fixed to use waybill_id | — |
| Payment-request + ingestion (#5) | **5a ✅, 5b ✅, 5c ✅ (S17)** — 5d (revenue matching) and 5e (treasury funding) queued per §8 design | 5c live-proven → 5d revenue matching |
| Document storage buckets (receipts/lpo/supplier/vehicle) | ✅ **CLOSED** — signed URLs (PR #44 receipts, PR #45 lpo/supplier/vehicle), buckets flipped private, storage RLS role-scoped (S14, migration `storage_policy_cleanup_role_scoped_buckets`) | — |
| Storage policy cleanup (public_* removal, S14) | ✅ COMPLETE — 4 generic + 3 receipts-legacy permissive policies replaced with 9 per-bucket role-scoped policies across 5 buckets; verified via full 8-role × 7-bucket RLS simulation (SELECT+INSERT, positive+negative) | — |
| `waybills.signed_by_name` + `store_officer_id` (S19, DB) | ✅ LIVE — planning-chat migration; on-site signer column (distinct from `receiver_name`) + `store_officer_id` FK → `staff.id` replacing free-text field | — |
| Deletion audit trail — `deletion_log` (S19, DB + PR #71) | ✅ LIVE — table + triggers on invoices, payments, orders, waybills, truck_loading_log; captures deleted-row snapshots (jsonb) with actor + timestamp | — |
| Invoice deletion + order deletion guard (S19, PR #71) | ✅ MERGED — MD-only, confirm-gated, payment-guarded for both; `deletion_log` captures all deletes | — |
| Truck loading duplicate cleanup + unique index (S19, DB) | ✅ LIVE — 9 duplicate `truck_loading_log` rows cleared (~₦28,800 phantom payroll exposure); `UNIQUE INDEX` on `truck_loading_log(waybill_id)` added; zero duplicates confirmed | — |
| Dead code removal + rates-tab crash fix (S19, PR #72) | ✅ MERGED — ~443 lines of dead `TruckLoadingTab`/`LoadingLogForm`/`AssignLoaderForm`/`LoadingWeeklySummary` removed from Labour.jsx; `.order('created_at')` → `.order('updated_at')` crash fix | — |
| '9 Inch 3 Hole Block' product split (S19, DB) | ✅ LIVE — separate product record + loading rate; no longer bundled under '9 Inch (Nigeria Standard)' | — |
| Loading/waybill redesign (S19, PR #74) | ✅ MERGED — loader picker (auto-fill from standing crew, per-trip override, syncLoaders); edit action on log entries (blocked when paid); waybill picker + backfill mode; `signed_by_name`; `store_officer_id` FK dropdown | — |
| Store officer dropdown fix (S19, PR #75) | ✅ MERGED — filtered to `role = 'Store Officer'`; field relabeled "Receiver's Signature (Name)"; placeholder updated | — |
| Driver dropdown fix (S19, PR #76) | ✅ MERGED — filtered to `role = 'Driver'`; `({s.role})` suffix dropped from labels | — |
| Sidebar nav regroup (S20, PR #78) | ✅ MERGED — Operations split into Production/Logistics/HR & Workforce sections; all ids/labels/icons byte-identical, zero logic change | — |
| Payroll week nav UX (S20, PR #79) | ✅ MERGED — shiftWeek() helper; ‹/› prev/next buttons; status badge (No payroll / Draft / Paid / verbatim fallthrough) per week+subtab | — |
| Payroll date-range + draft mode (S20, PR #80; DB) | ✅ MERGED — period_start/period_end on weekly_labour_payroll; payroll_id FKs on daily_roster + truck_loading_log; UNIQUE(week_ending,payroll_type) dropped; range picker + row-level checkboxes + draft-edit mode; draft detected via payroll_id linkage not week_ending. Follow-up DB: advance_weekly_payroll() now cascades paid status to linked rows; 17 rows backfilled | — |
| Payment-request filter + outstanding card (S20, PR #81) | ✅ MERGED — 7-status filter bar (all roles incl. initiators); Outstanding Disbursement stat card for funded requests; status-aware empty-state message | — |
| Trading Margin Report ICO access (S17 open decision) | ✅ CLOSED S20 — ICO stays excluded; no code or DB change needed | — |
| Curing-stage damage KPI + Batches entry (S20, PR #82; DB) | ✅ MERGED — damage_log.stage 'curing' value + batch_id FK + recorded_by retargeted to user_profiles; 7 rows reclassified; KPIDashboard dmgCuring metric + KPICard + PDF row; Batches 'Log Damage' action (store_officer + md only, active batches only) | ⚠️ Real-world usage check next session — first production use by a store_officer not yet confirmed |
| Dead deliveries table cleanup (S21, PR #84 + DB) | ✅ MERGED — Reports.jsx damage query fixed; deliveriesService removed; delivery_id columns + deliveries table dropped | — |
| Labour & Loading dashboard widget (S21, PR #85) | ✅ MERGED — 4 StatCards (Blocks Loaded, Active Loaders, Pending Payroll, Roster Headcount); role-gated; Promise.all fetch | — |
| Staff messaging system (S21, PR #86 + DB) | ✅ MERGED — DM + group threads; per-participant read tracking; user_profiles_directory name resolution; fn_is_conversation_participant SECURITY DEFINER; created_by SELECT policy fix | — |
| Notification bell (S21, PR #87 + DB) | ✅ MERGED — notifications table + RLS + read_at-only trigger; DB triggers on 4 approval chains; fn_resolve_user_by_name helper; bell + dropdown UI; page-level click-through | — |
| Messages shortcut button (S21, PR #88) | ✅ MERGED — MessagesBell.jsx alongside notification bell; reuses unreadMsgCount state; no new polling | — |
| Notification Phase 1 — role reminders | ⬜ FORWARD GOAL — parked; needs agreed per-role SLAs before build | MD ratifies response-time expectations |
| Notification Phase 3 — performance tracking | ⬜ FORWARD GOAL — parked; needs real Phase 2 usage data first | After Phase 2 bedded in |
| **Phase 6 design-lock (S22, PR #91)** | ✅ MERGED — §9 roadmap (6A–6E) added to master doc; planning-only | Build sub-phase by sub-phase |
| Phase 6A maintenance page (S23, PR #92) | ✅ MERGED — PM checklists + downtime log; first real OEE data source | Real-world usage check once crews log |
| Maintenance staff-picker team filter (S23, PR #93) | ✅ MERGED — picker filtered to asset team via `reports_to_staff_id` | — |
| Phase 6B Batches product + curing sign-off (S23, PR #94) | ✅ MERGED — product dropdown/`product_id`, Batch Date, advisory Store-Officer sign-off | Set interlock/kerb curing days (§5) to make it enforceable |
| Batches Edit/Delete role-gate (S23, PR #95→#96) | ✅ MERGED — UI gated to match RLS; #95 re-landed as PR #96 (process recovery) | — |
| Production audit trail + duplicate warning (S23, PR #97) | ✅ MERGED — `updated_at`/`updated_by`; same-day dup guard; `onClick` event-arg bug fixed | — |
| Production dust/chippings auto-deduct fix (S23, PR #98) | ✅ MERGED — keyword-match lookup that never matched "DUST" fixed; deduction now fires | — |
| Roster upsert-dedupe (S23, PR #99 + `fbdad15`) | ✅ MERGED — delete-then-reinsert (RLS silent no-op → dup rows) replaced with upsert + guard; UUID `NOT IN` quoting fix | removed-worker row-count re-check not provable from window (disclosed) |
| Messages nav + notification empty-states (S23, PR #100) | ✅ MERGED — Messages re-added to affected `ROLE_PAGES`; blank notification states fixed | — |
| Production-delete inventory reversal (S23, PR #101) | ✅ MERGED — `deleteEntry` reverses the linked stock movement | — |
| Inventory kg/tonnes toggle + recorder (S23, PR #102) | ✅ MERGED — unit toggle (canonical unit) + read-only "Recorded By" | — |
| Payment-request attachment read-back (S23, PR #103) | ✅ MERGED — stored attachments now listed on the request detail | — |
| Reports expense_date + error-swallow fix (S23, PR #104) | ✅ MERGED — `expense_date` (was non-existent `date`); 13 fetchers stop swallowing PostgREST errors | — |
| Inventory editMovement double-deduct + role-gate (S23, PR #105) | ✅ MERGED — reverses `oldMovement.movement_type` before applying edit; movement buttons role-gated | — |
| P&L accrual rebuild (S23, PR #106) | ✅ MERGED — rebuilt as proper accrual income statement | Data still moving (backfill) |
| Reports rebuild — expense/supplier/cashflow/balancesheet (S23, PR #107) | ✅ MERGED — every column re-verified vs `information_schema`; traps in §10 | Data still moving (backfill) |
| Roster/loading payroll-lock gating (S23, PR #108) | ✅ MERGED — Edit/Delete gated on linked payroll status (locked past draft) | — |
| Truck Loading date-range filter (S23, PR #109) | ✅ MERGED — from/to filter + null-date toggle + payroll signpost | — |
| Multi-role access control (S23, PR #110) | ✅ MERGED — effective roles, union nav, MD `RoleGrantsManager`, `hasRole`; `src/lib/roles.js` | Button-level `hasRole` conversion in 4 files deferred (§4) |
| Phase 6C spares / 6D fleet / 6E dashboard | ⬜ NOT started (§9) | Build after backfill/costing queue (§3) |
| Historical backfill to January | 🟡 IN PROGRESS — totals in flux (§2) | Then physical count + WAC costing (§3) |
| Go-live re-entry / dust gap | parked | MD triggers |

---

## 8. PHASE 5 RE-PLAN — PAYMENT-REQUEST + INGESTION (Session 13, 2026-07-03)

**Status: DESIGN LOCKED (13 decisions). Schema NOT started — blocked on §Pre-schema verification.**
**This section supersedes the §3 line "Payment-request (revenue) + ingestion" — label was stale; Phase 5 is EXPENDITURE-side. Revenue matching is committed as 5d.**

### SUB-PHASE MAP

| Sub | Scope | Depends on |
|---|---|---|
| **5a** | Payment-request lifecycle: request → ICO → MD → accountant disburses. Single reference `APC-PR-#####` as matching spine. States include `md_approved` (awaiting funds) → `funded` (5e hook; until 5e ships, funding approval stays on WhatsApp/paper and `funded` is set manually) → `disbursed` → `closed`. | audit Cat-4 PR merged/parked first (WR#1) |
| **5b** | Attachments (private bucket) + goods-receipt link = existing `stock_movements` row (three-way check: approved/paid/delivered). Evidence-gated closure with logged overrides. | 5a |
| **5c** | Statement ingestion (both accounts, both directions) + **outflow matching only**. Builds shared engine: statement-lines store, match-state machine (unmatched → suggested → confirmed/rejected), accountant confirm screen. Extends existing Phase 0 parser (`src/utils/parseBankStatement.js`). | 5a live |
| **5d** | **Revenue matching — COMMITTED**, starts after 5c live-proven. Matches credits banked by 5c against invoices; adds partial/lump-sum rules + payment-record creation from confirmed matches. Open 5d decision: non-block income (cement, dust, chippings, bags, scrap, asset disposal) has no invoice target — widen invoicing vs categorize-and-confirm. | 5c live-proven |
| **5e** | Treasury funding layer: monthly drawdown revenue→operations, chain accountant → ICO → MD → **board chairman**, against annual budget ceilings (data rows, not a budgeting module). Funding batch moves member requests to `funded`. Inter-account transfer pairs in 5c like top-ups. | 5a; independent of 5b–5d |

**Out of scope (all of Phase 5):** receipt OCR; bank alert email/SMS parsing; depreciation (no bank event — future accounting phase); payroll/labour/advance disbursements (own state machines — tables untouched).

### DECISION LOG (all MD-ratified this session)

1. **Relabel:** #5 = expenditure. Skeleton authoritative over old "(revenue)" label. Revenue = 5d, committed (not a deferral).
2. **Ingest both directions, match debits only (5c).** Credits stored + parked with category tag; matching screen defaults to debits.
3. **Sequencing:** 5c = shared engine + outflows; 5d immediately after 5c live-proven, launches against banked credit rows.
4. **Request boundary = any manually initiated outflow** (incl. supplier purchases, maintenance, tax/levies/fines, medical, capital, bought-in blocks, electricity, diesel). Excluded: state-machine-governed disbursements (staff payroll, labour payroll, advances). Unmatched debits from excluded flows are parked-categorized (payroll/advance/bank-charge/unknown), never anonymous. **Correction on record:** `lpo_orders` is CUSTOMER sales orders (verified in code) — supplier-purchase `source_type` links to `stock_movements`, not `lpo_orders`.
5. **Categories are data — REUSE `expense_categories` (exists, live, is_active + parent grouping; verified S13).** No new payment_categories table; extend for income direction. Both seed lists in §Seeds.
6. **Three-account ingestion (corrected S13):** **`bank_accounts` EXISTS (live: 4 rows = two duplicate pairs, revenue + operations; DEDUPE required; add Moniepoint row).** 5c ingests all three (same parser, no extra build); debit-matching runs on operations + Moniepoint only; revenue-account lines are parked (credits = 5d's dataset, banking from day one). Every statement line account-tagged; every disbursement records its account (the big-from-Taj/small-from-Moniepoint norm can be broken with approval — account is recorded per request, never inferred from amount). Revenue↔operations drawdowns and operations↔Moniepoint top-ups pair as internal transfers, excluded from vendor matching.
7. **Disbursement norm = bank transfer; cash = failsafe** (mechanic/roadside labour). Cash requests run the IDENTICAL approval chain, must reference a logged withdrawal, `disbursement_method='cash'`, close on accountant confirmation (no statement match). Running monthly cash total visible (drift control).
8. **WhatsApp cutoff = FLOATING:** 14 days after the first real request completes request→ICO→MD→disbursed on PRODUCTION. Calendar date announced the day 5a merges.
9. **Matching strategy per account/channel:** Taj = schedule-first (expected-disbursement list), narration secondary; Moniepoint = reference-first. Every disbursement records execution channel: `online_transfer` | `bank_letter` (letter ⇒ narration untrusted — bank clerk types it).
10. **Multi-beneficiary bank letters ⇒ disbursement batch** (one letter = one batch = N requests). Taj posts **one debit per beneficiary — EMPIRICALLY CONFIRMED (S13, real statement: 07-APR-26, three per-beneficiary debits from one instruction).** Line↔request matching primary; line↔batch-total fallback built regardless (posting behavior is bank-internal and can change silently). Moniepoint posts either a **single BULK_TRF-tagged debit for the whole batch** (beneficiary field blank, e.g. 26-Aug-2025 ₦180,298.84, 02-Sep-2025 ₦422,580.00, 09-Sep-2025 ₦432,520.00) or **individual per-beneficiary debits** (e.g. 31-Aug-2025, 11-person salary run, each its own TRF line with beneficiary name) — depends on whether the sender used Moniepoint's bulk-transfer feature for that specific payment run, not a fixed rule per bank. **EMPIRICALLY CONFIRMED (S15, real statement: Moniepoint-Document-2026-07-03T08-58.xlsx, account ...88428).** Matching logic must handle both. Additionally, **Moniepoint bulk batches can carry a partial BULK_TRF_RFD refund credit afterward** if one beneficiary in the batch fails (confirmed 09-Sep-2025, ₦8,120 partial refund against that day's ₦432,520 bulk debit) — a bulk batch's net cost isn't always its original debit amount.
11. **Initiator roles (RPC-enforced, not CSS):** production_manager, logistics_manager, bdm, hr_officer — each requesting within their own domain (PM: production; logistics_manager: logistics/operations; hr_officer: HR/office-management expenses; bdm: business development). store_officer, accountant, and md removed as initiators **(S16 — MD decision)**; **ICO still excluded** — gates, never originates (S7 control principle). Domain restriction (e.g. HR requesting only HR-related spend) is enforced by ICO's review, not by the database — `expense_category_id` stays optional per Decision 13's roadside case, so a hard role↔category mapping isn't reliable; ICO catches out-of-domain or unauthorized requests at approval time with a stated reason.
12. **Reference format:** canonical `APC-PR-#####` (server-side, collision-retry like the six existing generators; sequential, NO year segment). Narration convention `PR#####`, **typed at the START of the narration** ("PR00123 diesel") — Taj truncates the details field at fixed width (verified S13), so a trailing reference is destroyed. Matcher normalizes (case/hyphen/space-insensitive, embedded-anywhere, accepts full form). **Amount-agreement gate:** reference match + amount mismatch = flagged discrepancy, never auto-confirm.
13. **5b closure:** goods categories close on `stock_movements` link; service categories expect receipt attachment; nothing mandatory at initiation (roadside case). **Dual override (accountant OR MD)**, logged with actor; monthly override count split by actor so accountant-overrides-own-disbursement is its own visible line (self-review mitigation).

**Standing rules:** every match is a SUGGESTION until accountant-confirmed (both directions, forever). The payment request is the ONLY money-out truth; `stock_movements.total_cost` is inventory valuation, never "paid".

### EXISTING SUBSYSTEM MAP (S13 — Phase 0 is a full draft of 5c/5d, partly in production use)
Live-verified (code on main + live DB query 2026-07-03). Disposition per component — Phase 5 EXTENDS this; it does not greenfield:
- **`bank_accounts`** — REUSE. Live: 4 rows, two duplicate pairs (revenue ×2, ops ×2). ACTION: dedupe, add Moniepoint.
- **`bank_transactions`** — REUSE/EXTEND as the 5c statement-lines store. Live: 1,277 rows of real ingested history (keep-or-remigrate decision pending). Extend: `suggested`/`confirmed` match states, RPC-guarded confirm (current writes are client-side, unguarded), reconciliation gate at import, account-tagging already present via `bank_account_id`.
- **`expense_categories`** — REUSE (= Decision 5).
- **`expenses` (43 rows; dashboards KPI/Board/Reports read it; Labour.jsx inserts payroll costs)** — DO NOT convert or touch. New `payment_requests` table is workflow truth; disbursement writes a linked `expenses` row (accounting projection) so all reporting keeps working. Payroll continues writing expenses directly, outside requests (consistent with Decision 4 boundary).
- **`receipts` table + flow** — REUSE as 5b attachment store (add request linkage) after bucket fix below.
- **Parser `autoMatchTransactions`/`detectCategory`** — SUPERSEDED by 5c rules; DataImport UI is the base to extend.
- **`bank_import_batches`, `bank_reconciliations`** — reuse; reconciliation gate writes into the latter.

#### Live-DB findings (S13 planning-chat verification)
1. **EXPOSURE — `receipts` storage bucket is PUBLIC** (unauthenticated read of vendor receipts). **MD RULING (S13): coordinate flip with the code PR** — accepted interim risk (exploit requires a leaked URL: random path slugs, `file_url` behind finance-role RLS). BOUNDED: signed-URL PR is a standalone scope queued BEFORE any Phase 5 build session (it is on 5b's critical path regardless); bucket flip applied from the planning chat the same day the PR merges, verified by unauthenticated fetch before/after.
   - receipts bucket flipped private 2026-07-03 ✓ (PR #44); lpo-documents, supplier-documents, vehicle-documents also found PUBLIC — same bounded treatment, this PR + planning-chat flip.
   - **✅ FULLY CLOSED (S14, 2026-07-07):** all 4 buckets private + signed URLs live (PR #44/#45); storage.objects RLS layer also tightened — the generic `public_*` policies that persisted after the bucket flips (needed at the time so the app kept working) are now replaced with per-bucket role-scoped policies. See Session 14 entry above for the full verification.
2. **`expenses` has NO guard trigger** — status is a soft column, not a state machine; S12 audit Category 5's CLEAN claim did not cover this table. Accepted risk short-term; 5a replaces this approval path. _(Re-verified S13: `expenses` guard-trigger count = 0.)_
3. `bank_accounts` duplicates + 1,277 legacy `bank_transactions` rows — hygiene items gating 5c.

### STATEMENT EMPIRICS (S13 — verified against real Jan–Jun 2026 Taj PDFs, both accounts, + 12-month Moniepoint Excel)
- **Reconciliation gate confirmed buildable on all three sources.** Taj: identical layout both accounts; opening balance + per-row running balance + TRANS SUMMARY; arithmetic verified to the kobo on both. Moniepoint: opening/closing/total debit/credit header + Balance Before/After per row.
- **Fee legs:** every Taj transfer spawns companion debit rows (NIP fee 53.75/26.88/10.75, stamp duty 50, levy 50, monthly SMS) **carrying the parent's narration** — a charge-classification pass MUST run before any matching or fee rows keyword-match as phantom payments. Moniepoint pairs fee legs explicitly via Transaction Ref suffix (`_DEBIT_1/_2`); Taj needs keyword + known-amount heuristics.
- **Reversals:** observed live (06-MAY: 3,000,000 debit + `RevNIP…` credit same day). Match-state machine rule: a reversal credit voids its parent debit's match. Moniepoint exposes a Reversal Status column.
- **Moniepoint columns are rich:** Beneficiary name + institution, clean free-text narration, unique refs — Moniepoint matching = reference + beneficiary + amount, stronger than reference-alone.
- **Revenue account is not inflow-only:** loan in/repayment out (Bilaad ₦102.9M in, ₦92M out), Mudaraba investment flows. Moniepoint credits include non-block sales revenue (stone dust trips, plaster sand) — 5d's inflow dataset spans Moniepoint too.

### EXISTING ASSETS (verified in code this session)
- `src/utils/parseBankStatement.js` (Phase 0): TAJ PDF (pdfjs, DD-Mon-YY, meta-row filter) + CSV + Excel. 5c extends, does not rebuild. **Taj is PDF-ONLY for BOTH accounts (corrected S13 — no Excel option exists); Moniepoint offers Excel or PDF (use Excel).** The Taj parser is therefore a single point of failure for the majority of money out. Mitigation is a MANDATORY reconciliation gate in 5c ingestion: a statement file is accepted only if opening + credits − debits = closing (and per-row running balance validates where present); any mismatch rejects the ENTIRE file loudly — silent partial ingestion is forbidden. A Taj layout redesign = visible ingestion outage + parser patch, never quietly wrong data.
- `staging_transactions` table exists (per audit).
- Store's stock-in IS the goods receipt — no separate GRN table (two-records-one-truth guard, third occurrence).

### PRE-SCHEMA VERIFICATION (WR#8 — blocks schema session)
1. Live column shapes of `stock_movements` and `staging_transactions`. **✅ CLOSED (S13)** — `stock_movements` shape confirmed live (includes `supplier_id` + `reference` columns); `staging_transactions` verified 0 rows and unreferenced by code — legacy scaffolding from the abandoned OCR/alert design, leave in place, out of Phase 5 scope. See results below.
2. How Phase 0 parser output is wired in `App.jsx` (extend vs re-route). **✅ CLOSED (S13) — see results below.**
3. Reconfirm Decision 10 posting behavior. **✅ CLOSED (S15)** — Taj Bank behavior reconfirmed by MD; Moniepoint behavior newly empirically confirmed against real statement data (see Decision 10 above — both bulk-single-debit and individual-per-beneficiary patterns observed).
4. ~~Taj PDF balance fields~~ **CLOSED S13** (see Statement Empirics). Moniepoint xlsx through the app's SheetJS parser: **✅ CLOSED (S13)** — SheetJS parses the real Moniepoint xlsx (2,995 rows, header detected at row 7, malformed styles tolerated).

#### Pre-schema verification results (Claude Code, S13)
- **Item 1 — column shapes (live DB, 2026-07-03):**
  - `stock_movements`: `id` uuid, `item_id` uuid, `movement_type` text NOT NULL, `quantity` numeric NOT NULL, `unit_cost` numeric, `total_cost` numeric, `supplier` text, `reference` text, `issued_to` text, `staff_name` text, `date` date NOT NULL, `notes` text, `created_at` timestamptz, `supplier_id` uuid. → 5b's supplier-purchase link (Decision 4) has `supplier`/`supplier_id`/`reference`/`total_cost` to key on; `total_cost` is the inventory-valuation column (never "paid" — standing rule).
  - `staging_transactions`: `id` uuid, `channel` text NN, `content_hash` text NN, `raw_payload` jsonb NN, `file_path` text, `extracted_amount` numeric, `extracted_date` date, `extracted_party` text, `extracted_ref` text, `direction` text, `proposed_target` text, `ocr_confidence` numeric, `status` text NN, `review_mode` text NN, `promoted_to_table` text, `promoted_to_id` uuid, `promoted_by` text, `promoted_at` timestamptz, `reviewed_by` text, `reviewed_at` timestamptz, `reject_reason` text, `created_at` timestamptz NN, `updated_at` timestamptz. → already a generic staging shape with a promote-to-target lifecycle; usable as a model for the 5c match-state machine.
- **Item 2 — Phase 0 parser wiring (code on main):** the ingest+match flow lives **inline in App.jsx** as an Accounting sub-tab, NOT in the standalone `DataImport` component. Flow: `buildPreview()` → `mapRowsToTransactions` → `bankTransactionsService.checkDuplicates` → `autoMatchTransactions(...)` (App.jsx ~L5242) → `confirmImport()` writes to `bank_transactions`; `detectCategory` used for unmatched debits (~L5896). The separate `DataImport` component (`data_import` route, accountant-only) is the `staging_transactions` OCR/promote path. → **5c extends the inline App.jsx `bank_transactions` reconciliation flow** (add suggested/confirmed states + RPC-guarded confirm + reconciliation gate); the `DataImport`/`staging_transactions` path is a separate lineage, not the 5c base.

### SEEDS
- **Expenditure:** machine maintenance, truck maintenance, production materials (cement/dust/diesel), delivery/diesel-trucks, electricity (prepaid grid), admin, commission, medical, tax/VAT, levies & fines, capital acquisition, bought-in finished blocks, float replenishment, loan/investment repayment, professional services (consultancy), staff welfare/support, bank charges (system category — fee legs auto-classified, never user-selected).
- **Income (5d):** block sales, cement sales, stone dust, chippings, empty cement bags, scrap metal, asset disposal, loans/investments received (funding, not revenue — flag for 5e/5d rules), reversals (system — voids parent debit).

## 9. PHASE 6 — OPERATIONAL EXCELLENCE: MAINTENANCE, QUALITY & FLEET TRACKING (Session 22, 2026-07-14)

**Status: DESIGN LOCKED (5 sub-phases, A-E). Schema NOT started. Sequencing is priority-ordered — each sub-phase ships independently, none blocks starting the next once its own dependencies are met.**

**Origin:** this phase comes out of an external research pass — an industry benchmarking of the company's precast concrete operation against global and Nigerian-market standards, commissioned by the MD. The research compared actual operations against OEE/TPM maintenance benchmarks, NIS 87 quality standards, and Nigerian market context (power reliability, customs lead times for the Turkish-made Conmach MD-20 machine, Abuja construction demand). It identified the company's ~35-50% machine capacity utilization as the top-priority gap — driven primarily by an absent preventive-maintenance program and no spares buffer for imported parts — plus secondary gaps in curing-standard enforcement, fleet downtime (2 of 4 trucks inactive), and role-level performance visibility. Phase 6 is the system-side response: build the tracking objects needed to actually monitor, evaluate, and eventually enforce the improvement plan. The plan itself has no teeth without them.

### SUB-PHASE MAP

| Sub | Scope | Depends on |
|---|---|---|
| **6A** | Maintenance & downtime tracking. PM task templates per asset (Conmach MD-20, each truck) with daily/weekly/monthly/annual checklist items, assigned role, completion logging. Downtime log: every stoppage (machine or truck) with start/end time, reason category (breakdown, changeover, power outage, material shortage, awaiting parts), resolver. This is the top-priority sub-phase — it's what makes a real, measured OEE figure possible for the first time, replacing the current estimate-only ~35-50% figure. | None — can start first |
| **6B** | Curing standard enforcement. Minimum curing age tied to batch creation (default per NIS 87 guidance, MD-configurable); Store Officer's "ripe for picking" determination becomes a system check against that standard rather than pure judgment. Optional quality-test records (compressive strength, dimensions) linked to batches — informational first, groundwork for eventual SON certification. | None — independent of 6A, can build in parallel |
| **6C** | Spare parts inventory. Critical-spares register: part, criticality tier, quantity on hand, reorder threshold, typical lead time (accounting for the multi-week Turkish-parts customs/shipping reality). Alert when stock crosses reorder point. | Loosely benefits from 6A existing first (downtime-reason data helps prioritize which parts are actually critical) but not a hard blocker |
| **6D** | Fleet status tracking. Active/down status per truck (extends existing `vehicles` table), repair log with expected-return date. Visibility into real delivery capacity vs. production output — closes the blind spot that let 2 of 4 trucks sit down without a system-visible capacity impact. | None — independent |
| **6E** | Role-KPI dashboard + reminders. Extends the existing Labour & Loading dashboard widget (built Session 20) with PM completion rate, downtime hours, curing compliance, spares alerts, fleet status. Wires the existing notification system (built Session 21) to all of the above: overdue PM task, batch approaching/exceeding curing window, low critical-spare stock, truck down past expected date. This is also where the previously-parked "phase 1" role-responsibility reminder concept (deferred earlier in Session 21 for being underspecified) becomes concretely buildable — 6A-6D give it real data to alert on instead of invented due-dates. | 6A, 6B, 6C, 6D (needs their data to have anything to surface) |

**Out of scope (all of Phase 6):** the specific penalty/disciplinary-consequence mechanics for underperformance — MD has explicitly deferred this to a separate future conversation once 6A-6E are live and producing real data. Performance-tracking/scorecard system (the earlier-discussed "phase 3") remains parked for the same reason — needs real usage data from this phase first, not built alongside it.

### DECISION LOG

1. **Full 5-phase roadmap recorded now, built incrementally** — MD explicitly chose to document the whole shape upfront (matching how Phase 5 was fully scoped before being built sub-phase by sub-phase), rather than only recording the next single sub-phase and sketching the rest loosely.
2. **Sequencing is priority-ordered by the research report's own gap ranking**, not arbitrary: 6A (maintenance/downtime) first because it's the top-impact, lowest-cost gap per the report and is a prerequisite for ever having a real OEE number; 6B (curing) and 6D (fleet) next as cheap, high-value, independent builds; 6C (spares) after, since it benefits from 6A's downtime data existing; 6E (dashboard/reminders) last since it depends on the others having real data to surface.
3. **Enforcement/penalty design is explicitly out of scope for this phase** — building measurement before consequence, deliberately, so the two aren't tangled together and the KPIs can be evaluated on their own merit first.
4. **This phase supersedes/concretizes the "phase 1" and "phase 3" notification concepts** parked in Session 21 — phase 1 (role-responsibility reminders) was deferred at the time for lacking a real, agreed definition of expected duties; 6A-6D now provide that real definition (PM checklists, curing windows, spares thresholds, fleet status) instead of guessed due-dates.

---

## 10. COLUMN-NAME TRAPS & RECURRING BUG PATTERNS

Reference material distilled from the Session 23 accounting/data-integrity clean-up. **Before writing any query, confirm the column against `information_schema.columns` for the specific table (Working Rule #11).** Do not carry an assumption from one table to another — the same concept has different column names across tables here.

### 10.1 Date columns — where `date` exists and where it does NOT
The single most expensive trap: assuming a table has a `date` column. A query that filters/sorts on a non-existent column does not error usefully through PostgREST in the patterns used here — it returns nothing (or, with the swallowed-error pattern below, an empty array that looks like "no data").

**Tables that do NOT have `date` — use the real column:**
| Table | WRONG (assumed) | RIGHT (actual) |
|---|---|---|
| `expenses` | `date` | **`expense_date`** |
| `supplier_transactions` | `date` | **`transaction_date`** |
| `payment_requests` | `date` | `transaction_date` (money-moved) / `created_at` (record-entered) — distinct, pick deliberately |

**Tables that genuinely DO have a `date` column — do NOT "fix" these to something else:**
`production_log`, `damage_log`, `attendance`, `stock_movements`, `vehicle_fuel_log`. (`stock_movements.date` is `date NOT NULL` — confirmed in §8 item 1.) When a report joins several of these plus `expenses`, some legs correctly read `date` and others correctly read `expense_date`/`transaction_date` in the SAME query — that asymmetry is correct, not a bug to "clean up."

*Root cause of the original bug (PR #104):* `fetchExpensesRange` filtered `expenses` on `date`, which does not exist → every dated expense report returned empty. Fixed to `expense_date`.

### 10.2 `expenses` has no free-text category columns
- `expenses` has **no `category` text column and no `subcategory` column.** Category lives in **`category_id`** (FK) — join `expense_categories` to get a human label; never `SELECT ... category` off `expenses`.
- `expense_categories` itself carries the parent/group structure and `is_active` (used to deactivate Labour/Salaries so they never appear as payment-request options — see §8 Decision 5). Read the label/grouping there.

### 10.3 Supplier naming
- `suppliers` — the company name column is **`company_name`, NOT `name`.** A `SELECT name` returns nothing/errors depending on path. Supplier statement / vendor pickers must read `company_name`.
- `supplier_transactions` — date column is **`transaction_date`** (see 10.1).

### 10.4 RLS delete-then-reinsert bug class (silent no-op → duplicate accumulation)
**Pattern:** app code "replaces" a set of child rows by DELETE-ing them then INSERT-ing fresh ones (e.g. roster worker rows). **Failure mode:** if the table's DELETE RLS policy is *narrower* than its INSERT policy, the DELETE silently affects zero rows for some roles (RLS makes the rows invisible to the delete, no error raised), then the INSERT adds a fresh copy — so every "edit" **accumulates duplicates** instead of replacing.
- **Seen in:** roster edit (PR #99) — fixed by switching to `upsert(rows, { onConflict })` + a duplicate-worker guard, so there is no delete leg to silently fail.
- **Rule:** never model "replace these rows" as delete-then-reinsert on an RLS table unless the DELETE and INSERT policies are provably identical in scope. Prefer `upsert` on a real conflict key.
- **Related trap (same PR):** a PostgREST `NOT IN` / `.not('id','in',...)` filter with unquoted **hyphenated UUIDs** parses wrong — each UUID must be quoted: `("uuid1","uuid2")`. Fixed in follow-up `fbdad15`.

### 10.5 Swallowed-error pattern (a failed query looks like empty data)
**Pattern:** `const { data } = await supabase...; return data || []` — the `error` is destructured away and never checked, so a query that FAILED (bad column, RLS block, network) returns `[]`, indistinguishable from a legitimately empty result. Reports built this way fail *silently and invisibly*.
- **Seen in:** 13 Reports fetchers (PR #104), all corrected to check and surface `error`.
- **Rule:** always destructure and act on `error`. In reporting code especially, an error must be visible (thrown or shown), because "empty report" and "broken report" must never look the same.

### 10.6 Keyword-match inventory lookup (never matches the real item)
**Pattern:** finding an inventory item by fuzzy keyword against a guessed name — e.g. `items.find(i => i.name.includes('granite'))` — when the real row is named something else (the actual item is **"DUST"**, not "granite"/"chippings").
- **Seen in:** `autoDeductProduction` (PR #98) — dust/chippings consumption was never deducted from stock because the keyword never matched the real item name. Fixed to match the actual item records; form field + column wired through so the deduction fires.
- **Rule:** resolve inventory items by id / exact catalogued name, never by an assumed substring. If a name-based lookup is unavoidable, verify it against the live `items` rows first.

### 10.7 Reverse-then-apply on edits (avoid double-deduct)
**Pattern:** editing a stock-affecting row re-applies the new effect without first undoing the old one → double-count.
- **Seen in:** inventory `editMovement` (PR #105) — re-applied a deduction using the *new* `movement_type` without reversing the *old* movement first. Fixed to reverse using `oldMovement.movement_type`, then apply the edit. Same shape as the production-delete reversal gap (PR #101), where deletion didn't reverse the consumed stock at all.
- **Rule:** any edit/delete of a row that changed stock must first reverse the row's *original* effect (using the original type/quantity), then apply the new one. Never apply the delta from the new values alone.

---

## 11. PHASE 7 — MOBILE PLANT LINE & INVESTOR SPVs (Session 24, 2026-10-21)

**Status: DESIGN LOCKED. 7A LIVE (PR #122 merged 2026-10-21). 7B DESIGN APPROVED 2026-10-22; 7B-1 DB APPLIED 2026-10-22 (migration `phase7b1_contracts_cycles_handovers_receiving_warnings`), verified with rolled-back tests; 7B-1 LIVE (PR #123 merged 2026-10-22). 7B-2 DB APPLIED 2026-10-22 (migration `phase7b2_asset_register_and_movements` — run by the MD in the Supabase SQL Editor because connector approvals were being cancelled), verified with rolled-back tests; 7B-2 frontend in PR. 7C not started.**

**Priority override (MD decision, 2026-10-21):** Phase 7 is deliberately moved AHEAD of the §3 work queue, under the §6 sequencing-override rule ("pulling work earlier is the MD's call to make deliberately, not by drift"). The §3 queue (physical count → WAC → waybill linkage → statement parser → DOXIX → ingestion) is **not cancelled**. It continues to govern Dutse/Conmach work and resumes after 7A ships.

**Hard date:** both mobile machines start production **Monday 26 Oct 2026**. 7A must be live before the first block is logged. 7B and 7C follow within roughly two weeks. No investor split happens before the first month closes, so nothing is lost if 7A records the data correctly from day one.

### Origin
APCL is starting a second business line. Smaller modular machines (QTJ4-26B and smaller) are installed on large clients' own sites, unlike the fixed Conmach MD-20 at Dutse. Third-party investors fund the machines. Each machine's economics run through an SPV under the Commercial Term Sheet V2 and Investment Memorandum. The first two deployments are Bilaad (Life Camp) and Sequoia (Kado). Source documents, which the MD confirmed as final on 2026-10-21, are: the Sequoia Commercial Proposal & Terms of Engagement (19 Oct 2026), the Bilaad award plus Contractor Warranty Form, the SPV Term Sheet V2, the Investment Memorandum and the Investor Quick Pitch.

### Contract facts (from the final documents)
| | Bilaad — Life Camp | Sequoia — Kado |
|---|---|---|
| Site | Bali Grove, Plot 135 Kafe, Life Camp | Plot 498 Celina Ayom Crescent, Kado |
| Model | **Service fee**: Bilaad supplies all materials; APCL supplies machine, crew and production management | **Full supply**: APCL buys materials and supplies labour; APCL's profit is what remains after costs |
| Quantity | 174,982 (120,650 × 9" + 54,332 × 6") | Phase 1: 150,000 (125,000 × 9" + 25,000 × 6") |
| Price | ₦241 per accepted block (≈ ₦42.17m) | Opening rates ₦1,000 (9") / ₦960 (6") — reference value ₦149m |
| Money flow | 25% mobilisation advance ₦10,542,665.50 (covers 43,745 blocks) | Rolling 25,000-block cycles, each **fully prepaid in cleared funds** before it starts. Rate re-agreed in writing per cycle |
| Clocks | Warranty: rectify an APCL-caused defect within **2 days** of notice | ~7-day advance notice before a cycle ends. After the completion notice, Sequoia has **7 calendar days** to send the schedule, agree the rate and mobilise; otherwise APCL may produce for third parties. Resume within **10 working days** after remobilisation. Inspection: **3 working days**, then deemed accepted |
| Stock ownership | Materials are **Bilaad-owned** and must never appear as APCL stock or cost | Materials are APCL-owned and costed at the site |

### DECISION LOG (agreed with MD, 2026-10-21)
1. **Every operational record is tagged by site and machine.** This covers Dutse, Kado and Life Camp, and later sites. Existing records default to Dutse.
2. **Two contract models are supported side by side:** `service_fee` (Bilaad) and `full_supply` (Sequoia). Neither contract's terms are carried over to the other.
3. **Each machine is its own investment pool.** A machine can have one or more investors. Different machines have different investors.
4. **Simple split first.** Each investor's share of the investor portion is pro rata to the capital they contributed. The waterfall thresholds (1×, 1.5×, 2× ICA) are measured on the pool total, so all investors in a pool move tiers together. Per-investor terms are deferred until a real deal needs them.
5. **Waterfall as per Term Sheet V2:**
   - below 1× ICA: 65% investor / 35% APCL
   - 1× to 1.5×: 35 / 65
   - 1.5× to 2×: 25 / 75
   - above 2× through Year 5: 20 / 80

   NDC is calculated monthly from cash actually received. At a threshold crossing, only the amount needed to reach the threshold uses the earlier tier. Bridge refunds reduce the ICA and are not counted as return.
6. **APCL collects and the app allocates.** Clients keep paying APCL, because both contracts are in APCL's name. The app tags every receipt to its machine and treats it as owed to that machine's SPV until a monthly transfer.
7. **SPV accounts live in the app as a separate ledger per machine.** They are kept apart from APCL's main accounts (TAJ Revenue, TAJ Operations, Moniepoint), so APCL's books stay clean and each investor sees only their own machine.

### SUB-PHASE MAP
| Sub | Scope | Depends on | Deadline |
|---|---|---|---|
| **7A** | Site and machine tagging (below) | None | **Live before Mon 26 Oct 2026** |
| **7B** | Site contracts and cycles | 7A | ~2 weeks |
| **7C** | Investor pools and SPV ledger | 7A; 7B for receipts | ~2 weeks, before first month-end |

**7A — site and machine tagging**
- **DB (planning chat applies):**
  - New table `production_sites` with code, name, `site_type` (`factory`/`client_site`), `contract_model` (`own_sales`/`service_fee`/`full_supply`), client name, address and active flag. Seeded with DUTSE, KADO-SEQ and LIFECAMP-BIL. RLS: read for operational roles, write for MD only. Default anon/authenticated grants revoked.
  - `assets.site_id` added. Two machines added: QTJ-01 at Life Camp and QTJ-02 at Kado. These labels are editable.
  - NOT NULL `site_id` added to `production_log`, `batches`, `damage_log`, `daily_roster`, `stock_movements`, `inventory_items`, `downtime_log`, `expenses` and `payment_requests`. All are backfilled to Dutse and indexed.
  - `production_log.asset_id` added, backfilled to the Conmach.
  - `inventory_items.owner` added (`apcl`/`client`).
  - `inventory_items.material` added (`cement`/`dust`/`chippings`/`diesel`), with a unique index on `(site_id, material)`. The four Dutse items are tagged. Production deducts stock by **site + material**, never by name (Rule 10.6).
  - Existing rows were backfilled through a constant column default, NOT an UPDATE, so the roster, payroll and payment-request guard triggers never fired.
  - `daily_roster` uniqueness changes from `(roster_date)` to `(site_id, roster_date)`, giving one roster per site per day.
  - `fn_fill_site_id()` BEFORE trigger:
    - `stock_movements` inherit the site from their item.
    - `expenses` inherit from their source roster or payment request.
    - `damage_log` inherits from its production entry.
    - `downtime_log` inherits from its asset.
    - `production_log` gets the site's active machine.
    - Any record that can't inherit falls back to Dutse.
  - AFTER triggers re-sync an auto-expense's site if its roster or payment request changes site.
  - Follow-up migration `phase7a_machine_models_and_one_roster_per_worker_day` (2026-10-21): machine names/models set; a worker can be on only one roster per day across all sites (double-pay guard); verified with a rolled-back test (same-day second site blocked, next-day other site allowed, date-move clash blocked).
  - Bug fix (2026-10-21, migration `roster_delete_removes_its_auto_expense`): deleting a costed roster used to fail on expenses_daily_roster_id_fkey — the roster's auto-expense is now removed first. Fixes the existing Delete button and the 7A empty-roster cleanup.
- **Site stock items (Rule 10.6):** seeded 2026-10-21 after PR #122 went live (migration `phase7a_seed_site_stock_items`): Kado cement/dust/diesel (APCL-owned) and Life Camp cement/dust/diesel (Bilaad-owned), opening balance 0 by MD decision.
- **Verification done 2026-10-21:**
  - All row counts and the expense and stock totals are unchanged.
  - 0 non-Dutse rows; every production row is linked to the Conmach.
  - Rolled-back live test: a Kado roster's expense was tagged Kado; Life Camp production got QTJ-01; damage, stock movement and downtime inherited the right site; two rosters on one date at different sites both saved.
  - anon cannot read `production_sites`.
- **Frontend (Claude Code, one branch, one PR):**
  - **Entry screens:** add a site picker on production, roster, damage, downtime, stock movements and payment requests, defaulting to Dutse.
  - **Production entry:** set `asset_id` to the site's machine.
  - **Stock deduction:** `autoDeductProduction` resolves items by `site_id` + `material`, never by keyword.
  - **Finished goods:** batches at a client site must NOT increase Dutse `finished_goods_stock`.
  - **Roster lookups:** lookups by date (App.jsx ~476, labour.js ~144) must also filter by site, since one date can now have several rosters.
  - **Reports:** add a site filter to reports, dashboards and the KPI view. Low-stock alerts are scoped by site.
- **Verification:**
  - **Before migration:** snapshot row counts per affected table.
  - **After migration:** confirm counts are unchanged, every row is Dutse, and inserts from each source path land on the right site.
  - **Role tests (Rule 7):** smoke-test as `production_manager`, `assistant_production_manager`, `store_officer`, `hr_officer`, `ico`, `accountant` and `md` on the Vercel preview before merge.

**7B — site contracts, receiving, handover, warnings, reports, asset register** (design approved by MD 2026-10-22)

#### Principles
- **The cycle is the unit of money.** Each contract is a series of prepaid cycles. A Sequoia cycle is 25,000 blocks, fully paid before it starts. Bilaad's cycle 1 is the 25% mobilisation advance, covering 43,745 blocks. One model, one set of warnings, for both contract types.
- **Forecasts use actual output, never rated output** (MD, 2026-10-21: the proposals deliberately understated output, and real site capacity is not yet known). The forecast rate is the site's average over its last 5 production days. Until 5 days exist, it falls back to the contract's planning rate. Planning rates, editable by the MD:
  - Bilaad: 2,777/day (174,982 blocks ÷ 63 days in the award).
  - Sequoia: 2,880/day (the conservative figure; the proposal states none).
- **Warnings are prompts for the MD, never automatic messages to clients.** The app tells APCL. The MD or site manager decides what to send.
- **Client-facing reports carry quantities only.** No APCL costs, material prices or margins ever appear on a client PDF. The Sequoia margin is thin, so this matters.
- **Money is recorded once.** Cycle payments are recorded against the cycle with a reference. A link to the existing invoices/payments flow is optional and is reconciled in 7C. 7B does not change the existing accounting.

#### Delivery order
- **7B-1, this week, needed from cycle 1:**
  - contracts and cycles
  - cycle payments
  - block handover and acceptance
  - material receiving with accept/reject
  - forecasts and warnings
- **7B-2, following week:**
  - weekly site PDF
  - capital asset register

#### 7B-1 — tables (planning chat applies; RLS on; anon/authenticated defaults revoked)

**`site_contracts`** — one row per client contract.
- **Fields:** `site_id`, `client_name`, `contract_ref`, `contract_model` (`service_fee`/`full_supply`), `total_qty_9in`, `total_qty_6in`.
- **Money basis:** `fee_per_block` (service fee) or `opening_rate_9in` / `opening_rate_6in` (full supply).
- **Warning settings:** `planning_rate_per_day`, `advance_notice_days` (Sequoia 7), `material_warning_days` (default 3), `status`, `notes`.
- **Seeded:**
  - Bilaad: BR/PMO/BALI GROVE/APCL/2026/001, 120,650 × 9" + 54,332 × 6", ₦241/accepted block.
  - Sequoia: Phase 1, 125,000 × 9" + 25,000 × 6", ₦1,000 / ₦960 opening.

**`contract_cycles`** — one row per prepaid cycle.
- **Identity:** `contract_id`, `cycle_no`.
- **Scope and price:** `qty_9in`, `qty_6in`, `rate_9in`, `rate_6in` (agreed for this cycle), `amount_due`.
- **Payment and dates:** `amount_received`, `payment_ref`, `paid_on`, `schedule_received_on`, `started_on`.
- **Notices:** `advance_notice_sent_on`, `completed_on`, `completion_notice_sent_on`.
- **Computed by the DB, not typed:**
  - `remobilisation_deadline` = completion notice + 7 calendar days (Sequoia §3/§6).
  - `third_party_from` = deadline + 1 day.
- **Statuses:** `awaiting_payment` → `active` → `completed` → `closed`.
- **Rule:** a cycle cannot become `active` until `amount_received >= amount_due` and a schedule date is set (Proposal §3: "not required to commence until … full mobilisation … in cleared funds"). This is enforced by a guard trigger. The MD can override with a written reason, which is audited.
- **Seeded:**
  - Sequoia cycle 1: 25,000 blocks, mix per Sequoia's schedule (MD enters it).
  - Bilaad cycle 1: 43,745 blocks, ₦10,542,665.50.

**`block_handovers`** — what is handed to the client, and the client's verdict.
- **Fields:** `site_id`, `cycle_id`, `handover_date`, `block_type`, `qty_handed_over`, `qty_accepted`, `qty_rejected`, `rejection_reason`, `client_rep`, `photo_path`, `status` (`pending`/`accepted`/`deemed_accepted`/`partly_rejected`/`rejected`).
- **Sequoia (§7):** a handover still `pending` after 3 working days becomes `deemed_accepted`, via a nightly job.
- **Bilaad:** the fee is earned only on accepted blocks (₦241 per accepted block).
- **Warranty clock:** a rejection opens a 2-day rectification clock (warranty form). It is closed by a rectification entry.
- **Stock:** handover moves blocks out of site yard stock (see "Site yard" below).

**`material_receipts`** — every delivery checked on arrival.
- **Fields:** `site_id`, `item_id` (a site stock item), `received_on`, `qty_delivered`, `qty_accepted`, `qty_rejected`, `rejection_reason`, `supplier_or_source`, `truck_or_waybill_ref`, `photo_path`, `received_by`.
- **Write path:** one SECURITY DEFINER RPC, `record_material_receipt`. It inserts the receipt, adds **only the accepted quantity** to stock (stock movement + current stock) and notifies the MD of any rejection. It is atomic, so receipt and stock can never disagree. Direct inserts are blocked.
- **Client notice:** for client-owned material (Bilaad), the rejection produces a ready-to-send notice (date, material, quantity, reason, photo). This is APCL's written record under the warranty form's "promptly notify apparent defects in materials before use".
- **Edits:** reverse-then-apply, Rule 10.7.

**Site yard (handover stock).** Client-site blocks never enter Dutse `finished_goods_stock`. 7B adds a per-site yard balance: accepted batches minus handovers minus damages. The site page shows it as a view, not a stored counter, so it cannot drift.

#### 7B-1 — forecasts and warnings
- **View `v_cycle_forecast`** (per active cycle):
  - blocks counted toward the cycle (Sequoia: produced at the site since the cycle started; Bilaad: accepted)
  - blocks remaining
  - 5-day actual average, or the planning rate
  - forecast days left and forecast completion date
- **View `v_site_material_runway`** (per site item): current stock, 5-day average daily usage from `production_log`, days left.
- **Nightly job (pg_cron) `run_site_warnings()`.** Each warning goes to md and production_manager through the existing `notifications` table, at most once per day per warning:
  - **Sequoia cycle near end:** forecast days left ≤ 7 and advance notice not yet sent → "Send Sequoia the 7-day notice".
  - **Cycle complete, completion notice not sent** → "Send completion notice".
  - **Remobilisation window:**
    - day 5 of 7 → "2 days left for Sequoia to remobilise".
    - day 8 → "Third-party production now allowed (§6)".
  - **Remobilised:** after Sequoia remobilises, a 10-working-day resume deadline is tracked.
  - **Bilaad advance running out:** forecast days left on cycle 1 ≤ `advance_notice_days` (default 7) → "Request next Bilaad payment".
  - **Materials running low:** any site item with days left ≤ `material_warning_days` → "Kado cement: ~2 days left". For Bilaad items the message reads "ask Bilaad for materials".
  - **Handover pending** 2 working days (Sequoia), the day before deemed acceptance → "Chase written acceptance".
  - **Rectification open** past 2 days → "Bilaad defect not yet rectified".
- **Marking a notice as sent:** an MD "mark notice sent" button on the cycle stops the repeats and records the date. That date is evidence of notice.

#### 7B-1 — screens (Claude Code)
- **Site Contracts page** (md, accountant, ico read; md write; production_manager read):
  - per contract: cycles list with status chips
  - for the current cycle: progress bar (done/remaining), forecast finish date, notice buttons, payment entry
- **Material Receiving** (store_officer, production_manager, APM): one form per delivery, accepted/rejected split, photo, and a "copy rejection notice" button (WhatsApp-ready text).
- **Handovers** (production_manager, APM, store_officer enter; md sees all): handover entry, then the client verdict entry; deemed-acceptance shown automatically.
- **Site dashboard card per site:** today's output, 5-day average, cycle remaining, forecast finish, material days left, open warnings.

#### 7B-2 — weekly site PDF
- **Contents:** one PDF per site per week (Mon–Sun):
  - production by type
  - handed over / accepted / rejected / pending
  - damages
  - materials received (accepted/rejected), used and remaining
  - yield (blocks per bag) against budget (40 for 9", 45 for 6")
  - cycle status (prepaid, done, remaining, forecast finish)
  - for Bilaad: fee earned on accepted blocks and advance remaining
- **Versions:**
  - a client version: quantities only, plus the client's own payments
  - an internal version, which adds material cost and margin for Sequoia
- **Sending:** generated in the app; the MD or site manager sends it (MD decision, 2026-10-21).

#### 7B-2 — capital asset register
- **Extend `assets`:** add `category` (machine, generator, mould, pallet, trolley, mixer, tank, pump, storage, tool, vehicle, other), `quantity`, `serial_or_tag`, `acquired_on`, `acquisition_cost`, `funding_source` (`apcl` or an investor pool, linked in 7C), `condition` (`good`/`fair`/`needs_repair`/`out_of_service`) and `notes`.
- **New `asset_movements`:** asset, from site, to site, date, quantity, reason, moved by. The asset's site updates through a trigger.
- **Register view per site:** feeds the SPV fixed-asset register in 7C (Term Sheet §5) and the plant-removal list at demobilisation (Sequoia §10).
- **Seed:** the Conmach, QTJ4-40 and QTJ4-26B now; generators, moulds, pallets and trolleys entered by the MD.
- **As built (2026-10-22):** `assets.asset_type` now allows `equipment` (non-machine, non-vehicle items). New columns on `assets`: `category` (required), `quantity`, `serial_or_tag`, `acquired_on`, `acquisition_cost`, `funding_source` (`apcl`/`investor`), `investment_pool_ref` (linked properly in 7C), `condition`, `notes`, `parent_asset_id`, `updated_at`. Existing rows: vehicles → category vehicle; machines → machine; QTJ-01/QTJ-02 → funding investor. `asset_movements` is written only by the RPC `move_asset(p_asset_id, p_to_site_id, p_quantity, p_moved_on, p_reason)` (md, production_manager, APM, logistics_manager). A part move splits the record with a pro-rata cost (e.g. 200 of 600 pallets). A direct edit of `assets.site_id` is blocked by `trg_assets_site_guard`, so every move is logged. View `v_site_asset_register`. The accountant can now read `assets`.

#### Open items for 7B
- **Bilaad payments after the advance:** the payment schedule after the mobilisation advance is not recorded. The design handles any next payment as cycle 2, but the actual NEC4 payment terms (interim valuations?) need confirming.
- **Bilaad signature:** the Bilaad award was "not yet signed" as of 15 Oct. Confirm the signed version before seeding, in case targeted amendments changed the quantities or the fee.
- **Sequoia cycle 1 mix:** the 9" / 6" split comes from Sequoia's written schedule (Proposal §3). The MD enters it when received.
- **Working days:** Mon–Sat or Mon–Fri? This affects the 3-working-day and 10-working-day clocks. Assumed Mon–Fri, excluding public holidays (holidays entered by the MD).

**7C — investor pools and SPV ledger (design superseded 2026-10-23; DB LIVE 2026-10-23)**
The machine-based draft above (investment_pools / pool_investors / capital_events) was replaced after MD review on 2026-10-23. Decision 3 ("each machine is its own pool") is SUPERSEDED: the pool is per SITE.

DECISIONS (MD, 2026-10-23)
- Investors are entered manually in an investor register and picked from lists. Production sites likewise; new sites/investors are added without code.
- One pool per site. Several investors may fund different items at one site (machine, generator, pallets…).
- An investor's share of the investor portion = their capital-days ÷ the site's capital-days in the month (mid-month top-ups and asset moves are fair).
- Capital tied to an asset follows the asset: when it moves (move_asset), its capital moves from the move date, pro rata to quantity for part moves.
- APCL's own capital at a site counts in the pool: APCL is a contributor in the register, earning its capital share of the investor portion on top of its operator share.
- Terms are DATA, not code (term_templates, versioned): tiers, term years, deductible expense categories, optional management fee (pct + basis). Seed "Term Sheet V2" (65/35 <1×, 35/65 1–1.5×, 25/75 1.5–2×, 20/80 >2×; fee 0). A version used by an approved month is locked; changes = new version + site_pool_terms effective date.
- Optional APCL management fee kept as a switchable field (default 0). Switch on only in a new terms version agreed with that investor — Term Sheet §10 bars introducing it to suppress NDC.
- Deductions follow Term Sheet §10 (direct site costs, staffing/supervision, machine & generator maintenance, taxes, insurance, reserve, working capital, SPV admin/audit, approved-budget items). Only expenses tagged to the site count. Reserve (§14) is a monthly budget amount per site, not a fixed %.
- Thresholds count only distributions actually PAID (§12). Negative months carry a deficit forward.
- Collection: APCL keeps collecting (contracts in APCL's name). Every client receipt is recorded once in site_receipts and is owed to the site's SPV until the monthly transfer. The final investor agreement must amend Term Sheet §13 (dedicated SPV bank account) accordingly.

AS BUILT — DB (applied 2026-10-23 via the SQL Editor after a rolled-back test that matched hand calculations; record: supabase/migrations/20261023000000_phase7c_investor_pools_ndc_waterfall.sql)
- Tables: investors (APCL seeded, kind='apcl'), capital_contributions (contribution | bridge | bridge_refund | correction; no edit/delete — corrections are offsetting entries), term_templates, site_pool_terms, site_reserve_budgets, site_receipts (void, never edit/delete; locked once the month is approved), spv_transfers, ndc_periods (draft → approved | voided), distributions (written only by the functions).
- assets.investor_id (pick from the register; investment_pool_ref is legacy free text).
- contract_cycles.amount_received is now kept equal to the cycle's receipts. The existing 7B-1 payment form still works: a direct increase auto-creates a site receipt for the difference; a decrease is refused ("void the receipt").
- RPCs: compute_ndc_period(p_site_id, p_month) [md, accountant; month must have ended; earlier drafts must be approved first], approve_ndc_period(p_period_id) [md; refused while the month has pending site expenses], void_ndc_period(p_period_id, p_reason) [md; refused if any line paid or a later month approved], mark_distribution_paid(p_distribution_id, p_paid_on, p_reference) [md, accountant].
- Helpers: fn_site_capital_on(site, day), fn_asset_family_site_weights(asset, day), fn_site_terms(site, month), fn_my_investor_sites().
- Views: v_spv_ledger (receipts owed to SPV, transfers, payouts), v_investor_position (capital, paid, due per investor per site).
- RLS: md/accountant/ico/board_member read; md writes investors, capital, terms, reserve; md/accountant record receipts and transfers. A login linked via investors.user_id reads only its own sites, approved months and its own distributions (role 'investor' to be added in the 7C frontend).
- Test (rolled back): Kado Sept — receipts ₦12.0m, deductible ₦4.0m, excluded ₦0.1m, reserve ₦0.5m → NDC ₦7.5m; ICA ₦30m; investors 65% = ₦4,875,000 (A ₦4,618,421 @94.74% capital-days; APCL-as-contributor ₦256,579 from 16 Sept); APCL operator ₦2,625,000. Life Camp tier crossing (ICA ₦1m, NDC ₦5m) → investors ₦2,006,593.41 across all four tiers. Locks held: payment decrease, receipt into approved month, edit of used terms, recompute of approved month, bad tiers, accountant approval.

7C FRONTEND (next — Claude Code): Investor register; capital contributions per site; terms editor (tiers, tick-box deductible categories, fee, versions) and site terms assignment; reserve budget per month; site receipts (record/void) replacing the cycle payment edit; monthly close page (compute → review → MD approve → mark paid); SPV ledger per site; investor read-only portal.

### OPEN ITEMS (raised this session — MD to action or decide)
- ✅ **Repo was found PUBLIC (2026-10-21); MD set it PRIVATE the same day.** Anonymous access is now refused (verified). Only the current tree was scanned for secrets (none found); older commits were not checked.
- ✅ **Backup tables locked (2026-10-21):** `_backup_roster_entries_20260721` and `_policy_snapshot_20260727` now have RLS on and all anon/authenticated grants revoked (verified). Dropping them is optional and is the MD's call.
- **The Supabase connector cancelled `apply_migration` 4 times on 2026-10-21, then worked.** Cause unknown. If it recurs, check claude.ai → Settings → Connectors → Supabase tool permissions.
- ✅ Machines confirmed by MD 2026-10-21: QTJ-01 = QTJ4-40 at Life Camp (Bilaad), rated 2,880–3,000 blocks/day, 25–30 kVA; QTJ-02 = QTJ4-26B at Kado (Sequoia), rated 4,430–5,000 blocks/day, 30–40 kVA. Asset names/metadata updated live.
- ✅ MD decided 2026-10-21: QTJ blocks are logged under the existing products '9 Inch 3 Hole Block' and '6 Inch 3 Hole Closed' (14-day cure); the site filter separates machines.
- **Investor pack vs final contracts (factual, for MD awareness):**
  - The Memorandum, Term Sheet §16 and Pitch still show Bilaad at 206,361 blocks / ₦49.733m, where the award is 174,982 / ≈₦42.17m.
  - The Pitch says the customer funds materials, which does not hold for Sequoia (full supply).
  - Sequoia's 9" rate of ₦1,000 leaves roughly ₦209/block over materials, against the ₦241 service-fee basis.
  - The Term Sheet/Memorandum/Pitch describe the investor's QTJ4-26B with Bilaad as its anchor and a 2,880/day planning rate. Confirmed deployment puts the QTJ4-26B at Kado (Sequoia, full supply) and the QTJ4-40 at Life Camp (Bilaad); the QTJ4-26B is rated 4,430–5,000/day. The investor pack's anchor economics and capacity figures need re-basing before the SPV closes.
- **Machine ownership wording:** Sequoia §10 calls the plant "APCL's property", while Term Sheet §5 places it in the SPV. Check this with counsel before the SPV is formed.
- **This master document was last updated 2026-08-07 (PR #110); the repo is at PR #121.** Bring §1 session history up to date for PRs #111–#121 when this section is merged.

## 12. AUDIT BACKLOG — ChatGPT read-only audits (from 2026-10-25)

Method (MD, 2026-10-29): the MD brings each ChatGPT audit report here one at a time; the planning chat verifies every finding against the live database and code, records it below, and fixes Critical/High items in the background in priority order. Database changes only through the planning chat (Rule §6); app changes through Codex PRs reviewed by the planning chat before merge.

Status key: **DONE** = live and verified · **READY** = migration written + checked against live definitions, waiting to be applied · **2A / 3A** = in that Codex PR prompt · **2B** = accounting-basis PR (decision made 2026-10-29) · **LATER** = medium, queued.

### Priority order (work top-down)
1. **P1 — DONE 2026-10-29:** `audit1_remaining_access_fixes` (A1-4..8) and `audit3_payroll_approval_locks` (A3-1,2,7,10,11,12,19) applied and tested (rolled-back tests: 10/10 locks hold, drafts still save, loading expense follows quantity edits).
2. **P2 — DONE 2026-10-29: PR #130 and PR #131 (Audit 2A, 16 items) merged**; next Codex (14 money-screen bugs), then **Audit 3A** (payroll app fixes).
3. **P3 — Audit 2B (accounting basis, DECIDED 2026-10-29)** → Codex after 2A merges. MD: **revenue counts when blocks are delivered.** Planning-chat rules that follow (stated to MD, rejectable):
   - Revenue (P&L, Financial Statements, Board, KPI) = delivered quantity × order price (v_delivered_revenue), by waybill_date. Cash received is shown separately as "Cash received", never as revenue.
   - Customer balance (balance sheet, Board, Reports, AR): per customer, delivered value − confirmed payments; a positive result is a trade receivable, a negative result is a **customer deposit** (liability). Invoices stay the collection document and drive aging; proformas never count.
   - Expenses in profit = approved only; pending shown separately as "awaiting approval"; rejected never.
   - Finished-goods stock valued at production cost per block (same basis as Production Cost Analysis), never at selling price; payables from the supplier ledger (purchases − payments − returns) on every screen.
   - Site scope: when a site is selected, revenue, cash and costs are all that site's; company view = all sites.
   - Historical "as at" dates use only records dated on or before that date.
4. **P4 — DONE 2026-10-29 (DB side):** `audit3b_payroll_links_and_expenses` — A3-3 link guard, A3-4 overlap guard, A3-8 salary_advance_id + realize uses it, A3-13 accountant line payment, A3-14 PM/APM loaders, A3-15 unique (week_ending, payroll_type), A3-17 roster expense date/zero, A3-18 salary-line expenses (18 back-filled), A3-20 trip number kept on edit. Tests (rolled back): paid roster link blocked; overlapping salary line blocked; trip kept on qty edit; accountant records payment; PM saves loader. App side → Codex 3A (docs/codex/AUDIT_3A_SPEC.md). Audit 4A app side: PR #132 merged 2026-10-29.
5. **P2b — Audit 4A, stock owned by the database.** Part 1 (materials) DONE 2026-10-29: `stock4a1_materials_ledger` — balance moves only through stock_movements (trigger, atomic, no clamping: a shortage shows as a negative balance); direct balance writes from the app/receipt functions are ignored during transition; receipt-linked movements editable only by voiding the receipt; item site/unit locked once it has history. Test (rolled back, as Store Officer): in 100 app-style → 100 (not 200), out 130 → −30, edit/delete reverse correctly, receipt 40 → single count, void reverses. Live data note: Dutse materials history does not reconcile (e.g. cement balance 0 vs history −5,336; chippings 47,094,969 vs −1,478,029) → DUTSE COUNT DONE 29/10/2026 (signed Auwal S. Saleh, Ibrahim Abdullahi). Materials entered 2026-10-30 as movements ref COUNT-2026-10-29: cement 0→291 bags, dust 64,881→600 kg, chippings 47,094,969→375 kg, diesel 20,240→0, new item RECYCLED CRUSHED BLOCK 27,000 kg (recovered/recycled damaged blocks). Blocks NOT yet adjusted — counted 9" 6,448 / 6" 1,439 / interlock 2,844 vs system yard 70,407 / 22,384 / 2,680; by records (batched − dispatched) 9" ≈22,707, 6" ≈12,704 → unexplained ≈16,259 9" and ≈11,265 6". ICO reconciling batches vs waybills/gate records before a single signed block adjustment. Original plan: MD APPROVED a physical count (2026-10-29): Store Officer counts cement (bags), dust (kg), chippings (kg), diesel (litres) at Dutse; MD sends the four figures and count date; planning chat enters one 'in' or 'out' movement per material for the difference, note 'Physical count <date>'. Part 2 DONE 2026-10-29: `stock4a2_blocks_ledger` — Dutse yard (finished_goods_stock) and batches.qty_remaining move only from batches, waybills and batch damage records (triggers, atomic, unclamped); app balance writes ignored during transition; batch product/site locked once blocks left it; production delete returns its materials. Test (rolled back): batch 100 app-style → yard +100 not +200; Logistics waybill 30 → yard −30 and batch −30 (A4-2 fixed); edit to 40 → reversed and re-applied; Store Officer delete → 0 rows, yard unchanged (A4-1 fixed); product change after dispatch blocked; accepted 100→120 → +20; damage 5 → −5; MD deletes → back to start exactly. Remaining 4A items need the app (Codex 4A): A4-10 one deduction path for production materials, A4-12 one production entry backing two batches, A4-13 client-site batch 'remaining' should show the site yard, remove the app's own balance writes, waybill delete MD-only + 0-row check.
   Original design (before 2B; production at Kado/Life Camp restarts the week of 2026-11-02). Design (planning chat, rejectable): every stock change — dispatch, waybill delete, production record/edit/delete, stock in/out, batch create/edit/delete, receipt edit/void, handover — becomes ONE database function that changes the balance with `balance = balance + delta` in the same transaction as its record, refuses to go below zero (no silent clamping), and rolls back entirely if any part fails. The app stops writing balances directly; balance columns become writable only by those functions. Planning chat writes the functions + tests; Codex switches the screens to call them; both go live together.
6. All six audits recorded (2026-10-29). Further audits (bank reconciliation, Phase 7 SPV maths — flagged as not covered by audit 2) to be requested later.
7. **Audit 2B — DONE 2026-11-12: PR #134 merged** (one accounting basis; verified on preview against live data: Sept 2026 revenue 18,325,950 / cost 865,000 / cash 19,733,425; receivables 92,997,995 / deposits 38,215,965). Bank lines use recorded current balances because imported statements fail the integrity check (Amantelcom: phone numbers parsed as credits). Balance sheet still ₦40.3m out — data, not code: opening balances (DOXIX asked 2026-11-12), Dutse block count (ICO reconciliation due 2026-11-16), customer receipts missing from the app.
8. **TODO (MD: hold, 2026-11-12) — expense approval enforced in the database.** Today the ≥₦50,000 MD-approval rule exists only in the screen: `expenses_update`/`expenses_insert` let the accountant role set status='approved' on any expense, and the ICO currently holds an accountant grant. Proposed (not applied): only MD approves/rejects a manual expense ≥₦50,000 (DB stamps approver and date); non-MD can insert it only as pending; a non-MD edit of amount/date/category on an approved large expense returns it to pending; expenses created from roster, payroll, loading and payment requests keep their upstream approvals; `status` and `approval_status` always equal. Context: 15 expenses (₦6,053,915, May–Jun) sat status='pending' / approval_status='approved' with no approver; MD approved all 15 on 2026-11-12 (#13 engine oil ₦353,000 is a likely duplicate of the 20 May entry — MD's call).
9. **TODO (small):** cash flow shows "(₦-740,000)" — brackets and minus together; role-grant expiry warning for the MD ~14 days before a grant lapses (grants lapsed silently 7 Oct; `grant_user_role` fixed 2026-11-11 to close lapsed grants and reject past expiry dates).
10. **Recording has largely stopped since September (found 2026-11-12):** no Dutse batch since Aug; costs recorded Sept ₦0.87m, Oct ₦16,000; waybills entered days late. Logins: Production Manager and Store Officer accounts deactivated (last logins 22 Sep, 28 Aug); the active Store Officer last signed in 1 Jul; no in-house accountant login (only DOXIX, 22 Oct); BDM deactivated. Statements from September on are not reliable until records are caught up.

### Audit 1 — security (8 findings)
| ID | Sev | Finding (verified live) | Status |
|---|---|---|---|
| A1-1 | Critical | grant/revoke_user_role callable logged-out; MD check passed on NULL role | DONE 2026-10-25 (no misuse found: 2 grants, both by MD) |
| A1-2 | Critical | order_items_delivery / disciplinary_self writable by anon | DONE 2026-10-25 |
| A1-3 | High | 4 financial views anon-readable | DONE (anon) 2026-10-25; signed-in part → A1-8 views |
| A1-4 | High | any user can add themselves to any conversation and read it | DONE 2026-10-29 |
| A1-5 | High | deactivated accounts keep working (5 inactive, 2 with live sessions; has_role ignores is_active) | DONE 2026-10-29 — login ban + session end on deactivation |
| A1-6 | Medium | payment-request attachments readable by every requester | DONE 2026-10-29 — own requests only; MD/Acct/ICO/Board all |
| A1-7 | Medium | weekly_labour_payroll, truck_loading_rates readable by all roles | DONE 2026-10-29 — 8 operational/finance roles |
| A1-8 | Medium | 10 definer functions callable logged-out; 3 payment views bypass RLS | DONE 2026-10-29 |

### Audit 2 — money totals (23 findings)
| ID | Sev | Finding | Status |
|---|---|---|---|
| A2-1 | High | non-MD order edit duplicated lines (RLS delete no-op) | DONE DB 2026-10-27 (replace_order_items RPC; 10 duplicate lines on 6 orders removed, MD-approved); app call → 2A |
| A2-2 | High | v_delivered_revenue counted a delivery once per duplicate line (₦5.35m overstated) | DONE 2026-10-27 |
| A2-3 | High | proformas shown as customer debt (fallback to order value) | partly #130; rest → 2A |
| A2-4 | High | profit screens use incompatible revenue definitions | 2B |
| A2-5 | High | failed dashboard queries shown as ₦0 | 2A |
| A2-6 | High | dashboard revenue filtered by order date not payment date | 2A |
| A2-7 | High | Financial Statements opening/closing cash always ₦0 (wrong field names) | 2A |
| A2-8 | High | historical balance sheet shows current positions | 2B (historic stock may need DB support) |
| A2-9 | High | balance-sheet current-year profit always ₦0 | 2A |
| A2-10 | High | assets/liabilities differ between Financial Statements and Reports | 2B |
| A2-11 | Medium | receivable totals treat credits differently | 2B |
| A2-12 | Medium | expense approval filters inconsistent (pending/approved/rejected) | 2B |
| A2-13 | Medium | payroll double-counted in Cost Analysis; payroll_runs.total_amount doesn't exist | 2A |
| A2-14 | Medium | adjustments don't reliably hit the right statement/period | 2B |
| A2-15 | Medium | historical customer balances use wrong cut-offs | 2A |
| A2-16 | Medium | Trading Margin repeated orders per invoice, included quotes | DONE 2026-10-27 |
| A2-17 | Medium | Invoice Report query fails (payments joined to orders) | 2A |
| A2-18 | Medium | Supplier Statement empty (orders by nonexistent `name`) | 2A |
| A2-19 | Medium | supplier returns ignored in some balances | 2A |
| A2-20 | Medium | product revenue repeats order per instalment | 2A |
| A2-21 | Medium | KPI profit mixes site and company scope | 2B |
| A2-22 | Medium | Lagos timezone shifts month boundaries | 2A |
| A2-23 | Medium | customer statement/history broken; "deposits held" meaningless | 2A (statement/history); 2B (deposits) |
Also from audit 2 work: invoices — issued/paid now MD/Accountant-only to change or cancel, nothing returns to proforma, delete MD-only — DONE 2026-10-27. Open: Mohr Engineering APC-INV-2026-2413 ₦4,601,000 should be ₦2,386,500 (MD to confirm quantities, then cancel & reissue); Mr Festus invoice says 1,000 blocks, 1,200 delivered and ₦1,320,000 paid (MD to confirm).

### Audit 3 — payroll, roster, loading, advances, leave (21 findings)
| ID | Sev | Finding | Status |
|---|---|---|---|
| A3-1 | High | payroll can be inserted already approved/paid | DONE 2026-10-29 (insert must be draft) |
| A3-2 | High | approval doesn't freeze salary lines, roster workers, loaders | DONE 2026-10-29 (lock triggers; payment fields still recordable while MD-approved) |
| A3-3 | High | paid work can enter another weekly payroll (7 paid rosters unlinked) | 3A + LATER (DB uniqueness) |
| A3-4 | High | salary payroll periods can overlap (1 overlapping pair exists) | 3A + LATER (DB constraint) |
| A3-5 | High | approved payroll loses its own schedule (selection switches to unassigned rows) | 3A |
| A3-6 | High | weekly payroll uses total_pay not net_pay (4 entries differ) | 3A |
| A3-7 | High | approved/disbursed advances financially editable | DONE 2026-10-29 |
| A3-8 | High | advance recovery not tied to a specific advance | LATER (DB) + 3A |
| A3-9 | High | marking weekly payroll paid adds a second labour expense | 3A |
| A3-10 | High | loading quantity edits don't update the expense (18 wrong, net ₦13,140 understated; 20 wrong dates) | DONE 2026-10-29 (trigger + data correction) |
| A3-11 | High | production manager can change live labour rates / approval fields directly | DONE 2026-10-29 (MD-only rates; ICO then MD order enforced) |
| A3-12 | High | approved leave dates/paid status editable; overlapping unpaid leave double-charged | DONE 2026-10-29 (lock); overlap → 3A |
| A3-13 | Medium | ICO/accountant can't reach staff payroll actions; accountant can't record line payment | 3A + DB grant (LATER) |
| A3-14 | Medium | loading saves silently drop the crew for PM/APM (136 unpaid logs without loaders) | 3A + DB policy (LATER) |
| A3-15 | Medium | monthly fixed payroll can't load/generate (ILIKE on date, missing conflict key) | 3A + DB constraint (LATER) |
| A3-16 | Medium | roster edits/deletes not atomic (4 headers disagree with workers) | 3A + LATER |
| A3-17 | Medium | roster date/zero-cost changes don't correct the expense (2 wrong dates) | LATER (DB) |
| A3-18 | Medium | new salary lines have no expense until a later header update (18 lines) | LATER (DB) |
| A3-19 | Medium | costed loading entries can't be deleted (expense FK) | DONE 2026-10-29 |
| A3-20 | Medium | editing an earlier trip can change its incentive rate | LATER (DB) |
| A3-21 | Medium | salary across different-length months uses the first month's divisor | 3A |

### Audit 4 — stock, production, batches, dispatch (13 findings; live check 2026-10-29: no negative balances, no production linked to two batches — holes are real in code, no damage found yet)
| ID | Sev | Finding | Status |
|---|---|---|---|
| A4-1 | High | Store Officer waybill delete restores stock, delete itself refused (MD-only) and shown as success — repeatable | 4A (confirmed: App.jsx handleDeleteWaybill restores before delete; deliveries.js delete ignores 0 rows) |
| A4-2 | High | Logistics dispatch reduces yard but not batch (batches_update excludes logistics; error ignored) | 4A (confirmed: batches.js reduceStock ignores update error) |
| A4-3 | High | batch/movement delete adjusts stock before FK refuses the delete | 4A |
| A4-4 | High | zero-clamping turns shortages into invented stock on reversal; negative issues accepted | 4A |
| A4-5 | High | simultaneous entries overwrite each other (read-modify-write) | 4A |
| A4-6 | High | production reversal ignores restore failures | 4A |
| A4-7 | High | receipt-linked movement editable outside receipt void; void can go negative | 4A |
| A4-8 | High | changing a batch's product leaves yard under the old product | 4A |
| A4-9 | High | waybill keeps an old batch link after product/batch change | 4A |
| A4-10 | High | materials issued to production and then recorded in production are deducted twice | 4A (needs one path: production record is the only deduction; "Stock Out → Production" removed or linked) |
| A4-11 | Medium | item edits can change site/unit without transfer/conversion | 4A |
| A4-12 | Medium | one production entry can back two batches | 4A (DB: allocated ≤ produced) |
| A4-13 | Medium | client-site handovers reduce site yard but not batch remaining | 4A |

### Audit 5 — deletes & hidden errors (9 findings; mostly overlaps earlier audits)
| ID | Sev | Finding | Status |
|---|---|---|---|
| A5-1 | Critical | production delete proceeds when material reversal fails | 4A (= A4-6) |
| A5-2 | High | non-MD order edit duplicates lines | DONE DB (= A2-1); app → 2A |
| A5-3 | High | loader replacement doesn't confirm the old crew was removed | 3A (atomic replace); paid/approved crews already locked (A3-2) |
| A5-4 | High | stock balance changes even when movement edit/delete fails | 4A (= A4-3/A4-7) |
| A5-5 | High | batch edit/delete continues after finished-goods failure | 4A (= A4-3/A4-8) |
| A5-6 | High | Reports fetchers return [] on query failure; suppliers ordered by `name` | 2A item 10 |
| A5-7 | Medium | invoice line replacement doesn't confirm old lines removed | 2A item 2 (live check: invoice_items delete allowed for the same roles that write; 0 of 15 invoices with lines mismatched) |
| A5-8 | Medium | batch stock updates ignore errors | 4A (= A4-2) |
| A5-9 | Medium | invoice/order/opening-balance/batch deletes without row check | 2A items 2 + 15; batch → 4A |

### Audit 6 — role access (6 findings)
| ID | Sev | Finding | Status |
|---|---|---|---|
| A6-1 | High | weekly_labour_payroll readable by every role | DONE 2026-10-29 (= A1-7) |
| A6-2 | High | marketers could read every invoice, invoice line and payment | DONE 2026-10-29 — marketer sees only their own orders' documents (orders.marketer_id = their staff id) |
| A6-3 | High | marketers could read every customer and site | DONE 2026-10-29 — own customers (added_by) or customers on their orders. Decision by planning chat, rejectable: portfolios private; BDM/MD/Accountant still see all. No marketer login active today |
| A6-4 | Medium | board could list all staff-document records | DONE 2026-10-29 — MD, HR, ICO and the staff member only |
| A6-5 | Medium | BDM opens Reports/KPI but can't read expenses | 2B (BDM sees no profit/cost figures; hide those views for BDM) |
| A6-6 | Medium | invoice/order updates broader than the UI | DONE 2026-10-27 (invoice status/delete controls; order lines via replace_order_items) |
Found while checking A6-2: the app loads a marketer's orders/customers by their login id, but orders.marketer_id and customers.added_by hold the STAFF id — a marketer would see an empty list. LATER (no marketer login active); fix in the next Orders PR: use userProfile.staff_id.
Tests 2026-10-29 (rolled back): MD and BDM still see all 102 invoices / 55 payments / 126 customers; board sees 0 staff documents, ICO 2.

---

## 13. SITE RECORDING PLAN — Kado & Life Camp (MD approved 2026-11-18)

**Context (live check 2026-11-18).** Production has started at both client sites; Dutse production is on hold. Site managers: **Umar Mohammed Idris — Kado** (assistant_production_manager, can already record) and **Abubakar Suleman Aliyu — Life Camp** (logistics_manager, cannot record production/batches/handovers/roster). Recording is near zero: Kado's app entries stop at 12 Nov (WhatsApp reports exist for 16–17 Nov); Life Camp has nothing in the app. Both contract cycles still show "awaiting payment, not started". No material receipts at either site (Kado items negative: cement −48 bags, diesel −60 L). Site managers currently report by WhatsApp each evening.

**Contract models (already modelled in the app):**
- **Kado — Sequoia, full supply (materials + labour).** ₦1,000 per 9", ₦969 per 6" (app holds ₦960 — to correct). Phase 1 = 125,000 9" + 25,000 6". Sequoia has paid ₦12m against phase 1 (MD, 2026-11-18). APCL funds all materials, so production value must be tracked against money received.
- **Life Camp — Bilaad, labour only.** ₦241 per *accepted* block; Bilaad funds materials through its own procurement. Award BR/PMO/BALI GROVE/APCL/2026/001 + NEC4 ECSC, signed.

### Bilaad contract rules the app must follow
- **Cement yield is contractual:** planning yields 40 9" and 43 6" blocks per 50 kg bag, 1% production damage allowance (Award 3a). Material ratios cannot change without Bilaad's written approval, and unexplained material variance holds back certification (Clause 7). First Life Camp WhatsApp report shows **26 blocks/bag** — investigate immediately.
- **Production only against an approved written requisition** (3c). Mobilisation advance ₦10,542,665.50 covers the initial target 30,162 9" + 13,583 6" = 43,745; all of it must be accepted before the next payment is certified (6a, 6c).
- **Batch-level records** of materials received and consumed, gross production, rejected blocks, wastage and material balances (3c); receipts, consumption, gross production, rejected and accepted reconciled separately (3a).
- **Acceptance:** inspected and verified by Bilaad's Site Inventory Officer (and technical rep where required) and satisfied by Bilaad QMU. **No deemed acceptance** — app correctly leaves Bilaad handovers pending until signed.
- **After acceptance** blocks are in Bilaad's inventory; release to Trifekta Projects only on the Project Manager's instruction with issue notes and signed delivery acknowledgements (3e). APCL is not liable after handover.
- **Certificates:** cumulative accepted × ₦241 − all previous gross payments (incl. mobilisation); withholding tax deducted from each; needs invoice + verified production and material records (6d).
- **Completion:** 63 days from starting date (starting date = 7 days after mobilisation received). No delay damages stated. Programme of Work must be approved before commencement and kept updated.
- **Idle period (Clause 9):** other customers only if production is blocked by Bilaad dependencies for more than 3 weeks, with prior written notice **and** Bilaad's approval, using no Bilaad materials.
- **Plant:** the award names the QTJ4-26B for Bali Grove; the app shows the QTJ4-40 there and the QTJ4-26B at Kado — regularise in writing.

### Who does what
| Person | Responsible for |
|---|---|
| Site manager | Everything at their site, recorded the same day |
| Client rep (Sequoia / Bilaad Site Inventory Officer) | Signing every handover |
| ICO | Monday check: paper book vs app vs Friday count; differences to MD within a day |
| MD / Accountant | Client payments (gross and WHT) and site expenses |

### Daily routine — one entry, two outputs
- One daily form per site, shaped by the contract: date; blocks by type (9" and 6" separately); breakage; cement bags; dust (**tonnes**); diesel (litres); names of workers present. Kado also records material purchases with prices; Life Camp records Bilaad's deliveries as quantities only.
- The app calculates cost per block (Kado), blocks per bag against the contract yield (Life Camp 40/43), output against plan, days of materials left. Managers never type prices; Kado prices come from purchase receipts.
- **"Send to WhatsApp" button** produces the evening report in today's format from the app entry — no app entry, no WhatsApp report.
- Materials received: quantity delivered/accepted/rejected + photo of delivery note. Machine downtime and stacking breakage when they happen. Friday yard + materials count, signed, photographed — the yard count separates APCL's unaccepted blocks from blocks already accepted into the client's inventory.

### Deliveries
- **Blocks do not leave client plots by truck** (MD, 2026-11-18): the app refuses waybills at client sites; the handover is the delivery. If the idle clause is ever used for other customers, add site sales then.
- Each day's production becomes a batch automatically, ready after curing (14 days for 9"/6"). The handover screen shows cured blocks available and warns above that.
- Handover recorded the same day: quantity by type, client rep's name, photo of signed note; accept/reject with reason.
- Accepted blocks drive billing. Life Camp: certificate value per the rule above, WHT recorded. Kado: warn before produced value exceeds money received / paid milestone.
- Friday check: produced − breakage − handed over = blocks in the yard.

### Rules
- Same day; anything entered >24 h late needs a reason, reviewed by the ICO.
- No block leaves without a handover record.
- Corrections go through the ICO and MD; nobody edits past days.
- Production at Life Camp only against an approved Bilaad requisition.

### Catch-up (this week)
- Start cycle 1 at both sites: start date, mix (Life Camp 30,162 / 13,583; Sequoia per its schedule), payments received (Sequoia ₦12m; Bilaad mobilisation if received). Correct Kado 6" price to ₦969; confirm Kado milestone size (app 25,000; agreed 50,000 combined).
- Kado: all material deliveries; production from 13 Nov onward from the book and WhatsApp reports.
- Life Camp: everything since production started — Bilaad's materials, production, roster, requisition.
- ICO checks the catch-up against the books before sign-off.

### App build order
| Step | What | Who |
|---|---|---|
| A | Site Manager role locked to one site: site fills itself and cannot be changed; nothing defaults to Dutse; waybills refused at client sites; can raise site payment requests | Planning chat (database) |
| B | Site Manager home screen: one daily form per contract, WhatsApp share, handover with cured-stock check, site figures | Codex, reviewed by planning chat |
| C | Install to home screen and stay signed in (mobile stage 1) | Codex, reviewed by planning chat |
Interim until A–C: Umar records Kado now; Abubakar gets a temporary assistant_production_manager grant.

**Step A — DONE 2026-11-18** (migration `20261118163957_site_manager_assigned_site_lock`). Implemented as a site *assignment* (`user_profiles.assigned_site_id`, MD-only) rather than a new role, so it works with today's screens: anyone with an assigned site has the site filled automatically, cannot record for, see or change another site's production, damage, batches, handovers, material receipts, roster, downtime, stock or payment requests, and cannot create waybills at a client site. Site-assigned users can raise payment requests for their site. Verified with rolled-back tests as each user; MD and ICO unchanged. Applied: Umar → Kado; Abubakar → Life Camp, plus assistant_production_manager grant to 31 Dec 2026. Material receipt function confirmed to change stock exactly once.
**Payments recorded 2026-11-18** (TAJ 0001732895): Sequoia ₦5,000,000 (22 Oct) + ₦7,000,000 (25 Oct) against Kado cycle 1; Bilaad ₦10,542,665.50 mobilisation (6 Nov, paid gross — WHT expected on the next certificate) against Life Camp cycle 1. Life Camp cycle 1 = 30,162 9" + 13,583 6", active from 13 Nov (contract start); completion 15 Jan 2027. Kado cycle 1 active from 10 Nov, started before full payment on MD's decision (first job with Sequoia); milestone size and 9"/6" split still to confirm from Sequoia's schedule. Kado 6" price corrected to ₦969. Note: TAJ alert shows ₦11,354,561.99 available on 6 Nov against the app's recorded ₦97,979.48.

### B1 and late-entry rule (2026-11-18)
- **B1 — DONE:** PR #138 merged (afe3e21) and `production_materials_in_db` switched ON 18 Nov 21:40. Dust is calculated as blocks produced (gross, incl. breakage) × kg per block from `site_block_standards` (MD: 9" 23 kg, 6" 20 kg at Kado and Life Camp; MD-editable in Products). The database posts all production materials. Kado's three earlier entries recalculated (they had been typed in tonnes): dust stock −43,493 kg until deliveries are entered. Material Receiving defaults dust/chippings to tonnes and confirms any kg delivery under 100.
- **Late-entry rule (MD 2026-11-18) — database live, enforcement OFF:** production, standalone damage, waybills, handovers, material receipts, roster and downtime may be entered up to 1 day after their date. Every older entry (insert, or an edit that moves its date) is logged to `late_entries` for ICO review from now on. Future dates are refused except on waybills. When `late_entry_reason_required` is switched ON (after the screens collect `late_reason`), older entries without a reason (10+ characters) are refused. `record_material_receipt` gained `p_late_reason`. ICO/MD review via `review_late_entry`.

### Recorder stamp and staff cleanup (2026-11-19)
- **Production recorder — DONE** (migration `20261119051556_production_log_recorded_by_stamp`): none of the 96 production records had `recorded_by` filled; the screens never sent it. The database now sets it from the login's staff link on every new entry (whatever the form sends) and keeps it unchanged on later edits (`updated_by` tracks edits). Verified with a rolled-back test as Umar. Kado entries for 16–18 Nov backfilled to Umar (entered 21:57–22:03 on 18 Nov; late-entry log names him for 16 Nov; he confirmed at 22:10); their stock movements checked unchanged. Earlier Kado entries (10–12 Nov) and all Dutse entries stay blank.
- **Late-entry rule switched ON** 18 Nov 22:21 after PR #140 was live; Umar's 16 Nov entry (21:57) predates it, so it is logged for ICO review without a reason.
- **#141 merged and live** 18 Nov: site forms open on the user's assigned site as fixed text.
- **Staff cleanup (MD 2026-11-19: every deactivated login is a leaver):** three test logins (two accountant, one production manager) switched off and blocked from sign-in; attendance PINs switched off for all 9 leavers (the kiosk drops them on its next sync); Emmanuel Igbudu and Godfrey Micah marked terminated. MD: keep all advances and their requests — leaver advances and Auwalu's open leave request left as they were. Abubakar's profile name corrected (67 of his records renamed; 4 approved/paid payrolls are locked and keep the old name).
- **Open from cleanup:** fired vs resigned, last day and reason for each leaver; new line manager for Ransom Abang Osang, Ibrahim Abdullahi and Musa Tahir (reported to Auwalu); Auwalu's 42 unfinished payment requests (₦14.0m) and 12 paid-but-not-closed (₦1.69m) await ICO; system-wide 102 approved requests (₦16.4m) never marked paid; the app has no way to cancel a payment request; deactivating a staff member does not switch off their PIN and rejecting an advance does not clear its balance (both need a database fix); Auwal Saleh clocked in on 5 Nov — confirm his last day.
- **Next frontend PR (b4):** site managers can raise payment requests for their site — prompt issued 19 Nov.

### Client material requisitions — Life Camp (MD 2026-11-19)
- **Flow (MD approved):** site manager raises → MD approves → marked sent to the client PM (Bilaad: Abdulkadir, Bali Grove PM) → client approval recorded (who, date, screenshot). ICO sees all, does not hold. Needed-by at least tomorrow (MD gives Bilaad 24 h notice).
- **Requisition 1 (MD):** Bilaad's own figures — 11,994 9" + 4,255 6" = 16,249 (Award target is 43,745; MD accepts 16k first). At 50% of the current approved requisition the app asks for the balance (18,168 9" + 9,328 6") and, once sent, reminds daily until Bilaad approves; every reminder is logged as Clause 9 evidence.
- **Materials:** contract yields 40 / 43 blocks per bag + 1% (Award 3a); 23 kg (9") / 20 kg (6") = dust and 3/8 together (MD: cement weight negligible) with an optional 3/8 figure per block; diesel 20 L per 1,000 blocks (Kado actual) until Life Camp's own is known. Requisition 1 calculated: cement 403 bags, dust+3/8 364.6 t, diesel 329 L. Lines editable until MD approval.
- **Database — DONE** (`20261119063612_client_material_requisitions`, `20261119063711_client_requisition_progress_order_by_reference`): `client_requisitions` / `_lines` / `_events`; RPCs `create_client_requisition`, `set_client_requisition_line`, `advance_client_requisition` (submit, return, approve, mark_sent, record_client_approval, close, cancel, log_reminder), `client_requisition_progress(site)`, `client_requisition_supplied(req)`; `material_receipts.requisition_id` via `record_material_receipt(..., p_requisition_id)`; `site_block_standards` + `chippings_kg_per_block`, `blocks_per_bag`, `diesel_l_per_1000`; Life Camp 3/8 stock item (Bilaad-owned). Read-only tables; writes only through the RPCs; visible to MD/ICO/accountant/board/production manager and the site's assigned users. Inert until the screens ship.
- **Live check 19 Nov:** Abubakar entered 17 Nov (690 9", 27 bags) and 18 Nov (771 9", 27 bags) at 07:14 — **25.6 and 28.6 blocks per bag against the contract's 40**; at that rate 403 bags make about 10,900 blocks, not 16,249, and Clause 7 holds back certification for unexplained material variance. Life Camp pace ~700–770/day, so 16,249 lasts ~3 weeks and the 50% point comes ~day 11.
- **Diesel cash from Bilaad — deferred:** Clause 3b bars APCL buying at Bilaad's expense without prior written authorisation. Get it in writing first; then record Bilaad's diesel money as funds held (not income) and each purchase as a Life Camp payment request against it (needs accounting design — payment requests post an APCL expense today).
- **Next:** Codex screens (Requisitions page, Material Receiving link, standards fields, notification link).
### Production variance exceptions (MD 2026-11-19)
- **MD:** warn whenever production parameters fall below or over budget; the site manager must explain; MD and ICO comment and ask questions; each requisition compared to budget. Life Camp 17–18 Nov were test production (MD) — they will be the first exceptions, explained as such (Clause 7 record).
- **Decisions:** checked per site per day against `site_block_standards` — cement (blocks per bag) and diesel (L per 1,000 blocks) in both directions outside the site tolerance (default 5%, MD-editable); breakage (production + stacking damage) only when over the site's breakage budget (default 1%, Award 3a). Dust is not checked daily (it is calculated); the Friday stock count checks it. Kado needs its blocks-per-bag and diesel standards set by the MD before cement/diesel checks apply there.
- **Database — DONE, inert** (`20261119065817_production_variance_exceptions_and_requisition_budget`): `production_exceptions` + `_comments`; triggers on production_log and damage_log; `respond_production_exception(id, explain|comment|ask|close, text)`; notifications to the site's assigned users, MD and ICO at each step; `backfill_production_exceptions(from)`; `client_requisition_budget(req)` (budget, requested, received, budget for blocks made, used, variance). Flag `production_variance_checks` OFF until the screens ship; then switch on and backfill from 10 Nov.
- **Next:** Codex b6 (exceptions screens, dashboard cards, requisition-vs-budget table, site tolerance settings) after b5.

### Budget warnings live (2026-11-19)
- **Switched ON** 19 Nov after PR #147; backfilled from 10 Nov: 16 lines (Kado 10, Life Camp 6). Kado standards set: 40 / 43 blocks per bag; diesel 20 L per 1,000 (Kado's own figure from site reports — larger generator than Life Camp). Life Camp diesel stays 20 provisionally (matches requisition 1); its own figure to be proposed after the first full week (review scheduled 26 Nov). Life Camp 17–18 Nov = test production (MD).
- **One warning per site per day (MD, `20261119083947_production_warnings_one_per_site_day`):** lines stay per parameter; one notification per site-day listing every line out; explain / ask / close act on the whole day; a line added later the same day sends one more note. Screens to group by day next (Codex b7).
- **Duplicate-deduction check 19 Nov:** clean — one movement per material per entry since the switch; dust = blocks × standard.

### Site scorecard — step B (MD 2026-11-19)
- **Database — DONE** (`20261119165008_site_delivery_prices_and_material_costing`, `20261119165101_site_daily_scorecard`): price per unit on deliveries (`material_receipts.unit_cost`, `record_material_receipt(..., p_unit_cost)`); `inventory_items.unit_cost` is a running weighted average (replaced by the new price when stock is zero or negative); production consumption is costed at it; Bilaad (client) materials never priced; flag `site_delivery_price_required` (Kado price compulsory) OFF until the price field ships. Kado opening prices from Umar's 18 Nov report (MD): cement ₦11,600/bag, dust ₦17,000/t, diesel ₦1,970/L; Kado consumption 10–18 Nov costed at ₦2,863,452 = ~₦736 per block vs ₦791.29 budget (`production_sites.material_cost_budget_per_block`). `site_daily_scorecard(site, date)` returns quantities, yields and costs vs budget, labour from the roster, and the day's warning lines.
- **Data fix 19 Nov:** all six Kado production entries had the day's dust tonnes typed into "Chippings (kg)" (e.g. 21.9 on 18 Nov). Cleared (no stock effect — Kado has no 3/8 item); Umar is still working dust out by hand. The 3/8 box comes off the form for sites with standards.
- **Gaps for the scorecard:** no Kado roster has ever been recorded, so labour is blank until Umar records the daily roster; only one Kado delivery is recorded, so Kado stock is negative.
- **Weekly review:** Kado and Life Camp diesel/cement standards reviewed 26 Nov (scheduled).
- **Umar's Kado explanations (19 Nov):** MD asked questions back on 11 Nov (2.49% breakage) and 16–17 Nov (material box shifted three times — cause, fix, maintenance record; cement +10.5% on 17 Nov). 10 and 12 Nov await close.

### Deliveries linked to payment requests + two fixes (MD 2026-11-19)
- **Database — DONE** (`20261119190922_delivery_payment_request_link_and_small_fixes`):
  - `material_receipts.payment_request_id`; `record_material_receipt(..., p_unit_cost, p_payment_request_id uuid default null)` (13 args; old 12-arg version dropped). Optional link, APCL items only, same site, request status `md_approved` / `funded` / `disbursed`, category with `closure_mechanism = 'stock_movements'`; Production Fuel ⇔ diesel, Raw Materials ⇔ not diesel. The 'in' stock movement carries the same `payment_request_id`.
  - A `disbursed` request is **closed by the delivery** (audit row "Closed by delivery RCPT-…"). A request linked while still approved/funded closes the moment it is marked disbursed (`trg_zz_pr_close_when_delivered`, runs after the expense trigger so the expense is still created).
  - One delivery closes a paid request, so a request covering several trucks closes on the first linked truck — the later trucks are recorded without a link. Revisit if this bites.
  - Staff set to `terminated` or `suspended` have their attendance PIN switched off (`trg_zz_staff_pin_off_when_inactive`).
  - `advance_salary_advance`: reject / cancel now set `outstanding_balance = 0` (existing rejected rows left as they are, per MD).
- **Tested (rolled back):** paid request closes with audit; approved request closes on payment and still gets its expense; wrong material, wrong category, other site, pending/closed request and client item all refused; unlinked deliveries unchanged; suspend switches PIN off; rejected advance balance 0.
- **Picker lookup** (`20261119191152_site_open_material_requests`): site staff can only read payment requests they raised, so `site_open_material_requests(site)` returns the site's approved/funded/paid Production Fuel and Raw Materials requests (whoever raised them) for the picker. Same roles as recording deliveries plus md/ico/accountant; site access via `can_see_site`.
- **Note (19 Nov):** Kado has only one payment request ever (a draft diesel request by Umar), so Kado materials are currently bought outside payment requests. The link only helps once purchases go through payment requests.
- **Frontend:** b9 — "Paid by payment request" picker on Material Receiving; linked deliveries shown on the payment request.

### Payment request clean-up and staff tasks (MD 2026-11-19)
- **Data, 19 Nov:** MD confirmed every approved request was paid. 52 `md_approved` requests (₦8,301,800, raised 9 Jul–7 Aug by Auwalu 23, Emmanuel 7, Abubakar 22) set to `disbursed`, `transaction_date` = approval date, so their auto-created expenses fall in July (7, ₦2.49m) and August (45, ₦5.81m); audit note "Historical clean-up: MD confirmed on 19 Nov 2026…"; no notifications sent. APC-PR-00051 and APC-PR-00088 have no category. Bank statements in the app end 18 May, so payment could not be checked against the bank; APC-PR-00064 (₦3.42m, 300 bags cement) matches 300 bags received 25 Jul.
- **Gap:** no payment request has been raised since early September — Sept–Nov spending (beyond payroll and roster) is not in the app. MD: Kayode backfills it.
- **Database — DONE** (`20261119200301_staff_tasks_and_payment_role_grants`, `20261119200418_backfill_payment_request_with_site`):
  - `advance_payment_request` and `backfill_payment_request` now honour granted roles (`has_any_role`, i.e. `user_role_grants`) instead of only `user_profiles.role`. Kayode (ico) holds accountant (to 31 Dec 2026) and hr_officer (to 11 Feb 2027) grants, so he can fund, disburse, close and override-close. MD accepted that he closes entries he backfills.
  - Backfill allowed for ico and accountant too. `backfill_payment_request_at_site(p_site_id, …same args…)` puts backfilled spending (and its expense) on the right site; plain backfill still defaults to Dutse.
  - `staff_tasks` + `staff_task_events` (read: assignee or MD; writes only through functions). Kinds: `manual` (checklist; assignee ticks; all ticked → `submitted`; MD confirms or returns) and `pr_closure` (list of payment requests; finishes itself when all are closed — trigger `trg_zz_staff_task_pr_closed`).
  - Functions: `create_staff_task` (MD), `list_staff_tasks(p_include_closed)`, `tick_staff_task_item`, `submit_staff_task`, `review_staff_task(confirm|return|cancel)`, `comment_staff_task`.
  - `run_staff_task_reminders()` via pg_cron `staff-task-reminders-daily` at 07:00 UTC (08:00 Lagos): one notification per open task per day to the assignee with progress; overdue → daily copy to MD; submitted → MD reminded to confirm.
- **Kayode's tasks (created 19 Nov, due 4 Dec):** "Receipts for 95 paid payment requests (₦11,869,800)" (pr_closure) and "Backfill September–November 2026 spending" (checklist Sep / Oct / Nov).
- **Frontend:** b10 — My Tasks on the profile, banner on every page, MD task page, payment request screens honouring granted roles, site on backfill.

### Every site day accounted for (MD 2026-11-19)
- **Problem:** a day without production was a blank — no way to tell a rest day from a breakdown or a forgotten entry. Kado 13–15 Nov had nothing; no Kado or Life Camp roster ever; attendance not site-based. Idle-day wages fell out of cost per block.
- **Database — DONE** (`20261119205758_site_day_status_and_daily_checks`, `20261119205826_site_day_status_breakdown_join_fix`):
  - `production_sites.day_status_from` (Kado 10 Nov, Life Camp 17 Nov, Dutse null while on hold).
  - `site_day_status` (one per site per day): reason `rest_day | breakdown | no_materials | no_diesel_power | rain | client_hold | other` (other needs a note), `staff_worked` + `work_done` (`stacking, offloading, maintenance, cleaning, other`) + note. Late-entry rules apply (`fn_entry_date` knows it). Writes only via `record_site_day_status(site, date, reason, note, staff_worked, work_done[], work_note, late_reason)` / `clear_site_day_status(site, date)`; roles md / production_manager / assistant_production_manager; site access enforced.
  - Breakdown opens a downtime record for the site machine at 07:00 that day, or joins an open one that started on or before the day.
  - Cannot mark a day that has production; production cannot be recorded on a marked day (`DAY_MARKED:` error) — remove the status first.
  - `site_daily_scorecard` now returns `day_status` and `idle_labour`. New `site_day_overview(site, from, to)` (≤ 3 months): per day blocks, status, roster, labour and material cost, `missing_record`, `missing_roster`; totals incl. idle labour and cost per block with and without idle days.
  - `run_site_day_checks()` via pg_cron `site-day-checks-daily` 05:05 UTC (06:05 Lagos): for yesterday, "no production and no day status" and/or "no labour roster" (when blocks were made or staff worked) → one notification to the site's users and the MD (`related_table = 'site_day_status'`, `related_id` = site).
- **Open:** Umar to fill Kado 13–15 Nov; no Kado/Life Camp roster yet, so the roster warning fires daily until rosters are recorded.
- **Fix 20 Nov** (`20261120042128_site_day_overview_null_cost_per_block`): cost per block is null (shown as —), not ₦0, when no material cost or labour is recorded (Life Camp: client materials, no roster).
- **Frontend:** b11 — DONE (PR #157, live 20 Nov).

### Granted-role expiry warnings and one-step extend (MD 2026-11-20)
- **Why:** Kayode's accountant grant (needed for the receipts/backfill tasks) and Abubakar's assistant production manager grant (needed to record Life Camp production, deliveries and day status) both end 31 Dec 2026; Kayode's HR grant ends 11 Feb 2027. Nothing warned anyone, and changing an end date meant revoke + re-grant.
- **Database — DONE** (`20261120044500_role_grant_expiry_warnings_and_extend`, `20261120044510_extend_role_grant_keep_old_expiry`):
  - `role_grant_events` (extended / warned_14 / warned_3 / ended_notice; one warning of each kind per end date).
  - `extend_role_grant(grant_id, new_expires_at, note)` — MD only; active grants only; new date must be later; notifies the person.
  - `run_role_grant_expiry_warnings()` via pg_cron `role-grant-expiry-warnings-daily` 07:10 UTC (08:10 Lagos): at ≤14 days and again at ≤3 days, notifies the person and the MD; when a grant ends (within the last 7 days), an "access has ended" notice. `related_table = 'user_role_grants'`.
  - `fn_role_label(role)` for friendly names.
- **Frontend:** b12 — Extend on User Management grants, days-left display, "My access" on My Profile, bell routing.

### Weekly stock count (MD 2026-11-20) — first input for the weekly KPI
- **Why:** the weekly KPI (Claude Doc "Site Manager Daily Scorecard and Weekly KPI") needs material variance (physical count vs app) and accepted blocks; neither existed (no count screen; zero handovers recorded at any site). KPI build deferred until two Fridays of counts and handovers exist. MD to tell Umar and Abubakar to record handovers.
- **Data fixes 20 Nov:**
  - Kado dust deliveries entered 19 Nov evening as 30,440,000 kg (16 Nov) and 28,760,000 kg (18 Nov) — tonnes typed as kg (₦1.0bn at ₦17/kg). Voided and re-entered by the MD account as 30,440 kg and 28,760 kg with notes; reversal movements re-dated to the delivery dates. Kado dust book stock −49.8 t (only these two deliveries recorded vs ~109 t used).
  - Old test receipt "TEST 7B1" (cement, dated 30 Dec 2026, voided 22 Oct): reversal re-dated to 30 Dec so balances between 22 Oct and 30 Dec are right.
- **Database — DONE** (`20261120051319_stock_counts_weekly_and_receipt_limits`, `20261120051410_void_receipt_reversal_on_receipt_date`):
  - `record_material_receipt` rejects > 100 t (kg items), > 40,000 L, > 3,000 bags in one delivery.
  - `void_material_receipt` dates the reversal on the delivery date (today if that date is locked by a count).
  - `stock_counts` (one live per site per day; `is_opening`; submitted → approved | rejected) + `stock_count_lines` (counted, book, variance qty/%, value at weighted cost for APCL items, over-tolerance vs `production_sites.variance_tolerance_pct`). Late-entry rules on `count_date`.
  - `fn_stock_as_of(item, date)` = book stock at end of a day. `stock_count_sheet(site)` (ico/md; blind — no book figures). `submit_stock_count(site, date, lines jsonb [{item_id, counted_qty, note}], notes, is_opening, late_reason)` (ico/md; every item at the site required; MD notified with a variance summary). `review_stock_count(id, approve|reject, note)` (MD): approval needs the day's production or day status; recomputes against book stock and posts adjustments (`COUNT-xxxxxxxx`, dated the count day; supplier/issued_to 'Stock count'); notifies site users and counter.
  - Lock: after an approved count, stock movements dated on or before the count date for that site's items are refused (`STOCK_LOCKED:`), except the count's own postings.
  - `run_stock_count_reminders()` via pg_cron `stock-count-reminders-daily` 07:20 UTC (08:20 Lagos): Friday → ICO reminder for sites not yet counted this week; Saturday → MD + ICO notice for any site not counted this week.
- **Frontend:** b13.

### Clock warning fix and delivery guidance (MD 2026-11-21)
- **False clock banner:** "Your phone's date/time looks wrong" compared `session.expires_at` with device time + `expires_in`. auth-js computes `expires_at` from the device clock at sign-in and keeps `expires_in` fixed on a restored session, so the check can never detect a wrong clock and fires whenever the app is reopened more than 5 minutes after sign-in. Seen on correct phones and a correct PC.
- **Database — DONE** (`20261121020853_server_time_for_clock_check`): `server_time()` (authenticated) so the app compares the device clock with the server's.
- **Guides updated 21 Nov:** "Recording a delivery, box by box" added to the Life Camp (Abubakar) and Kado (Umar) app guides — Supplier/Source = the company on the waybill (Life Camp: the quarry/depot/seller Bilaad bought from; Kado: the supplier APCL paid).
- **Open:** Requisition 1 is not in the app (no client requisitions recorded), so Life Camp deliveries cannot be linked to it. Abubakar to enter it, MD approve, mark sent.
- **Frontend:** b15 — server-based clock check; delivery box hints and source suggestions.
### REQ-LIFECAMP-BIL-001 in the app; material position (MD 2026-11-21)
- **Email of 20 Nov to Bilaad** (contract BR/PMO/BALI GROVE/APCL/2026/001): 11,994 nine-inch + 4,255 six-inch = 16,249 blocks; 403 bags cement (BUA or Mangal only); 8 trips stone dust + 5 trips 3/8 granite on 24-hour call-off; cash ₦725,909.44 site operating allocation + ₦658,000 for 329 L production diesel at ₦2,000/L = ₦1,383,909.44. Delivery logistics to follow separately.
- **Data 21 Nov:** Life Camp `site_block_standards.chippings_kg_per_block` set to 8.8 kg (9") and 7.7 kg (6") — the 23/20 kg aggregate split 8:5 like the trips (MD: "use the split"). REQ-LIFECAMP-BIL-001 created by the MD account (submit → approve → mark sent on 21 Nov; note records the 20 Nov email): cement 403 bags, dust 224,878 kg, 3/8 139,694 kg, diesel 329 L — same cement and diesel as the email. Abubakar's 20 Nov dust (29,530 kg) and cement (12 bags) receipts linked to it; 19 Nov diesel (30 L, before the email) left unlinked.
- **Interim Excel log** (made in another chat): duplicates the app (manual usage, trips as a unit) — use only until the app view ships, then stop.
- **Database — DONE** (`20261121025244_client_requisition_material_position`): `client_requisition_material_position(site)` — per material across the site's sent/client-approved/closed requisitions: requested, received, rejected, deliveries, outstanding, over-supplied, client-owned receipts not linked to a requisition, used in production since `covers_from`, on site now.
- **Position 21 Nov (Life Camp):** cement 12 of 403 received, 66 used, −54 on site; dust 29.5 of 224.9 t received, 43.2 t used, −13.7 t on site; 3/8 none; diesel 30 L received unlinked, 30 L used. The 17–18 Nov test production used Bilaad material that was never recorded as received — opening stock count resets the balance.
- **Not in the app yet:** Bilaad's cash (operating allocation and diesel fund), what it was spent on and the balance — next build (client funds ledger).
- **Frontend:** b14 (combined: share menu, clock fix, delivery hints, material position card).

### Site crews paid daily (MD 2026-11-21)
- **MD:** Kado and Life Camp crews are temporary (no permanent workers yet) and paid every day by one bank transfer per site; Life Camp ₦8,000/day, Kado daily (₦6,000/day from Umar's reports). May move to weekly once settled.
- **Database — DONE** (`20261121045958_site_daily_wages`):
  - `production_sites.labour_pay_mode` ('weekly' | 'daily'); Kado and Life Camp 'daily', Dutse 'weekly'.
  - `labour_roles.site_id`; new roles "Site crew — Kado" ₦6,000/day and "Site crew — Life Camp" ₦8,000/day. Trigger `trg_roster_entry_site_role`: an entry's job must belong to the roster's site; client sites must use their own site jobs.
  - `daily_roster` + paid_at, paid_amount, paid_to, payment_reference, paid_by_name, paid_from_account_id.
  - `pay_daily_roster(roster, amount, paid_to, reference, bank_account, note)` — md/accountant; daily-pay sites only; amount must equal the roster total; accountant needs MD approval first (MD paying approves); sets payment_status 'paid' (so it can never join a weekly payroll — existing `fn_payroll_link_guard`); notifies the site.
  - `daily_wages_due()` — md/accountant/ico: unpaid rosters at daily-pay sites.
  - Labour expense is still created from the roster when it is recorded (`sync_expense_from_roster`); no payment request for daily wages.
- **Later:** Life Camp wages draw on Bilaad's operating allocation (client funds ledger); a signed pay sheet photo when the transfer goes to one person who pays the crew.
- **Guard 21 Nov** (`20261121054815_daily_wages_paid_only_via_payment`): at daily-pay sites a roster becomes 'paid' only through `pay_daily_roster` (trigger `trg_daily_roster_paid_guard`); direct updates by site managers/HR/ICO are refused.
- **Frontend:** b15 — PR #168.

### Site attendance: face recognition on the site manager's phone (MD 2026-11-21)
- **MD:** proof the crew were present is needed because the single daily transfer goes to one person. Not all labourers have smartphones, so the crew register runs on the site manager's phone, with face recognition (no daily photos) and a location stamp. Site managers no longer report at Dutse (kiosk there, PIN only, last punch 10 Nov), so they clock themselves in on their own phones with a location stamp. Claude flagged: geotag proves the phone, not the person; face data is sensitive personal data under the NDPA 2023 (consent recorded at enrolment); no liveness check is perfect.
- **Database — DONE** (`20261121052821_site_attendance_face_and_geo`, `20261121052909_site_manager_clock_enum_fix`):
  - Site location: `production_sites.geo_lat/geo_lng/geo_radius_m (300)/geo_status (unset|pending|approved)`; `propose_site_location(site, lat, lng, accuracy ≤ 50 m)` by site manager (MD's own = approved), `approve_site_location(site, approve, radius)` MD. `fn_site_geo_check` (approved location, accuracy ≤ 150 m, inside radius) used by every clock-in.
  - Storage bucket `site-attendance` (private; folder = site id) for enrolment photos and manual check-in photos only.
  - `face_match_settings` (model 'human-faceres': min cosine similarity 0.6, min liveness 0.5, replay ≥ 0.9995 — tune here). `fn_vec_cosine`.
  - `labour_face_profiles` (one per worker: descriptor, enrolment photo, consent, witness). `enroll_worker_face(labour, site, descriptor, model, photo_path, consent)` — refuses a face already registered under another name.
  - `crew_check_ins` (one per worker per day; face or manual). `crew_check_in(site, descriptor, model, liveness, lat, lng, accuracy, device)` — matching on the server; refuses low liveness, off-site, identical replayed capture (30 days), unknown face. `crew_check_in_manual(...)` needs a reason ≥ 10 chars and a photo; notifies the MD. `site_crew_register(site, date)` — check-ins and roster workers not checked in. Check-in descriptors cleared after 30 days (cron `purge-check-in-descriptors`).
  - `pay_daily_roster` now refuses until every worker on the roster has checked in that day.
  - `attendance_punches` + lat/lng/accuracy_m/distance_m/site_id; enum value `geo_mobile`. `site_manager_clock(IN|OUT, lat, lng, accuracy, device)` for users with a staff record and an assigned site; feeds the normal attendance reconciliation.
- **Next:** site managers set each site's location from the site; MD approves. Frontend b16 (after b15).
- **21 Nov** (`20261121055443_daily_wages_checkin_rule_after_site_setup`): the "everyone on the roster checked in" rule in `pay_daily_roster` applies only once the site's location is approved, so daily wages are not blocked before the attendance screens (b16) are in use.

### Face matching calibrated (21 Nov, first field use)
- **Field:** Kado location set and approved by the MD at 15:31 (9.0870731, 7.4261653). First worker (Ransom Osang) registered; the next two were refused as "already registered as Ransom Osang".
- **Cause:** faceres embeddings are 1,024 non-negative values; cosine between different people is high. Emulated-phone test (Playwright Chromium as Pixel 5, fake camera from StyleGAN synthetic faces, fake GPS, the app's own siteFace.js and Human 3.3.6 models from the npm package): different people 0.28–0.73, same person on another "day" ~0.97 (Euclid 2.6–3.5 vs 9.2–14.4). Human's own similarity (order 2, ×25, 0.2–0.8) also lets impostors through at its 0.5 default (max 0.565).
- **Fix** (`20261121150228_face_match_threshold_and_margin`): min_similarity 0.6 → 0.85; `min_margin` 0.03 — refuse to guess when two registered workers are both ≥ threshold and within the margin; scores shown in refusal messages; `labour_face_profiles.nearest_other_similarity` kept for tuning. Tested: look-alike (0.82) registers, same face under a new name refused, same person matched 0.997, stranger refused (0.69), halfway face refused as too close to call.
- **Watch:** live check — a video of a still picture scored real/live ≈ 0.55 / 0.98, so min_liveness 0.5 would not stop a photo held to the camera. Compare with the first real check-ins and raise it.

### Simpler budget warnings (MD 2026-11-23)
- **Why:** site managers and the ICO could not follow the warnings (percentages, rates per 1,000 blocks); some made no sense (diesel *under* budget). LC had 14 open, Kado 13 explained awaiting the MD.
- **Rules** (`20261123132351_simpler_budget_warnings`, wording fixes `…132720`, `…132834`):
  - Diesel warns only when **over**; breakage only when **over** the allowance (whole blocks, 1% of blocks made, rounded down).
  - Cement over = **cost** warning; cement more than 10% under (`production_sites.cement_under_tolerance_pct`) = **quality** warning ("check the blocks are strong").
  - Small differences ignored: under 2 bags, 3 L or 5 blocks (`warn_min_cement_bags`, `warn_min_diesel_l`, `warn_min_breakage_blocks`, per site).
  - Plain-words `production_exceptions.message` in units, e.g. "Cement: used 14 bags for 480 blocks. Allowed 12. 2 bags too many." APCL materials add ₦ (`value_naira`, from the site's inventory unit cost); client materials say "The client's material — they can charge for it." (`client_owned`). Also `kind` (cost | quality) and `difference`.
  - Notification title "Please explain: <site>, <DD Mon>", body = the messages + "Tap to explain."
  - Lines that stop qualifying resolve from `open` **or** `explained`, with the system note "No longer flagged under the simpler warning rules of 23 Nov." (rule-change re-check) or "Back within budget after a correction."
- **New RPC:** `close_explained_exceptions(p_site_id default null, p_note default null)` — MD/ICO bulk close of explained lines, adds a 'closed' comment each.
- **Re-check of every client-site production day since 1 Nov (quiet, no notifications):** LC 14 open → 6 (cement 17, 18, 22 Nov; breakage 18, 20, 21 Nov); Kado 13 explained → 7 (diesel 10, 11, 16, 19 Nov; breakage 11, 16, 20 Nov).
- **Tested (rolled back):** cement 20% under → quality warning + 3 notifications; corrected to 13 bags → cost warning; corrected to 10 → resolved with the correction note; MD bulk close of Kado → 7 closed with comments; site manager refused.
- **UI:** b17 — one card per site-day from `message`, Cost/Quality badge, tap-to-pick reasons, "I recorded it wrong" → Production page for that day, MD "Close all explained". The old `fn_upsert_production_exception` is no longer called (left in place).

### Face check paused: the phone's engine computed wrong face patterns (23 Nov)
- **Field:** two more different workers were refused as "matches Ransom Osang" (0.91, 0.92).
- **Stronger models tried** (insightface mobilenet-emore / efficientnet-b0 / ghostnet, mobilefacenet from the Human repos): none better than faceres with Human's preprocessing; faceres stays.
- **DB** (`20261123151532_face_engine_self_check_and_pause`, `20261123152044_face_pattern_plausibility_check`):
  - Model `human-faceres` retired → enrol/face check-in refused with "Face check is paused until the app updates… Use 'Check in without face'". Manual check-in unchanged. Ransom's pattern switched off (`active = false`, kept).
  - New model key `human-faceres-v2`; `face_engine_checks` table + `log_face_engine(site, model, backend, score, device_id, user_agent)` → passed when score ≥ `face_match_settings.engine_min_check` (0.98). Enrol and face check-in need a passing engine check by the same user in the last 12 h.
  - `fn_face_pattern_check`: refuses a pattern unless it is 1,024 long, has ≥ 380 components ≥ 0.02 and a top value ≤ 4.0.
  - Tested (rolled back): old model refused; v2 without a check refused; failed check (0.42) refused; passed check → enrol + check-in matched; Ransom-like pattern refused at enrol and check-in.
- **App (b18):** face engine runs on WebAssembly only; self-test on load runs faceres on the fixed input in `public/face-selftest.json` and logs the cosine via `log_face_engine`; sends model `human-faceres-v2`. Everyone re-registers after b18.

### b18 app update — WebAssembly face self-test (23 Nov)
- Face engine now uses WebAssembly only with the pinned TFJS 4.22.0 WASM path; after warmup it runs and caches the fixed-input faceres self-test. Each camera start logs the result before requesting camera access, including failing checks. Failed local/server checks block capture; logging failures show a network retry message.
- Enrolment and check-in send `human-faceres-v2`. Both capture paths reject implausible patterns and stop after six dropped frames with guidance to check in without face. MD can expand the latest 20 engine checks with Lagos time and a short phone label.
- No SQL or migration changes. Live engine-check columns verified by catalog SELECT. Automated tests cover the engine, logging, failure gates, capture cutoff, model payloads and MD visibility; physical-phone/preview testing remains for MD review before merge.

### Missed check-ins, Kado diesel yardsticks, generator times (MD 2026-11-25)
- **Missed check-ins** (`20261125050906_md_record_missed_check_ins`): `record_missed_check_ins(p_roster_id, p_reason)` — MD only, past unpaid roster within 7 days, reason ≥ 10 chars; inserts check-ins with method `md_backfill` ("Entered by MD: …") for everyone on the roster without one, so `pay_daily_roster` can pass. Used for Kado 23 Nov (7 workers, face check paused that day).
- **LC duplicate cement voided** 25 Nov: RCPT-e1b62c61 (12 bags, 20 Nov, entered again 22 Nov). LC cement book stock now −49 bags → fixed when the opening count is approved.
- **Kado diesel — two yardsticks** (`…052106_kado_diesel_daily_allowance`, `…052547_kado_diesel_two_yardsticks`): MD: 30 L per 8-hour day AND by output — 30 L should make 2,500–3,000 blocks → 12 L per 1,000 blocks (2,500 low end). `production_sites.diesel_l_per_day` (Kado 30); Kado `site_block_standards.diesel_l_per_1000` 20 → 12. Allowed diesel = lower of the two. Wording: "At 12 L per 1,000 blocks that output needs X L. Y L too much — too few blocks for the diesel used." or "Daily allowance 30 L…". Re-check: 9 Kado diesel days flagged (≈ ₦197,000); 6 previously explained kept 'explained' with a "Re-flagged" note; 12, 17, 18 Nov open.
- **Generator times** (`…053940_site_generator_days`): table `site_generator_days` (one per site-day: on/off time, minutes off during the day, optional hour-meter start/end, `running_hours` generated), late-entry rule applies. `record_generator_day(...)` (site manager / MD) recomputes warnings; `site_generator_day(site, date)` returns litres/hour, blocks/hour, blocks/litre with targets (Kado: 3.75 L/h, 313 blocks/h, 83 blocks/L from `target_blocks_per_day` 2,500, `diesel_l_per_day` 30, `production_hours` 8). Diesel warnings append "N blocks per litre (target 83)" and the generator figures, or "Generator on/off times not recorded." `run_site_day_checks` adds "no generator on/off times recorded" for production days. Hour meter: MD to confirm whether Kado's generator has a working one (reminder set); meter readings optional until then.
- **UI (b19):** generator entry on Production, three measures on the daily report, MD "Record missed check-ins" on Wages to pay, "Entered by MD" label on the register.

### ICO follows up every follow-up (MD 2026-11-25)
- **Rule (MD):** "On all cases of follow ups notify the ICO and add it as a task for him to follow up and report."
- **DB** (`20261125113516_ico_follow_up_tasks`): one standing ICO task **"Follow up and report"** (manual, due rolls to today + 2 on each new item). `fn_ico_follow_up_add(key, label, …)` appends a checklist item and notifies the ICO; `fn_ico_follow_up_tick(key, note)` ticks it. `add_ico_follow_up(label)` — MD/ICO add any follow-up. Triggers: a `question` comment on a budget warning adds item `pe:<id>`; an `explanation` on that site-day, or the warning closing / clearing, ticks it. The ICO submits the task with a report; the MD confirms.
- **Loaded 25 Nov (15 items):** Kado questions (24 Nov cement strength; 11/16/20 Nov breakage with zero breakage 23–24 Nov, breakdown times 18–21 Nov, open maintenance entry since 21 Nov); Kado 12 Nov diesel to explain; Life Camp 6 open warnings (17, 18 cement; 18, 20, 21, 24 breakage); Kado 13/14/15/22 Nov unrecorded; Kado face re-registration; generator times daily at both sites; LC wage payment-request categories (APC-PR-00164/165/166/168). One summary alert to the ICO.
- **Warnings reviewed 25 Nov:** Kado diesel closed for 10, 11, 16, 19, 23, 24 Nov ("Diesel cost of low output. Target is 2,500 blocks a day on 30 L."); 12 Nov sent to Umar; 17/18 Nov explained by Umar (awaiting review). Kado breakage 11/16/20 and 24 Nov cement sent back as questions (only those lines; closed diesel lines stay closed).

### Client funds ledger (Bilaad) and handover transport (MD 2026-11-25)
- migration 20261125211636: client_short_name, block_handovers.waybill_no, truck-assigned loaders in handover_transport_options;
- b20.1: short names in fund labels, truck fills driver and loaders, waybill number on handovers, with a duplicate warning.
- **Correction:** ₦725,909.44 (site operating allocation) and ₦658,000 (329 L diesel at ₦2,000/L) are what APCL **asked** Bilaad for in REQ-LIFECAMP-BIL-001 (emailed 20 Nov; still "sent", not approved). No Bilaad cash recorded as received.
- **DB** (`20261125201937_client_funds_and_handover_transport`):
  - `client_fund_entries` (site, fund operating|diesel, kind asked|approved|received|adjustment, date, amount, bank account, reference, proof, voided). Seeded with the two "asked" lines. `record_client_fund(...)` MD/accountant (adjustment MD only, received needs a reference); `void_client_fund_entry` MD.
  - `payment_requests.client_fund` (operating|diesel|null); `set_payment_request_client_fund(pr, fund)` MD/accountant/ICO, client sites only. Spent = disbursed tagged PRs; pending = draft/ico_approved tagged PRs.
  - `client_fund_summary(site)` → per fund asked/approved/received/adjustments/spent/pending/balance/client_owes + untagged disbursed spending at the site; `client_fund_statement(site, fund)`.
  - Handovers: `block_handovers` + `vehicle_id` / `vehicle_plate` (typed, non-fleet), `driver_staff_id` / `driver_name`, `loader_ids uuid[]` (validated against labour_pool); `handover_transport_options(site, date)` → active trucks, drivers, that day's roster/checked-in crew.
- **Addendum No. 2 (12 Oct 2026, read 25 Nov):** materials and running costs (₦135,291,443) are Bilaad's — cement, quarry dust, dust haulage, production and delivery diesel, site operating costs ₦124,278.46/day (**includes the daily labour**, MD), loading/offloading ₦10 per gross block, driver ₦150,000/month. APCL's ₦241 per accepted block service fee is separate and clear of costs. REQ-001's ₦725,909.44 = 5.84 days of site opex for 16,249 blocks.
- **Tagged 25 Nov (MD):** Life Camp wages, plumbing → Bilaad operating; diesel → Bilaad diesel (00161, 00162, 00164, 00165, 00166, 00168 operating; 00167, 00169 diesel). Solar security light 00163 is APCL's (equipment). Disbursed: Bilaad owes ₦171,400; drafts add ₦177,900.
- **Default fund** (`20261125205413_client_fund_default_for_service_fee_sites`): new payment requests at a service-fee site get `client_fund` automatically — diesel/fuel → diesel; machine/truck maintenance, trading purchases and equipment (solar, machine, mould, generator purchase/repair) → APCL (null); everything else → operating. A manual choice is never overwritten; an automatic value follows edits to site, category or purpose.
- **Drafts:** 22 payment requests in draft (Abubakar 15, Umar 4, Auwalu 3 incl. APC-PR-00030 ₦6.69m cement; Auwalu's login is inactive). Each requester notified 25 Nov; ICO follow-up items added.
- **UI:** b20.

### Client-site batches made automatically (MD 2026-11-26)
- b21: handover form shows ready-to-hand-over count and next ready date, asks for a reason above it; Batches page tags Auto batches and blocks manual client-site batches.
- **Why:** the curing system already existed (Batches page, `products.min_cure_days` = 14 for 9" and 4" 3-hole, "Mark Cured", `v_site_yard` = batched − breakage after batching − handed over) but Kado and Life Camp never recorded a batch, so Kado's yard read −1,200 after the 25 Nov handovers. MD: "Blocks should automatically be batched after that day's production has been stacked."
- **DB** (`20261126032135_site_auto_batches_from_production`):
  - `batches.auto_from_production`; `fn_site_auto_batch(site, date, block_type)` keeps one batch per client-site production day: qty = blocks made − production and stacking breakage that day, `date_cured` = production date (Dutse practice), product set from the block type, numbering continues APC-BATCH-NNN, all that day's production entries linked.
  - Triggers on `production_log` and `damage_log` (production/stacking) refresh it on every insert, correction or delete; stacking breakage entered the next day lowers the batch. Deleting the production entry removes the batch.
  - `fn_site_batch_auto_only`: manual insert, quantity/date/type edits and deletes of client-site batches are refused ("correct the production entry instead"); Mark Cured and notes still work. Dutse batches unchanged.
  - Backfill: Kado 11 batches / 7,737 blocks (yard now 6,537), Life Camp 7 / 4,137. Tested with a rolled-back block (stacking +10 → −10, edit, delete, production +5, manual insert/edit/delete refused, mark cured allowed).
- **No "stacking done" step exists**, so the batch is made with the production entry and its count drops when stacking breakage is entered; harmless because nothing can leave before 14 days.
- **14-day handover check** (`20261126032702_handover_cure_check`):
  - `site_cured_stock(site, block_type, date, exclude_id)` → available = batches dated on or before date − `min_cure_days` − breakage after batching − handovers up to that date; plus `next_ready_on` / `next_ready_qty`. Client sites only.
  - `block_handovers.under_cure_qty`, `early_reason`. Trigger refuses a handover above the available count unless `early_reason` is given ("Only N blocks of X here are 14 days old (made on or before D). M of these Q would be younger. Give a reason for handing over early."), stores the under-cured count, and adds an ICO follow-up item.
  - Backfill: Kado 25 Nov — 1,057 blocks were 14 days old after breakage, 1,200 went out, so the third 400 had 143 under-cured (ICO follow-up raised). Kado available 26 Nov: 670; next 314 ready 30 Nov. Life Camp: first 683 ready 1 Dec.
  - Until b21 ships, the handover form has no reason box, so above the available count the save stops with the message.
- **Next:** b21 (handover form shows available/next-ready and a reason box; Batches page hides "create" for client sites and tags auto batches); breakage types (production / stacking / loading / offloading) judged separately.

### Breakage judged by type (MD 2026-11-26)
- MD: production breakage can be recycled straight away; stacking happens the day after production; loading and offloading are separate. Each type has its own effect and points to a different cause. Allowances agreed: production 2%, stacking 1% (of blocks made), loading 0.5%, offloading 0.5% (of blocks loaded).
- **DB** (`20261126035706_breakage_by_type`):
  - `production_sites.production_breakage_pct` / `stacking_breakage_pct` / `loading_breakage_pct` / `offloading_breakage_pct` (defaults 2 / 1 / 0.5 / 0.5). `breakage_budget_pct` no longer used by warnings; the site scorecard uses production + stacking.
  - Warning lines: `breakage` (now production only, keeps its history), new `stacking_breakage`, `loading_breakage`, `offloading_breakage`. Messages name the type and the likely cause (machine/mix/operator — recyclable; handling/pallets/ground; loaders/truck packing; offloading/client's ground).
  - `block_handovers.broken_loading`, `broken_offloading` → synced to `damage_log` (stages `loading` / `delivery`, `handover_id`, cascade). Base for both = blocks handed over + broken loading + broken offloading that day. Handover breakage leaves the yard (`v_site_yard`) and uses cured stock (`site_cured_stock`, the curing check counts quantity + breakage).
  - Late check skips handover-linked damage rows (the handover carries the late reason). Handover changes recompute that site-day.
  - Re-judged client-site days since 1 Nov quietly. Cleared: Kado 11 Nov; Life Camp 18, 21, 23, 24 Nov (their ICO items ticked). Still flagged: Kado 16, 20, 25 Nov production (4.0%, 4.5%, 3.6%); Life Camp 20 Nov production (3.4%) and new stacking line (9 of 417). Kayode's Life Camp handling visit stays on his list.
- b22: handover form and Edit breakage enter loading/offloading breakage; warning names and reason chips per type; four allowance settings; scorecard shows any breakage line.

### ICO reviews explained warnings (MD 2026-11-26)
- MD: "The ICO should be the one reviewing as control officer, I get notified or he can escalate to me if necessary."
- **DB** (`20261126051351_ico_reviews_warnings`):
  - Explanation → ICO follow-up item `review:<site>:<date>` ("review X's explanation — close it, send a question back, or escalate to the MD"), ticked when the day is closed/cleared, sent back, or escalated. MD now gets an `info` notification ("— the ICO will review") instead of `action_required`; the ICO is told through the follow-up item.
  - ICO close / send back (single or bulk) → MD `info` notification.
  - New `respond_production_exception(id, 'escalate', text)` — ICO only, ≥ 10 chars, open/explained days: sets `escalated_at`, `escalated_by_name`, `escalation_note` on the day, adds an `escalation` comment, MD gets `action_required` "Escalated to you". Explaining again or sending back clears the escalation.
  - Question items now name who asked ("answer KAYODE OJO's question").
  - Backfill: review items for the 5 explained Kado days (12, 16, 20, 24, 25 Nov).
  - `20261126051515_ico_bulk_close_skips_escalated`: the ICO's "close all explained" skips days he escalated to the MD.
- b23: ICO can escalate active warning days with a reason of at least 10 characters. Escalation shows in the badge, banner and thread; escalated days leave the ICO review count and bulk-close count, and appear first for the MD. No SQL changes.

### Weekly standards review — Life Camp diesel (MD 2026-11-26)
- Review of 19–25 Nov: Kado 42.3 blocks/bag (keep 40), diesel 24.4 L per 1,000 at 786 blocks/day average — within 30 L/day every day; keep 30 L/day + 12 L/1,000 (the per-block breach reflects low output). Life Camp 35.0 blocks/bag vs 40 (≈10 bags of Bilaad cement over in 5 days), diesel 17.0 L per 1,000 at 6–12 L/day; the borrowed 20 L/1,000 never fired.
- `20261126162115_life_camp_diesel_two_yardsticks`: Life Camp `diesel_l_per_day` = 12, `diesel_l_per_1000` = 17 (interim until its machine capacity is known; proper figure = daily litres ÷ capacity). Re-judged quietly; no Life Camp diesel line flagged (17 Nov 1.3 L over, 22 Nov 0.8 L over — below the 3 L minimum).
- MD: Bilaad asked for vendor invoices — labour/opex is paid to APCL, other materials are paid to the vendors who supply them.

### Deliveries before a stock count — supply only (MD 2026-11-29)
- Abubakar could not record Life Camp's 17–23 Nov deliveries: the MD approved the 23 Nov opening counts on 27 Nov, and `fn_stock_count_lock` refuses stock movements on or before an approved count. The count already holds what was left of those deliveries, but they are still needed for supply against REQ-001 and to check vendor invoices (Bilaad pays vendors directly; labour/opex is paid to APCL).
- **DB** (`20261129165908_supply_only_receipts_and_details`):
  - `material_receipts.supply_only`; `record_material_receipt` saves a delivery dated on or before the latest approved count as supply only — no stock movement, stock and unit cost unchanged, note "Before the 23 Nov stock count — recorded for supply only, stock not changed." It still counts as received against its requisition.
  - `void_material_receipt` voids a supply-only receipt without a stock reversal.
  - New `update_material_receipt_details(id, supplier, ref, photo_path, notes, requisition_id)` — receiving roles at that site; quantities and dates stay locked; photo kept when none is sent.
  - Linked Life Camp's 4 unlinked receipts (17, 18, 21 Nov cement; 19 Nov diesel) to REQ-LIFECAMP-BIL-001.
- b24: supply-only hint and success text, Supply-only pill, Add details dialog (vendor, delivery note, requisition, notes, photo).

### Stock counts of 27 Nov (MD 2026-12-03)
- The count review page shows the app figures frozen at submission; Approve recomputes from the records as they stand (`review_stock_count`). Life Camp's 27 Nov count was submitted before Abubakar's back-dated entries, so the page showed 3/8 −11.33 t and dust −7.74 t while the real position is 3/8 −36.1 t and dust −0.08 t.
- `20261203074110_life_camp_merge_duplicate_diesel_item`: a duplicate Life Camp item "diesel " (created 29 Nov) held two 30 L deliveries; both moved to the Bilaad diesel item, the duplicate's count line and the item removed.
- Life Camp 27 Nov count held for Kayode's explanation (3/8 timing/estimate, diesel 15 L). Kado 27 Nov count approved 3 Dec: cement −11 bags (₦127,600), diesel −40 L (₦78,800), dust +25.85 t (₦439,450) — Kayode to explain with Umar.

### Blocks in the yard on the stock count (MD 2026-12-03)
- Kayode asked for a place to enter the block count on the stock count form. MD: build as recommended — one line per block type, counted vs the app's yard figure; a shortage is posted as lost, a surplus is flagged, not added.
- **DB** (`20261203222549_stock_count_blocks_in_yard`):
  - New `stock_count_block_lines(count_id, block_type, counted_qty, system_qty, variance_qty, over_tolerance, lost_posted, note)`; read via the count's site, same roles as stock counts.
  - `fn_site_blocks_as_of(site, type, date)` = batched (date_cured ≤ date) − damage after batching (batch or handover rows) − handed over (≤ date). Same basis as `v_site_yard`.
  - `stock_count_sheet` returns `block_types` (client sites only: types in batches or production).
  - `submit_stock_count(..., p_block_lines jsonb default '[]')` replaces the 6-argument version (old calls still work). Whole numbers ≥ 0; outside tolerance when |difference| > max(20, 1% of the app figure); block differences go in the MD's notification.
  - `review_stock_count` approve recomputes each block line from the records. Shortage → `damage_log` stage curing on the oldest batches with blocks left (dated the count date, note "Lost in the yard — stock count of …", late_reason "Posted by the approved stock count of …"), lowering the yard and ready-to-hand-over figures. Surplus → site users told "More blocks counted than recorded" and ICO follow-up `count-blocks-surplus:<count_id>`. Block lines count towards "outside tolerance".
  - New `stock_count_current_figures(count_id)` (MD/ICO): app figure and difference now for every item and block line, plus `changed_since_submit`.
- Tested (rolled back): Life Camp counted 100 under 7,780 → 100 posted on APC-BATCH-086, yard and ready both −100; Kado 50 over → no change to the yard, follow-up and site notice made; the old 6-argument call still works.
- b25: block count inputs on the count form, block lines on the review page, "app figure now" with a changed-since-submission notice.

### Morning summary by email (MD 2026-12-04)
- Staff were not reading the bell: on 4 Dec Kayode had 146 of 156 notifications unread (last read 26 Nov), all 50 of the past week; Umar 0 unread, Abubakar 6. MD: send by email before WhatsApp.
- **Sending:** Resend account "abujaprecast", domain `notify.abujaprecast.com` (verified 4 Dec, region eu-west-1). Porkbun DNS records added: TXT `resend._domainkey.notify`, CNAME `send.notify` and `rsend.notify`, TXT `_dmarc` (`v=DMARC1; p=none;`). The Zoho mail records at the root are unchanged. Sending-only API key in the Supabase secret `RESEND_API_KEY` (entered by the MD). From `APCL Manager <alerts@notify.abujaprecast.com>`, replies go to amaliyu@abujaprecast.com.
- **DB** (`20261203235538_morning_summary_email_queue`, `20261203235643_morning_summary_skip_repeats`):
  - `pg_net` enabled. New `email_outbox` (MD can read): to, subject, html, text, status pending/sending/sent/failed, up to 3 attempts, unique idempotency key.
  - `fn_daily_summary(user)`: open staff tasks with their open checklist items (overdue marked), "Waiting for you" = `fn_summary_waiting` (unread action items of the last 14 days, without task reminders, new-task and follow-up notices, and for the ICO explained warnings — all already listed as follow-ups), unread count, app link. The MD's copy adds a team table: open items and oldest age, waiting, unread and last read, last sign-in.
  - `queue_daily_summaries(p_only, p_redirect_to)`: one email per active staff user (md, ico, logistics/site, production, store, accountant) with a confirmed email and something open (the MD always); one per person per day; `p_redirect_to` sends a preview instead.
  - `claim_email_batch` / `mark_email_result` (service role only), `fn_kick_email_sender()` (pg_net call to the edge function), `run_daily_summary_emails()` = queue + send.
- **Edge function** `send-email-outbox` (no JWT check: it only sends what is already queued) — Resend API with an idempotency key per email, 0.6 s between sends.
- 4 Dec: previews of the MD's and Kayode's summaries sent to the MD (both delivered). MD approved; cron `morning-summary-emails-daily` runs `run_daily_summary_emails()` at 06:30 UTC (07:30 Lagos) from 4 Dec.
- **Alerts** (`20261204000851_email_alerts_and_daily_schedule`, MD: "send mail every time a new item requiring action comes up"):
  - Trigger `trg_zz_notification_email_alert` on `notifications`: every new action_required notification (not "Reminder:") for a staff user with a confirmed email goes into `email_alert_pending`.
  - Cron `email-alerts-every-5-min` runs `run_alert_emails()`: one email per person for what came in (waits 2 minutes after the last item so a burst goes together; up to 15 listed); items already read in the app are dropped; 22:00–06:00 Lagos they wait until 06:00.
  - Volume before go-live (14 days): about 20 action items a day in all (max 46), MD about 12 a day — within Resend's free 100 a day.

### On the app heartbeat (b29, MD 2026-12-05)
- The app stamps `user_profiles.last_login` every five minutes while a loaded user profile is on a visible page, as well as on the existing profile-load path. Hidden pages do not stamp; the timer clears on user change or unmount. Presence-write failures remain silent. Users admin calls this "Last on the app". No database changes.

### Delivery budget and cost (MD 2026-12-04)
- MD asked for actual delivery cost against budget. The budget is the Addendum No. 2 BOQ (Bilaad, 12 Oct 2026); MD: the same for both sites. Delivery diesel 2,142 L for 121,869 gross 9" blocks = **7 L per 400-block load** (6": 766 L at 500 per load = 7 L), NGN 2,000/L; loading/offloading **NGN 10 per block**; driver **NGN 150,000 a month** — about NGN 47.50 per 9" block in all.
- **DB** (`20261204010837_delivery_budget_and_cost`):
  - `site_block_standards` + `blocks_per_load`, `delivery_diesel_l_per_load`, `loading_rate_per_block` (Kado and Life Camp: 400/500, 7 L, NGN 10); `production_sites` + `driver_monthly_budget` (150,000), `delivery_diesel_price_budget` (2,000).
  - `vehicle_fuel_log.site_id` (truck diesel bought for a client site's deliveries); `block_handovers.loading_paid` (NGN actually paid to the loaders for that load, blank = not recorded).
  - `site_delivery_cost(site, from, to)`: per day and in total — loads, blocks, budget diesel (L, NGN), loaders and driver (driver pro rata to the period) against recorded fuel and loader pay, litres per load, variances.
  - Kado delivery diesel recorded (MD): Green 30 L on 24 Nov (NGN 57,900, WhatsApp request) for the 25 Nov and 3 Dec loads; Yellow 30 L on 1 Dec (NGN 56,700) for 3 Dec. Both filled in Dutse and driven to Kado; tanks not empty yet. The 25 Nov loads put on the Green truck (MD).
- **Measuring diesel** (`20261204011946_delivery_diesel_fill_to_fill`): diesel bought is a cost, not usage. `site_delivery_fills` gives, per truck and fill, the loads done until that truck's next fill; a tank is "open" until the next fill, and a truck's first fill at a site (includes the drive from Dutse) is shown but kept out of the measured litres per load. `site_delivery_cost` adds `fills`, `open_tanks`, `measured_l_per_load`, and gives the naira diesel variance only when no tank is open.
- **Positioning fills** (`20261204012802_delivery_diesel_positioning_fills`): `vehicle_fuel_log.positioning` marks a fill that includes the drive to or from the site (filled in Dutse, driven to Kado); it stays as cost but is kept out of the measured litres per load. Both Kado fills are positioning fills.
- **Correction** (`20261204013547_kado_delivery_diesel_60l_correction`): MD — each truck got 30 L, 60 L in all; the Yellow 28 Nov fill added that night was removed. WhatsApp also shows a Yellow request on 28 Nov (30 L, NGN 57,900) with a clutch repair (NGN 11,500): ICO to explain. Emmanuel James drove both trucks on 3 Dec, shuttling them between loading and offloading (MD).
- **4 Dec position:** 60 L bought (NGN 114,600) for 9 loads (Green 30 L / 6 loads, Yellow 30 L / 3 loads), budget 63 L (NGN 126,000) — under budget even with the drive from Dutse and diesel still in the tanks; the next refills give the true litres per load. My first reading (60 L against the 6 loads of 3 Dec, "NGN 29,400 over") was wrong. Truck diesel is still requested on WhatsApp, not in the app. ICO follow-up `kado-delivery-costs-2026-12`.
- b26: site on the truck fuel form, loaders paid on handovers, Delivery cost card on the Handovers page.

### Site payment rules (MD 2026-12-04)
- MD: each site requests its own diesel, loading/offloading and truck repairs **in the app**, paid into the vendor's or labourer's account. Where there is no account the site manager may request it into **his own account with a reason**, and must present the **evidence within 4 days** of payment confirmation. Truck repairs are recorded for the site where the truck developed the fault. Driver cost: the monthly pay spread over that month's trips (MD chose the recommendation).
- Existing: payment request categories Delivery Fuel (closes on vehicle_fuel_log), Loading and Offloading (truck_loading_log), Truck Maintenance (vehicle_maintenance).
- **DB** (`20261204020218_site_payment_own_account_evidence`):
  - `payment_requests.paid_to_requester`, `own_account_reason` (required, at least 10 characters, when paid to the requester), `evidence_due_on` (set to payment date + 4 when it is disbursed).
  - `run_own_account_evidence_checks()` daily 07:15 UTC (`own-account-evidence-daily`): overdue → the requester is reminded daily; first time also an ICO follow-up `own-acct-evidence:<pr>` and an MD notice. Closing the request ticks the ICO item. Reminder log `pr_evidence_reminders`.
  - `vehicle_maintenance.site_id`.
  - Kado 25 Nov loads: loaders paid NGN 12,000 on 29 Nov (to Kayode Ojo) — `loading_paid` NGN 4,000 per load.
- Still to do: UI (own-account tick box and reason, evidence due date, site on truck repairs; a loader-pay request at a client site linked to its handovers) and the site cost-against-budget page.

### Cost against budget at a glance (MD 2026-12-04)
- MD: "see how production cost and delivery cost add up ... within budget or above, at individual item level and at overall totals level". Basis (MD: as recommended): budget and actual quantities both priced at the bill rates, so the page shows usage against budget, not price swings; spend at real prices alongside where recorded.
- **DB** (`20261204021221_site_cost_summary`, `20261204021337_site_cost_summary_flags`, `20261204021423_delivery_cost_driver_per_trip`):
  - `production_sites` + `cement_price_budget` 11,600, `dust_price_budget_per_t` 12,500, `dust_haulage_budget_per_t` 4,158.73 (NGN 120,000 per trip, 131 trips for 3,780 t), `site_opex_budget_per_day` 124,278.46, `driver_budget_per_trip` 985 (NGN 300,000 for 305 loads) — both client sites.
  - `fn_delivery_driver_costs(site, from, to)`: per load, the driver's monthly pay (staff record, else site budget) spread over all his trips that month (client-site loads and Dutse waybills); the current month counts only the days so far. Driver = handover driver, else by name, else the truck's assigned driver.
  - `site_cost_summary(site, from, to)`: production lines (cement, dust with haulage, production diesel — the greater of L/day and L/1,000 per day, labour and site running cost), delivery lines (truck diesel, loaders, driver), "other" (3/8 chippings — not in the bill, quantity only; breakage vs allowance; machine and truck repairs — not in the bill); totals and per block for production, delivery and overall; `complete` flags. Dust that equals the standard to the gram is flagged "worked out, not measured"; the running-cost line is incomplete unless every production day has a daily roster and says that costs paid outside the app are not counted.
  - `site_delivery_cost` now budgets the driver per trip and returns `actual_driver`, `loads_without_driver`; the actual total includes the driver.
- **1 Nov–4 Dec readings:** Kado — cement 298 bags vs 313, production diesel 306 L vs 510, dust worked out from the standard (not measured), labour roster 9 of 17 days; delivery NGN 170,632 recorded vs NGN 170,865 budget, driver NGN 44,032 vs NGN 8,865 (Emmanuel James NGN 70,000 a month over few trips). Life Camp — cement 220 bags vs 199 (over), no daily roster (0 of 13 days). Both "within budget" overall only because labour and site costs are largely not in the app.
- b27: the page, own-account payment UI, truck repair site, delivery card driver row.

### Wages paid outside the app (MD 2026-12-04)
- MD asked whether the roster can be backfilled. It can: the Daily Roster form takes a past date with a late reason (at least 10 characters). Missing roster days: Kado 10–12 and 16–20 Nov (Umar); Life Camp 17, 18, 20–24, 26–28 Nov and 30 Nov–2 Dec (Abubakar, APM to 31 Dec).
- Gap: a backfilled roster could never be marked paid (paying in the app needs every worker's check-in; the MD's missed-check-in fix reaches back only 7 days; Life Camp's site location was only approved on 3 Dec, so it has no check-ins before then), and wages also paid through a payment request were counted twice (roster expense + request expense). All 9 Kado rosters in the app (23 Nov–2 Dec, NGN 450,000) are still "unpaid", MD approval pending. MD chose to build "Paid outside the app" before the backfill.
- **DB** (`20261204045648_roster_wages_paid_outside_app`, `20261204045753_site_cost_summary_linked_wages`):
  - `daily_roster` + `paid_outside_app`, `paid_outside_reason`, `payment_request_id`.
  - `record_wages_paid_outside(roster_ids[], amount, paid_on, paid_to, reason, reference?, payment_request_id?)` — MD, ICO or accountant; one payment for one or more past days at one daily-pay site; amount must equal the rosters' total; reason at least 10 characters; date not in the future or before the first day. ICO/accountant need the MD's approval of each roster first; the MD recording it approves it. Site users are told; the MD is told when someone else records it.
  - Linking a disbursed/closed payment request: its expense carries the cost and the roster's own expense is removed (`sync_expense_from_roster` skips linked rosters; the trigger also fires on `payment_request_id`). The rosters linked to a request may not exceed what it paid. The cost page counts only the part of a linked request above its rosters (e.g. an operator allowance) as a running cost.
  - `undo_wages_paid_outside(roster_id, reason)` — MD only; restores the roster expense. Workers on a roster paid outside the app are locked with a message saying the MD can undo it.
  - `wage_payment_request_options(site)` — disbursed/closed requests at the site in the last 120 days with money not yet linked, wage-like first.
  - Tested rolled back (roles, MD approval, amount, one site, dates, already paid, lock, link removes the double cost, over-link, undisbursed request, undo, MD notice, paid guard). Cost page output unchanged for both sites after applying (no links yet).
- Life Camp wage requests: APC-PR-00166 (17 Nov) and 00165 (18 Nov) disbursed NGN 44,500 each; 00164 (21 Nov) and 00168 (23 Nov, NGN 66,000) still ICO-approved, not disbursed.
- b28: Wages to pay lets MD, ICO and accountant record one outside payment for past roster days at one site, optionally linked to a payment request; roster details show the reason and let the MD undo it. In-app transfers and the home card stay MD/accountant only. Next: Umar and Abubakar backfill; preview role checks before merge.

### Action-required emails after 30 minutes (MD 2026-12-05)
- Kado's diesel request APC-PR-00182 (30 L, NGN 57,900, Umar, 07:54) sat unseen: a new payment request told nobody until the ICO approved it, and the MD's queue only lists ICO-approved requests ("draft" in the app means waiting for the ICO).
- MD rule: email whoever must act when an item has waited 30 minutes and they have not come on the app since it arrived.
- **DB** (`20261205132546_action_required_email_after_30_min`):
  - `trg_zz_pr_notify_ico_new` — a new payment request sends the ICO an action-required notification ("New payment request to check", with reference, amount, requester, site, purpose).
  - `run_alert_emails` — an item is emailed only once it is 30 minutes old, not opened, and the person has not opened the app since it arrived (`user_profiles.last_login`, stamped when the app loads). Items the person came on the app after are dropped. Quiet hours 22:00–06:00 unchanged. Covers everyone who gets alert emails.
  - Tested rolled back: emailed after 30 min when away; not emailed when the app was opened after; not emailed before 30 min.
- APC-PR-00182 was given the ICO notification by hand at 14:25 (still waiting for the ICO).
- Gaps noticed: Umar's requests 00171–00182 pay Abubakar Suleiman Aliyu (Life Camp logistics) with no account details, against the 4 Dec rule (vendor's account, or the requester's own with a reason); 00182 is filed as production fuel with purpose "30litres of diesel" — if it is for the trucks it belongs under delivery fuel.
- Limit: `last_login` is stamped only when the app loads, not when a phone brings an open app back to the front, so someone who keeps the app open may still be emailed. Fix later in the app: stamp it when the app comes back to the front.

### Reviewer login switched off (MD 2026-12-17)
- The Claude–ChatGPT coordination review (`docs/coordination/README.md` on `docs/ai-coordination-draft`, §11A.1, §11C, §11E) found that the `codex_reviewer` login is not read-only. Through PUBLIC grants it can use pg_net (outbound web requests; the queue and response tables). With TEMP, it can attach PUBLIC-executable SECURITY DEFINER trigger functions to its own tables and fire them with owner rights, a potential write path into business tables. Nothing used it; no active sessions at the change.
- **DB** (`20261217153947_codex_reviewer_login_off`): `alter role codex_reviewer nologin`. The role and its grants are kept. Undo: `alter role codex_reviewer login`.
- Re-enable only after the hardening task (README §11B.8 step 4): revoke PUBLIC execute on SECURITY DEFINER functions; `search_path` with `pg_temp` last on the role helpers; review the pg_net grants and sequence; then re-certify.
- Also found: both assistants' Supabase connectors run as `postgres` (writable). Moving ChatGPT's to least privilege is setup step 3, pending the MD's go-ahead.

### Default database exposure closed — setup step 4 (MD 2026-12-17)
- **Decision (MD, 2026-12-17):** setup step 3 — leave ChatGPT's Supabase and Vercel connections as they are; "read-only" goes in every review instruction. Risk accepted: it still connects as `postgres`.
- **Decision (MD, 2026-12-17):** go-ahead to apply setup step 4 after ChatGPT's red-list verdict on the spec (`docs/tasks/s4-hardening.md`, verdict at `a36c50d`, merged in #213).
- **DB** (`20261217214421_s4_public_exec_hardening`):
  - the 77 `postgres`-owned SECURITY DEFINER trigger functions in `public` are now executable only by `postgres` and `service_role` (26 lost PUBLIC, `anon`, `authenticated`; 14 lost `authenticated`); triggers keep firing, since EXECUTE is checked only at `CREATE TRIGGER`;
  - `has_role`, `has_any_role`, `my_effective_roles`: no PUBLIC EXECUTE (`anon`, `authenticated`, `service_role` keep it); `search_path = public, pg_temp`;
  - functions created later by `postgres`: no PUBLIC EXECUTE anywhere; no `anon` EXECUTE in `public`.
- **Tests** (`docs/tasks/s4-hardening.test.sql`, five rolled-back blocks, all passed on the day before applying):
  - before, `authenticated` could attach group A and B functions to its own temp table; after, `authenticated` and `anon` are refused;
  - helper results identical for all 26 users and `anon`; RLS read results identical on 126 tables for 13 identities;
  - the undo (`docs/tasks/s4-hardening.undo.sql`) restores all 43 functions exactly.
- **Live after applying:** no SECURITY DEFINER function executable by PUBLIC; `anon` executes 3 (the helpers); `authenticated` 105. Repo file md5 `1f6d7233c8945702167d618968d2ef2f` = live `statements[1]`.
- **Still open (platform-owned or deferred):**
  - `net` schema, functions, queue/response tables and sequence are PUBLIC-granted by `supabase_admin`; `postgres` can't revoke them. Every login role can make web requests from the database and read pending requests and their headers. **No new direct database login; `codex_reviewer` stays off.** Only Supabase can close this.
  - `cron.schedule`/`unschedule` PUBLIC EXECUTE (granted by `supabase_admin`; unusable without `cron` schema USAGE).
  - TEMP still granted to PUBLIC.
  - 225 SECURITY DEFINER functions in `public` (all except the 3 helpers) still lack `pg_temp` last: 217 with a configured path without it (214 `public`, 1 `public, auth`, 2 `public, extensions`) and 8 with none. Stage 2.
- **Final role checks** (owner MD, within 2 working days, real work only): listed in the spec's "Affected roles" table and tracked on `docs/coordination/NOW.md`.

### Requesters can upload their own receipts — b32 (MD 2026-12-23)
- **Fault:** the Kado site manager (`assistant_production_manager`, site-locked) got "new row violates row-level security policy" attaching receipts to APC-PR-00188/00189. The storage INSERT rule for `payment-request-attachments` (from `20260709175449 phase5b_closure_logic`) let a requester upload only with `production_manager`, `logistics_manager`, `bdm` or `hr_officer`; site-locked requesters in other roles never could (receipts had only ever been uploaded by logistics and production managers). Not caused by setup step 4.
- **Decision (MD, 2026-12-23):** "Let take option 2. Let fix it" — whoever raised a request can upload its receipts, whatever their role. The MD accepted in writing on #221 the final-check gaps listed in the spec (md, ico, production_manager/bdm, other site-locked roles).
- **DB** (`20261223205717_b32_receipt_upload_requester`): only that rule's WITH CHECK changed, to `md`/`accountant` (unchanged) or the **active** requester of the request in the folder; the site lock still applies. Inactive former requesters stay refused (ChatGPT review at `ed3930c`). Live rule md5 `6598120234b0856308b8ce90ccf0a3bb`; repo file md5 `7a0fbf670a75abfad77a9254fdac8992` = live `statements[1]`.
- **Tests** (`docs/tasks/b32-receipt-upload.test.sql`, both blocks re-run and passed before applying): 17 role cases, the APM's own request going from refused to allowed and every other case as expected; after the change the APM sees one own file and one receipt row; the undo restores the original rule exactly.
- **Noted, not changed:** the ICO holds active `accountant` (to 31 Dec 2026) and `hr_officer` (to 11 Feb 2027) grants; the receipt-row and `payment_requests_select` rules check ownership without the active flag (follow-up).

### Life Camp payment requests from the bank trace — b33 decisions (MD 2026-12-25, 2026-12-29)
Spec `docs/tasks/b33-lifecamp-pr-correction.md` (v6). **Applied 31 Dec 2026**; see "b33 — applied" below.
- **Categories (MD, 25 Dec):** production diesel is Production Fuel (Raw Materials is for cement, dust and 3/8"); contactors, generator diesel tank, plate, gasket and welding are Machine Maintenance; plumbing (watering blocks) and shovels (filling buckets) go under Machine Maintenance until a "Production tools & consumables" heading exists.
- **What Bilaad pays for (MD, 29 Dec):** Bilaad's costs are only the items in Addendum No. 2. Any other running cost (buying or fixing wheelbarrows, tools, plumbing, repairs) is the SPV's, paid out of the service-fee side. So the four reclassified requests (00161, 00177, 00178, 00179; ₦115,800) are not charged to Bilaad's operating fund (`client_fund` null). The app's default-fund rule still puts anything that is not diesel or a machine repair on the operating fund: follow-up task.
- **Diesel APCL paid (MD, 29 Dec, "Yes"):** the five Life Camp diesel payments APCL made (00167, 00169, 00181, 00183, 00202; ₦345,500) come off Bilaad's diesel fund, keeping the 23 Dec rule that they stay an SPV cost until the U.K AND CO deal is explained. Otherwise the fund screen would show Bilaad owing ₦345,500, with no diesel money recorded as received (ChatGPT review at `3affb53`).
- **Reserve and depreciation (MD, 29 Dec):** part of the service charge is meant for capital depreciation and a capital reserve. Not in the app yet (no reserve set for any site; no depreciation; Life Camp has no SPV terms). Goes in the SPV setup task. Rule for then: a repair paid from the reserve is not also booked as a cost.
- **Obsolete reminders (MD, 29 Dec):** the 30 unread "awaiting approval / ready to fund / new request to check" notices on the 12 paid requests are marked read, not deleted; the 12 "paid out" notices to the requesters go through (in-app only).
- **Live record ids stay out of git (MD, 29 Dec, "Yes" to ChatGPT's design):** a correction that must touch exact live records pins their ids in a restricted database table, `ops.change_pins` (no API or app-role access), captured by its own migration after review. Only a seal (md5 of the pins) is in the repo, and the change aborts unless the stored pins match it. Made reusable for later corrections; b33 is the first. Why: pushes carrying live ids and per-record fingerprints were refused by the safety check (29 Dec).
- **No email to Doxix (MD, 29 Dec).** The change marks the accountant notices it creates as read in the same transaction. Separately, the app already emails the only active accountant login (DOXIX CONSULTS, last sign-in 22 Oct) a daily summary and alerts (34 in December). **MD, 29 Dec: that login stays active.** So b33 is applied after 31 Dec 16:40 Lagos, when the funded, possibly duplicate 00187's 'ready to disburse' notice leaves the 14-day summary window. Otherwise clearing the reminders would move it into that summary.
- **Paid requests not on the screen (MD, 29 Dec):** payments confirmed from the bank statements or by the MD are recorded as paid. Marking them on the screens would date each expense today and email the accountant (shown in b33 test 3), so the MD agreed to a "record a past payment" step (MD only, bank date and account, no prompts): its own red-list task after b33 and b30.
- **Review limit (MD, 30 Dec):** b33 v6 is the last ChatGPT round. Blocking findings are fixed; non-blocking ones the MD accepts in writing on the PR. Why: b33 is records-only with a tested undo, and six versions had been spent on 12 rows. The ~119 approved-but-unrecorded requests go through the "record a past payment" step, not more one-off scripts.

### b33 — applied (30–31 Dec 2026)
- **Migrations:**
  - A, `20261230075402_ops_change_pins_b33`, applied 30 Dec on "Apply now": `ops.change_pins` plus the 46 reviewed pins. Seal `7c032ea493272f4680254b202332a5c6`;
  - B, `20261231161942_b33_lifecamp_pr_backfill`, applied 31 Dec 16:19 UTC (17:19 Lagos), after 00187's notice left the summary window.
  - Repo files byte-identical to live `statements[1]`: A md5 `e6bf088f35ac0e193824c6faf2ae49d7`, B md5 `923711a2936f8231bf70570efdf43b97`. ChatGPT verdict on the spec, migrations, undo and tests: ready at `7c5e3a8` (PR #223).
- **Writer pause (MD, 31 Dec):** the stay-off email to Kayode was not sent. The MD said: "It wasnt sent, just check now if the app is active, if not let carry on." Read-only checks before B showed:
  - no sign-ins or notice reads in 30 minutes;
  - no payment request, expense, attachment, bank-match or roster writes in 60 minutes;
  - re-checked at 16:18 UTC.
  The post-commit check (below) is the backstop the review asked for.
- **Before B:**
  - live seal equals stored seal;
  - 0 pending alerts; outbox all sent;
  - Kado baseline 41 / ₦2,260,000;
  - committed test block re-run on the live pins: all scenarios as expected (S0–S0c, S1 forward, S2 undo restores, S3 ordinary path still prompts, S4a–j and S5a–j blocked); 00187 in no summary.
- **After B (read-only, inside the pause):**
  - all 14 requests disbursed, with no client fund; 13 at Life Camp, 00199 at Kado; only 00167 has no category (as reviewed);
  - exactly one approved expense each, total ₦633,750; the 12 created expenses match their created pins;
  - Kado 42 / ₦2,348,000 (+1, +₦88,000);
  - 26 audit rows; 0 pinned reminders unread;
  - the 12 raw pending alerts for the read "ready to disburse" notices were cleared by the next sweep (0 pending); no new mail.
- **Left as is:** one unread "New payment request to check" notice to the ICO on 00199 (15 Dec). It is outside b33's scope and outside the 14-day summary window.
- **Still open:** ChatGPT review of this record PR; a read-only production check (statuses, totals, notices, the next daily summary); the MD's final check.

### Life Camp delivery costs recorded as past payments (31 Dec 2026)
- **MD, 31 Dec:** record the December delivery payments found in the Moniepoint statement and the "Out Of Budget and Emergency Expenses" WhatsApp group. Claude entered them through the MD's signed-in browser, with the MD watching (same basis as the 31 Dec delivery-fund entries).
- **Duplicate check first (read-only):** none of the 7 was in payment requests at any status, expenses, payroll, the fuel log, the truck loading log or the Life Camp rosters. APC-PR-00223 (₦48,900, ICO-approved) is the 29 Dec generator diesel, not the 18 Dec truck diesel.
- **Entered with Backfill Entry:** each is disbursed, with one expense on the bank date, paid from Moniepoint (Amantelcom).

  | Ref | Site | Bank date | ₦ | Paid to | Category | Requester | Fund |
  | --- | --- | --- | --- | --- | --- | --- | --- |
  | APC-PR-00227 | Life Camp | 18 Dec | 48,900 | Kayode Ojo | Delivery Fuel (green truck BWR-100XB) | Kayode | diesel |
  | APC-PR-00228 | Life Camp | 21 Dec | 27,940 | John Ishaya | Loading and Offloading | Abubakar | operating |
  | APC-PR-00229 | Life Camp | 24 Dec | 50,980 | John Ishaya | Loading and Offloading (22–23 Dec; ICO reviewed) | Abubakar | operating |
  | APC-PR-00230 | Life Camp | 25 Dec | 18,000 | John Ishaya | Loading and Offloading | Abubakar | operating |
  | APC-PR-00231 | Life Camp | 27 Dec | 22,130 | Abubakar Muhammad | Loading and Offloading | Abubakar | operating |
  | APC-PR-00232 | Life Camp | 25 Dec | 50,000 | Emmanuel James | Miscellaneous (driver salary, half) | MD | operating |
  | APC-PR-00233 | Kado | 25 Dec | 50,000 | Emmanuel James | Miscellaneous (driver salary, half) | MD | none (APCL's own cost) |

- **Totals:** Life Camp ₦217,950 (diesel ₦48,900, operating ₦169,050; the funds were tagged by the existing default trigger). Kado ₦50,000. The driver is on no payroll run (none since Aug 2026), so the salary is not counted twice.
- **Requesters (MD, 31 Dec):** taken from the WhatsApp requests. Abubakar asked for the loading payments; Kayode asked for the truck diesel (paid into his own account); the MD approved the driver salary.
- **Side effect handled:** a backfill inserts the request as draft, so `trg_zz_pr_notify_ico_new` sends the ICO a "New payment request to check" action notice for something already paid.
  - Entries started after 21:30 Lagos, so no notice could reach the 30-minute email before quiet hours (22:00).
  - Migration `20261231203625_ico_notices_read_lifecamp_delivery_backfills` then marked those 7 notices read (MD, 31 Dec: "Ur recommedation"). Repo file md5 `53c3be748f459d83b15b237cc44ed375` = live `statements[1]`.
  - Rolled-back test first: 7 updated, 0 left unread, the 7 "paid" notices untouched, no other rows changed.
  - The requesters' "Your payment request was disbursed" notices stay (info only, no email).
- **Second round, same evening (MD, 31 Dec):** "23rd 50900 is a life camp cost for transport of cement and the balance of that diesel is still being used for delivery". The MD then sent the Moniepoint statement for the year to 31 Dec, which showed the 30 Dec ₦8,000.

  | Ref | Site | Bank date | ₦ | Paid to | Category | Requester | Fund |
  | --- | --- | --- | --- | --- | --- | --- | --- |
  | APC-PR-00234 | Life Camp | 23 Dec | 48,900 | Abubakar Aliyu Suleman | Delivery Fuel (30 L; cement trip Kado→Life Camp, rest for deliveries) | Abubakar | diesel |
  | APC-PR-00235 | Life Camp | 23 Dec | 2,000 | Abubakar Aliyu Suleman | Loading and Offloading (the borrowed cement) | Abubakar | operating |
  | APC-PR-00236 | Life Camp | 30 Dec | 8,000 | Abubakar Muhammad | Loading and Offloading (ICO reviewed) | Abubakar | operating |

  - 00234 and 00235 are one bank debit of ₦50,900 (16:33, "cement and delivery to life camp loan"), split as in Abubakar's WhatsApp request.
  - Neither payment was in the app before, at any status.
  - Migration `20261231205846_ico_notices_read_lifecamp_backfills_2` marked their 3 ICO "check" notices read (md5 `9864b09cd2f27784c4e56105a451dca7` = live). Rolled-back test first: 3 updated, 3 "paid" notices untouched, no other rows. The notices were created at 21:57 Lagos, so none could be emailed before quiet hours.
- **Life Camp totals, both rounds:** ₦277,850 (diesel ₦97,800, operating ₦180,050).
- **Fund cards after:** operating spent ₦296,550, balance ₦633,004.29; diesel spent ₦97,800, balance ₦442,597.17. Still overstated: roster wages are not counted against the operating fund (follow-up list).
- **Not recorded:** 19 Dec ₦3,000 driver allowance (site unclear).
- **b37 batches:** these 10 Moniepoint debit lines (9 bank debits) are now recorded; exclude them from the December batch. Seen in the year statement while matching, for b37 (not delivery, not entered):
  - 28 Dec ₦52,000 narrated "labour kado" matches the 27 Dec Life Camp labour request;
  - 30 Dec ₦48,900 narrated "labour life camp" matches the generator-diesel request;
  - 30 Dec ₦12,000 "lnf kado" looks like APC-PR-00226, which is still a draft in the app.
- **Follow-up (own task):** backfills should not raise the ICO "check" notice. APC-PR-00199 still has one such stale notice from 15 Dec.
- **Not verified:** the DB connector runs as `postgres`. The entries themselves went through the real app as the MD, so only the MD's path was exercised.

### Dutse while production is on hold
- Any block leaving the yard needs a same-day waybill; owner to be named now Abubakar has moved.
- Weekly yard count continues; best window to close the ICO stock reconciliation (unexplained ~77,000 blocks, ₦37–48m at cost, pending ICO checks due 20 Nov).

### New-message alerts in the bell (MD 2026-11-24) — PARKED
- **Today:** a new message shows only as the unread count on the Messages icon and sidebar (polled every 30 s while the app is open). It does not appear in the notification bell, and nothing reaches the phone while the app is closed. Site managers mostly have the app closed, so an MD message can sit unseen.
- **First case:** MD → Abubakar (Life Camp) cement-use query, 24 Nov 06:20, new 1:1 conversation `2c6fd316…`, reply asked by 12 noon. An `action_required` bell notification was added by hand from the planning chat (`related_table = 'conversations'`).
- **Gap found:** `NotificationBell.jsx` has no `conversations` entry in `TABLE_PAGE`, so that notification shows but tapping it goes nowhere. Add `conversations: 'messages'` (and open the thread if Messages supports a selected conversation).
- **Designed, not applied:** `fn_notify_new_message()` SECURITY DEFINER, trigger AFTER INSERT on `messages` → one `info` notification per other **active** participant: title "New message from <sender>", body = first 120 characters, `related_table = 'conversations'`, `related_id` = conversation id. At most one unread alert per person per conversation (no stacking in busy chats). Execute revoked from public/anon/authenticated. The 24 Nov migration attempt was stopped by the tool's safety check; MD chose to park it.
- **Build order when picked up:** (1) bell routing for `conversations` (frontend PR); (2) the trigger migration from the planning chat, with a rolled-back test that sender gets nothing, each other participant gets one alert, and a second message before reading adds none; (3) push to the phone with the app closed belongs with mobile stage C (installable app).

### b19 — Generator recording and missed check-ins (25 Nov 2026)
- Production shows a site/date generator card to site-day readers; writers record on/off times, breaks, optional meter readings and note, with validation and the existing late-reason flow. Saving refreshes the generator data and budget warnings.
- Shared generator measures and plain readings appear on the card and daily scorecard; WhatsApp includes generator time, measures and available targets. Missing times remain visible and blocks per litre can still be shown.
- MD may record missed check-ins for unpaid past rosters within seven days, with a reason and refreshed coverage. Register marks these rows “Entered by MD” in amber with the reason and no photo link.
- Uses the already-live b19 RPCs; no SQL changes. Automated service, helper and UI coverage added. Authenticated preview and physical device checks remain for MD review before merge.

### b20 — Handover transport and client funds (25 Nov 2026)
- Handover form records fleet/typed truck and driver plus loader chips from the selected day's crew. Legacy handovers offer a transport-only repair dialog. Transport columns verified by catalog SELECT; writes whitelist the five fields.
- Service-fee contracts show Operating and Diesel client-fund summaries, statements with running balances and void reasons, role-scoped money recording and MD void. MD/accountant/ICO can assign untagged disbursed requests and change Paid from on client-site request details; tagged list rows show client/fund pills.
- Generator missing-times notice now appears once. No SQL or migrations changed; uses PR #183's live interfaces. Automated helper/service/UI tests added; authenticated preview and mobile device checks remain for MD review before merge.
