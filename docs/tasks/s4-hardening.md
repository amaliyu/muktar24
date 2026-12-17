# s4-hardening — what any database login gets by default

**Path:** red list (roles, grants, SECURITY DEFINER exposure; AGENTS.md §5)  
**Writer:** Claude (database) · **Reviewer:** ChatGPT, red-list second review before applying and on the `db/` PR · **Codex:** not needed (no app change)  
**Branch:** `task/s4-hardening` · **Spec commit:** stated in the review request  
**Files:** this spec, the rolled-back tests `docs/tasks/s4-hardening.test.sql`, and the undo `docs/tasks/s4-hardening.undo.sql`

## Goal (MD's words)

Setup step 4 of the approved model (`docs/coordination/README.md` §11B–§11D, MD 17 Dec 2026): close the database exposure found on the `codex_reviewer` login, "the hardening in setup step 4", before any reviewer login is used again. The MD said yes to drafting this plan on 17 Dec 2026.

The aim is that a login with no grants of its own, anything that only inherits PUBLIC, can't run a SECURITY DEFINER function, without changing what any app role can see or do.

**This change does not make a new direct database login safe.** The platform-owned `net` grants (finding 6) stay open to every login.

## What is exposed today (live, 17 Dec 2026, catalog reads only)

1. **SECURITY DEFINER functions in `public`: 228** (77 trigger functions, the 3 role helpers, 148 others). All are owned by `postgres`.
2. **29 SECURITY DEFINER functions are executable by PUBLIC**, all in `public`. No other schema has any. They are 26 trigger functions (group A) and the 3 helpers `has_role(text)`, `has_any_role(text[])` and `my_effective_roles()` (STABLE SQL).
   - group A also has explicit `anon`, `authenticated`, `postgres` and `service_role` EXECUTE;
   - the helpers also have explicit `anon`, `authenticated`, `postgres` and `service_role` EXECUTE.
3. **The 77 trigger functions:**
   - 26 have PUBLIC, `anon`, `authenticated`, `postgres` and `service_role` EXECUTE (group A);
   - 14 have `authenticated`, `postgres` and `service_role` (group B);
   - 37 have only `postgres` and `service_role` (group C).

   None has a grant option. Group C triggers fire on app writes every day: in the 14 days to 17 Dec there were 81 `stock_movements` rows (`fn_stock_ledger_apply`, `fn_fill_site_id`) and 46 `daily_roster` rows. PostgreSQL checks EXECUTE on a trigger function only at `CREATE TRIGGER`. **The route:** any role holding TEMP plus EXECUTE can attach group A or B functions to its own temporary table, and the attached function then runs as `postgres`. Test E1 shows this works today for `authenticated`.
4. **The 148 other SECURITY DEFINER functions:** none is executable by PUBLIC or `anon`; 102 are executable by `authenticated`.
5. **Search paths of the 228:**

   | | none set | set, without `pg_temp` | set, with `pg_temp` last |
   | --- | --- | --- | --- |
   | 77 trigger functions | 4 | 73 | 0 |
   | 3 helpers | 2 (`has_any_role`, `my_effective_roles`) | 1 (`has_role`: `public`) | 0 |
   | 148 others | 4 | 144 | 0 |

   When `pg_temp` isn't listed, it is searched *first* for tables and types. The helper bodies use only `user_profiles` and `user_role_grants` (in `public`), `auth.uid()` (qualified) and `now()`/`any()` (from `pg_catalog`).
