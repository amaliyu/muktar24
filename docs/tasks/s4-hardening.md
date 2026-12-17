# s4-hardening — what any database login gets by default

**Path:** red list (roles, grants, SECURITY DEFINER exposure; AGENTS.md §5)  
**Writer:** Claude (database) · **Reviewer:** ChatGPT, red-list second review before applying and on the `db/` PR · **Codex:** not needed (no app change)  
**Branch:** `task/s4-hardening` · **Spec commit:** stated in the review request

## Goal (MD's words)

Setup step 4 of the approved model (`docs/coordination/README.md` §11B–§11D, MD 17 Dec 2026): close the database exposure found on the `codex_reviewer` login, "the hardening in setup step 4", before any reviewer login is used again. The MD said yes to drafting this plan on 17 Dec 2026.

The aim is that a login with no grants of its own (anything that only inherits PUBLIC) can't run privileged functions, without changing how the app behaves for any role.

## What is exposed today (live, 17 Dec 2026, catalog reads only)

1. **29 SECURITY DEFINER functions are executable by PUBLIC**, all in `public`, all owned by `postgres`. No other schema has any.
   - 26 are trigger functions (group A below). Each also has explicit `anon` and `authenticated` EXECUTE.
   - 3 are the role helpers `has_role(text)`, `has_any_role(text[])` and `my_effective_roles()` (STABLE SQL). They also have explicit `anon`, `authenticated` and `service_role` EXECUTE.
2. **77 SECURITY DEFINER trigger functions exist in `public`:**
   - 26 have PUBLIC, `anon`, `authenticated`, `postgres` and `service_role` EXECUTE (group A);
   - 14 have `authenticated`, `postgres` and `service_role` (group B);
   - 37 have only `postgres` and `service_role` (group C).

   Group C triggers fire on app writes every day. In the last 14 days, for example, there were 81 `stock_movements` rows (`fn_stock_ledger_apply`, `fn_fill_site_id`) and 46 `daily_roster` rows. PostgreSQL checks EXECUTE on a trigger function only when the trigger is created, not when it fires.
3. **Role helper search paths:**
   - `has_any_role` and `my_effective_roles` have no `search_path`;
   - `has_role` has `search_path=public` without `pg_temp` last. When `pg_temp` isn't listed, it is searched first for tables.
   - Their bodies use only `user_profiles` and `user_role_grants` (in `public`), `auth.uid()` (qualified) and `now()`/`any()` (from `pg_catalog`).
4. **Functions created later:**
   - PostgreSQL's built-in default gives PUBLIC EXECUTE on every new function;
   - the `public` schema default for objects created by `postgres` also gives `anon` EXECUTE.
5. **Platform-owned, not fixable as `postgres`:**
   - the schema `net`, its functions (`http_post`, `http_get`, …), the tables `net.http_request_queue` and `net._http_response` and the sequence `net.http_request_queue_id_seq` are owned by `supabase_admin`, and PUBLIC's grants on them come from `supabase_admin`. `postgres` holds no grant option on `net`, so it can't revoke them;
   - `cron.schedule`/`cron.unschedule` PUBLIC EXECUTE also comes from `supabase_admin`. It is unusable anyway, because PUBLIC has no USAGE on the `cron` schema.

   The consequence: any login role, including `supabase_read_only_user`, can call `net.http_post` and read or change pending web requests and their responses. Pending requests include their headers.
6. **TEMP:** PUBLIC has TEMP on the database, granted by `postgres`, so it can be revoked. After this change, a PUBLIC-only login has no privileged function left whose search path a temporary object could hijack. TEMP therefore stops being an escalation route and is deferred (see Out of scope).
7. **The other 225 SECURITY DEFINER functions** use `search_path=public` (215), `public, extensions` (2) or `public, auth` (1); 7 have none. None is executable by PUBLIC or `anon`. A PostgREST caller can't create temporary objects. They are deferred to stage 2 (defence in depth).

## Database change

Migration `s4_public_exec_hardening`, to be applied with `apply_migration` after the MD's go-ahead. Everything is GRANT/REVOKE/ALTER on functions and default privileges; no table, row or policy changes.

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

After this, all 77 SECURITY DEFINER trigger functions are executable only by `postgres` and `service_role`, and no SECURITY DEFINER function in any schema is executable by PUBLIC.

## Compatibility (will the current app still work?)

- **Triggers keep firing.** EXECUTE on a trigger function is checked at `CREATE TRIGGER`, not when it fires. This is proven in the dry run (T6) and shown live by group C. Trigger functions can't be called directly, so nothing else uses these grants. A future migration that re-creates a trigger runs as `postgres`, which keeps EXECUTE.
- **Role helpers.** RLS policies are evaluated as `anon` or `authenticated`, which keep explicit EXECUTE. This covers PostgREST and Storage/Realtime, which switch to the caller's JWT role. `service_role` keeps EXECUTE and `postgres` owns the helpers. Pinning the search path doesn't change name resolution for any of their references (see finding 3). In the dry run, helper results and RLS row counts were identical before and after (T3–T5).
- **Defaults** affect only functions created after this change. AGENTS §7 already requires explicit grants (`revoke … from public, anon; grant … to authenticated`), so nothing changes for a migration that follows it. A future function that `anon` must call needs an explicit `grant … to anon`; AGENTS §7 will say so in v1.3.
- **Speed.** In 120 RLS-filtered counts as an accountant, before vs after was 5,934 ms vs 5,988 ms (+0.9%, within noise).