6. **Platform-owned, not revocable as `postgres`:**
   - **`net`:** the schema, its functions (`http_post`, `http_get`, …), the tables `net.http_request_queue` and `net._http_response` (RLS off) and the sequence `net.http_request_queue_id_seq` are owned by `supabase_admin`, and PUBLIC's grants on them were made by `supabase_admin`. `postgres` has USAGE on `net` without grant option and nothing else of its own there, so it can't revoke them. Any login role can therefore call `net.http_post` and read or change pending requests (their columns include `headers` and `body`) and stored responses.
   - **`cron`:** PUBLIC's EXECUTE on `cron.schedule`/`cron.unschedule` was granted by `supabase_admin`. `postgres` does hold USAGE on `cron` and EXECUTE on those functions *with* grant option. But a grant option only lets `postgres` revoke grants it made itself, not `supabase_admin`'s. PUBLIC has no USAGE on the `cron` schema, so these grants can't be used today. No REVOKE was tried.
7. **TEMP:** PUBLIC has TEMP on the database, granted by `postgres`.
8. **Defaults for functions created later by `postgres`:**
   - the built-in default gives PUBLIC EXECUTE everywhere (no global `pg_default_acl` entry exists);
   - `postgres`'s default in `public` adds `anon`, `authenticated` and `service_role`;
   - its default in `storage` also adds `anon`;
   - defaults for functions created by `supabase_admin` in `public`, `graphql` and other schemas are separate.

## Database change

Migration `s4_public_exec_hardening`, applied with `apply_migration` after the MD's go-ahead. It contains only GRANT/REVOKE/ALTER on functions and default privileges: no table, row, policy or function-body change.

```sql
-- 1a. Group A (26): currently PUBLIC, anon, authenticated
revoke execute on function
  public.create_expense_on_disbursement(), public.daily_roster_audit_stamp(),
  public.fn_block_handover_transport_check(), public.fn_handover_breakage_sync(),
  public.fn_handover_cure_check(), public.fn_handover_cure_follow_up(),
  public.fn_handover_exceptions_trigger(), public.fn_notification_email_alert(),
  public.fn_notify_ico_new_payment_request(), public.fn_notify_lpo_decision(),
  public.fn_notify_lpo_new(), public.fn_notify_payment_request(),
  public.fn_notify_schedule_decision(), public.fn_notify_schedule_new(),
  public.fn_notify_weekly_payroll(), public.fn_payment_request_default_client_fund(),
  public.fn_pr_own_account_closed(), public.fn_site_auto_batch_damage(),
  public.fn_site_auto_batch_production(), public.fn_warning_follow_up_comment(),
  public.fn_warning_follow_up_status(), public.log_staff_role_change(),
  public.log_stock_movement_change(), public.sync_expense_from_loading(),
  public.sync_expense_from_roster(), public.sync_expenses_from_payroll_run()
from public, anon, authenticated;

-- 1b. Group B (14): currently authenticated
revoke execute on function
  public.apply_leave_balance_usage(), public.fn_assigned_site_check(),
  public.fn_assigned_site_stamp(), public.fn_late_entry_check(), public.fn_late_entry_log(),
  public.fn_pr_close_when_delivered(), public.fn_production_dust_calc(),
  public.fn_production_exceptions_trigger(), public.fn_production_post_materials(),
  public.fn_production_recorded_by_stamp(), public.fn_staff_pin_off_when_inactive(),
  public.fn_waybill_client_site_block(), public.guard_lpo_md_decision(),
  public.realize_advance_repayments()
from authenticated;

-- 2. Role helpers: no PUBLIC; anon, authenticated, service_role keep explicit EXECUTE
revoke execute on function
  public.has_role(text), public.has_any_role(text[]), public.my_effective_roles()
from public;
alter function public.has_role(text)            set search_path = public, pg_temp;
alter function public.has_any_role(text[])      set search_path = public, pg_temp;
alter function public.my_effective_roles()      set search_path = public, pg_temp;

-- 3. Functions created later by postgres
alter default privileges for role postgres revoke execute on functions from public;
alter default privileges for role postgres in schema public revoke execute on functions from anon;
```

**After this change:**

| | Before | After |
| --- | --- | --- |
| SECURITY DEFINER functions executable by PUBLIC (any schema) | 29 | 0 |
| SD trigger functions executable by `anon` / `authenticated` | 26 / 40 | 0 / 0 (all 77: `postgres` and `service_role` only) |
| SD functions executable by `anon` | 29 | 3 (the helpers) |
| SD functions executable by `authenticated` | 145 (40 triggers + 3 helpers + 102) | 105 (3 helpers + 102) |
| Helper search paths | none / none / `public` | `public, pg_temp` × 3 |
| New function by `postgres`, any schema: PUBLIC EXECUTE | yes | no |
| New function by `postgres` in `public`: `anon` EXECUTE | yes | no (`authenticated`, `service_role` still yes) |
| New function by `postgres` in `storage`: `anon` EXECUTE | yes | **yes, unchanged** |
| Functions created by other roles (for example `supabase_admin`) | their own defaults | **unchanged** |

## Compatibility (will the current app still work?)

- **Triggers keep firing.** EXECUTE on a trigger function is checked at `CREATE TRIGGER` only. This is shown by test T6 and live by group C. Trigger functions can't be called directly, so nothing else uses these grants. A future migration that re-creates a trigger runs as `postgres`, which keeps EXECUTE.
- **Helpers.**
  - RLS policies are evaluated as the caller's role, `anon` or `authenticated`, and both keep explicit EXECUTE. 31 policies are `TO public` and call a helper, so `anon` must keep EXECUTE, and it does.
  - Storage applies `storage.objects` policies as the JWT role. All 7 that call a helper are `TO authenticated`.
  - Realtime: no table is in the `supabase_realtime` publication, and `realtime.messages` has no policies.
  - `service_role` keeps EXECUTE, and `postgres` owns the helpers.
  - The one SECURITY INVOKER function that calls a helper is `invoice_content_guard`, a trigger on `invoices`. It runs as the writer, who keeps EXECUTE. (`storage.protect_bucket_control_columns` matched a text search, but it calls `pg_has_role`, not our helpers.)
  - Pinning the search path changes no name resolution in the bodies (finding 5).
- **Defaults** affect only functions created later. AGENTS §7 already requires explicit grants (`revoke … from public, anon; grant … to authenticated`), so a compliant migration is unaffected. A future function that `anon` must call needs an explicit `grant … to anon`; AGENTS §7 will say so in v1.3.
- **What this change does not certify:** see "Open risks". It closes one identified route, a PUBLIC-only or app role attaching a SECURITY DEFINER *trigger* function to its own temp table, and it removes PUBLIC from the helpers.

## Tests (`docs/tasks/s4-hardening.test.sql`)

There are five `DO` blocks, each run on its own as `postgres`. In each block:

- a **precheck** aborts with `PRECHECK_FAILED` unless the live catalog matches the reviewed baseline: the exact group A and B name sets, 77 SD trigger functions, 29 PUBLIC-executable SD functions, the three helper configs, no global default entry, and `anon` in `postgres`'s `public` default;
- the **migration text is applied verbatim**, inside the block's transaction;
- checks run as the **real execution roles** (`SET LOCAL ROLE authenticated` / `anon`) with JWT claims, so RLS is enforced;
- every path ends in `raise exception` (`TEST_RESULTS …` or `TEST_FAILED …`), so the whole block, migration included, always rolls back. A failed assertion is collected and reported as `TEST_FAILED`.
- **Nothing outside the transaction is touched.** No sequence is used. No trigger on a real table fires, except none on `user_role_grants`, which has no triggers. No `net` call is made. The only real-table writes are two synthetic grant rows in block 2 (uuid ids), and they roll back.
- **Output** is counts, booleans, hashes and role labels only.

**Results, 17 Dec 2026** (blocks 1–4 were run before a fix to the failure-reporting lines, `array_append`, which only changes the failure path; block 5 was run with the final text; all five are re-run verbatim before applying):