## Tests (dry run, 17 Dec 2026, one `DO` block ending in `raise exception 'TEST_RESULTS %'`, so nothing was kept)

Nothing survives the rollback: no sequences, no `net` calls and no outside effects. The probe objects were created inside the transaction.

| # | Check | Before | After |
| --- | --- | --- | --- |
| T1 | EXECUTE on the 40 functions: `codex_reviewer` / `anon` / `authenticated` / `service_role` | 26 / 26 / 40 / — | 0 / 0 / 0 / 40 |
| T1 | SECURITY DEFINER trigger functions in `public` executable by `authenticated` or a PUBLIC-only role | — | 0 |
| T1 | SECURITY DEFINER functions in any schema with PUBLIC EXECUTE | 29 | 0 |
| T2 | Helpers executable by `codex_reviewer` / `anon` / `authenticated` | 3 / 3 / 3 | 0 / 3 / 3; all three `search_path=public, pg_temp` |
| T3 | As the MD: `has_any_role('{md}')`, `has_role('md')`, `'md' = any(my_effective_roles())` | true, true, true | true, true, true |
| T4 | As an accountant: `has_any_role('{md}')`; effective roles; RLS row counts on `stock_movements`, `daily_roster_entries`, `expenses`, `attendance` | false; `{accountant}`; 975 / 1156 / 719 / 1 | identical |
| T5 | As `anon`: `has_any_role('{md}')`; `my_effective_roles()` | — | false; `{}` |
| T6 | Probe: a SECURITY DEFINER trigger function with no `authenticated` EXECUTE, on a probe table, insert as `authenticated` | — | trigger fired (value set to 42); `authenticated` can't execute it |
| T7 | A new function created after the change: PUBLIC / `anon` / `authenticated` EXECUTE | — | no / no / yes |
| T8 | Timing, 120 counts as the accountant | 5,934 ms | 5,988 ms |

Before applying, the same block is run again on the day, and the live outputs above are compared.

## Undo (exact inverse)

```sql
grant execute on function <the 26 in 1a> to public, anon, authenticated;
grant execute on function <the 14 in 1b> to authenticated;
grant execute on function public.has_role(text), public.has_any_role(text[]), public.my_effective_roles() to public;
alter function public.has_role(text) set search_path = public;
alter function public.has_any_role(text[]) reset search_path;
alter function public.my_effective_roles() reset search_path;
alter default privileges for role postgres grant execute on functions to public;
alter default privileges for role postgres in schema public grant execute on functions to anon;
```

## Affected-role checks (AGENTS §5)

- **Affected roles:** `anon` and `authenticated`, which means every app role. `service_role` and `postgres` are unchanged.
- **Before applying:** rolled-back tests as the MD, an accountant and `anon` (T3–T5) were done in the dry run, and are repeated on the day.
- **Final role check after applying.** The owner is the MD, and it uses real work only:
  - the MD uses the dashboard and approves a payment request;
  - the ICO (Kayode) approves a request and works the follow-up list;
  - the site managers record the day's production and roster.

  The same day and the next morning, Claude checks read-only that the Postgres logs show no `permission denied for function`. Claude also checks that notifications, the email outbox and expense syncing keep their usual daily counts.
- **If a role can't be checked:** the task is `blocked` unless the MD accepts that in writing.

## Out of scope / not changed

- **`net` and `cron` PUBLIC grants (finding 5).** They are platform-owned. Only Supabase (support) can revoke them, and the MD decides whether to ask. **Until they're gone, no new direct database login is safe, and that includes switching `codex_reviewer` back on.** AGENTS §12 will say so in v1.3. Claude recommends dropping `codex_reviewer` later, as a separate MD decision.
- **TEMP (finding 6).** Revoking it from PUBLIC needs explicit TEMP grants to about 13 Supabase platform roles, and their use of TEMP can't be tested from here. After this change it no longer opens an escalation route, so it is deferred.
- **The other 225 SECURITY DEFINER search paths (finding 7).** Stage 2, with its own spec and go-ahead.
- **ChatGPT's connector:** unchanged, by the MD's decision on 17 Dec 2026. It still runs as `postgres` and is read-only by instruction only.
- **RLS speed.** Policies call the helpers row by row, so a count on about 1,000 rows takes about 50 ms. This is an existing issue and a possible separate task.
- No table, row, policy, RPC body or app change.

## Gates

1. ChatGPT second review of this spec (red list) → `VERDICT` on the spec commit.
2. The MD's go-ahead for migration `s4_public_exec_hardening`.
3. Claude re-runs the dry run on the day, applies the migration, and re-checks the catalog (T1, T2, T7).
4. A `db/s4-hardening` PR: the file is byte-identical to the live migration (md5 checked), with a master plan section and AGENTS.md v1.3 (§7 note on `anon` grants, §12 on platform-owned `net`/`cron` and no new logins, and the step 3 decision).
5. ChatGPT review → the MD merges.
6. The read-only production check (Affected-role checks).

## Done when

- The live catalog matches the "After" column.
- There are no `permission denied for function` errors in the 24 hours after applying, and notifications, the email outbox and expense syncing run normally.
- The `db/` PR is merged, and `NOW.md` shows step 4 done.