| Block | What | Result |
| --- | --- | --- |
| 1 | E1 before: `authenticated` attaches group A (`fn_notify_lpo_new`) and group B (`fn_late_entry_check`) to its own temp table | **allowed** (the route is real) |
| 1 | E2 after: the same as `authenticated` (A, B) and as `anon` (A: `sync_expense_from_roster`) | **denied** ×3 |
| 1 | T1: SD functions with PUBLIC EXECUTE (any schema); SD triggers executable by `anon`/`authenticated`/PUBLIC-only; SD triggers executable by `postgres` and `service_role` | 0; 0; 77 |
| 1 | T2: helpers: no PUBLIC; `anon`, `authenticated` and `service_role` keep EXECUTE; `search_path=public, pg_temp` | all 3 as expected |
| 1 | T6: a SD trigger function that `authenticated` can't execute, insert as `authenticated` | fired (value 42) |
| 1 | T7: a function created after the change: PUBLIC / `anon` / `authenticated` / `service_role` | no / no / yes / yes |
| 2 | Helper results (`my_effective_roles`, plus `has_role` and `has_any_role` for each of 15 role names) for **every** user: 26 (15 active, 11 inactive), 3 with an active grant (one inactive), 1 with an expired grant (synthetic), 1 with a revoked grant, plus `anon`; before vs after | 27 identities, **identical** |
| 3–4 | RLS read results (row count or error code) on all 126 tables: the 125 `public` tables whose policies call a helper, plus `storage.objects`. Run as 13 identities: one active user for each of the 10 active roles (`md`, `ico`, `accountant`, `store_officer`, `logistics_manager`, `assistant_production_manager`, `staff`, `driver`, `kiosk_device`, `board_member`), a site-locked user, an active-grant holder and `anon`; before vs after | 13 identities, **identical** |
| 3–4 | Time per identity across the 126 tables, before vs after | within ±2% (for example `md` 689 vs 690 ms, `assistant_production_manager` 953 vs 939 ms); one outlier, the first identity measured, 1,163 vs 518 ms, consistent with cache warm-up |
| 5 | Apply, then the undo: ACL and search path of all 43 functions compared with the start; the precheck run again | **identical**; precheck **passes** |

**Not tested, and why:**
- **Write paths:** WITH CHECK policies use the same helpers, whose outputs are identical for every user (block 2), and the policy text is unchanged. So write decisions are identical by construction, but no write was exercised. The final role checks below exercise them.
- **Real API calls:** the connector bypasses PostgREST, so real API calls are untested (AGENTS §7).

## Undo (`docs/tasks/s4-hardening.undo.sql`)

- **What it is:** the exact inverse, with exact signatures, followed by a check that aborts the whole undo unless the reviewed baseline holds again. Block 5 proves it restores all 43 functions exactly.
- **It needs a separate, explicit MD go-ahead.** It restores the exposure this change closes. The `codex_reviewer` login stays switched off whatever happens.
- **Defaults:** reverting them doesn't change the ACL of any function created while the change was in force. Those are listed and decided on separately.
- **If functions were added since,** the check's counts are updated first, or it will (correctly) refuse.

## Affected roles (AGENTS §5)

**Equivalence argument.** An RLS decision depends on three things: the policy expression, which is unchanged; the helper outputs, which are identical for every user and `anon` (block 2); and the caller's role, which is unchanged. Blocks 3–4 confirm the read results end to end on 126 tables. Final checks with real work then cover writes and the real API.

All final checks are owned by the MD and use real work only. Each one is due within 2 working days of applying, and Claude records it on `NOW.md`.

| Group | Live | Tested before applying | Final check after applying |
| --- | --- | --- | --- |
| `md` | 1 | B2, B4 | MD, same day: dashboard; approve a payment request |
| `ico` | 1 | B2, B3 | the ICO: approve a request; work the follow-up list |
| `accountant` | 1 | B2, B3 | the accountant: payments and expenses screens |
| `store_officer` | 1 | B2, B4 | the store officer: a stock movement |
| `logistics_manager` | 1 | B2, B3 | the logistics manager: waybills or fleet |
| `assistant_production_manager` | 1 | B2, B4 | the APM: a production entry |
| `staff`, including site-locked site managers | 6 | B2, B3 (staff and site-locked) | the Kado and Life Camp site managers: the day's production and roster; a site attendance photo (Storage) |
| `driver` | 1 | B2, B4 | the driver: their normal screen |
| `kiosk_device` | 1 | B2, B4 | the attendance kiosk: next morning's check-ins (Claude confirms the punch count, read-only) |
| `board_member` | 1 | B2, B3 | rarely signs in: **the MD asks them to open the app, or accepts the risk in writing in the PR** |
| Inactive users | 11 | B2 | none: they can't sign in |
| Grant holders: active 3 users, expired (synthetic), revoked 1 | — | B2, B3 | covered by the holders' normal work |
| `anon` (sign-in page) | — | B2, B4 | the MD opens the sign-in page |
| `service_role` (edge functions, email) | — | unchanged grants | Claude, read-only: email outbox and edge function logs |
| `postgres` (10 cron jobs, all as `postgres`) | — | owner, unchanged | Claude, read-only: cron run results |
| `supabase_auth_admin` (`handle_new_auth_user`, group C) | — | not changed | none |
| Storage (7 helper policies on `storage.objects`, `TO authenticated`) | — | B3, B4 | a payment-request attachment or site photo in normal work |
| Realtime | — | not in use (no published tables, no `realtime.messages` policies) | none |

Claude also checks, read-only, on the day and the next morning: Postgres logs for `permission denied for function`, and the daily counts of notifications, email outbox and auto-posted expenses. Quiet logs alone don't prove an unexercised path works, which is why the checks above are named.

**If a row's check isn't done within 2 working days,** the task stays open, unless the MD accepts that row's risk in writing in the PR.

## Open risks after this change (not fixed here)

1. **`net` (finding 6).** Every login role, including `supabase_read_only_user`, can make web requests from the database and read or change pending requests and their headers. Only Supabase can revoke it, and the MD decides whether to ask Supabase support. Until then: **no new direct database login, and `codex_reviewer` stays off.** Claude recommends dropping it, as a separate MD decision. AGENTS §12 will say so in v1.3.
2. **SD functions callable by `authenticated` with a search path that doesn't end in `pg_temp`:**
   - 102 RPCs; 4 of the 148 have no path at all;
   - through PostgREST a caller can't create temporary objects, but a direct login with `authenticated` membership and TEMP could;
   - this is stage 2, with its own spec and go-ahead.
3. **TEMP.** It is still granted to PUBLIC, because revoking it needs explicit grants to about 13 platform roles whose use of it can't be tested from here. This change removes its use in the route above, but **it is not a certification of all roles or all routines.**
4. **ChatGPT's connector.** It is unchanged by the MD's decision of 17 Dec 2026: it still connects as `postgres` and is read-only by instruction only.
5. **RLS speed.** Policies call the helpers row by row, so one identity's pass over the 126 tables takes 0.5–1 s. This is an existing issue and a possible separate task.

## Gates

1. ChatGPT second review of this spec, the test file and the undo file (red list) → `VERDICT` on the spec commit.
2. The MD's go-ahead for migration `s4_public_exec_hardening`.
3. On the day: Claude re-runs blocks 1–5 verbatim, and all must pass. Then Claude applies the migration and re-checks the catalog read-only (T1, T2, T7 conditions).
4. A `db/s4-hardening` PR: the migration file byte-identical to the live migration (md5 checked), a master plan section, and AGENTS.md v1.3 (§7 on explicit `anon` grants; §12 on `net`/`cron`, no new logins and the step 3 decision).
5. ChatGPT review → the MD merges.
6. The final role checks above.

## Done when

- The live catalog matches the "After" table.
- Every final-check row is done, or accepted in writing by the MD.
- There are no `permission denied for function` errors since applying.
- The `db/` PR is merged, and `NOW.md` shows step 4 done.
