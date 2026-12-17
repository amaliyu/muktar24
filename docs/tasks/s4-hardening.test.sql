-- s4-hardening.test.sql — rolled-back tests for docs/tasks/s4-hardening.md
--
-- Run each DO block on its own (as postgres, through the Supabase connector).
-- Every block:
--   * stops with PRECHECK_FAILED if the live catalog no longer matches the reviewed baseline;
--   * applies the migration text verbatim inside its own transaction;
--   * switches to the real execution roles (SET LOCAL ROLE authenticated / anon) with JWT claims,
--     so RLS is enforced (postgres's BYPASSRLS is not in effect while those roles are set);
--   * ends with RAISE EXCEPTION ('TEST_RESULTS …' or 'TEST_FAILED …') on every path,
--     so the whole transaction, including the migration, always rolls back.
-- Nothing outside the transaction is touched: no sequence is used (the probe table has no
-- default; user_role_grants ids are gen_random_uuid()), no trigger on a real table fires
-- (user_role_grants has none), and no pg_net call is made. The only real-table writes are two
-- synthetic grant rows in block 2, which roll back with it. Temporary tables are ON COMMIT DROP.
-- Output contains counts, booleans, hashes and role labels only — no ids, names or business rows.
-- =====================================================================
-- Block 1 of 5: catalog after the change, the trigger-binding route,
-- trigger firing, and defaults for new functions
-- =====================================================================
do $$
declare
  grp_a text[] := array['create_expense_on_disbursement','daily_roster_audit_stamp','fn_block_handover_transport_check',
    'fn_handover_breakage_sync','fn_handover_cure_check','fn_handover_cure_follow_up','fn_handover_exceptions_trigger',
    'fn_notification_email_alert','fn_notify_ico_new_payment_request','fn_notify_lpo_decision','fn_notify_lpo_new',
    'fn_notify_payment_request','fn_notify_schedule_decision','fn_notify_schedule_new','fn_notify_weekly_payroll',
    'fn_payment_request_default_client_fund','fn_pr_own_account_closed','fn_site_auto_batch_damage',
    'fn_site_auto_batch_production','fn_warning_follow_up_comment','fn_warning_follow_up_status','log_staff_role_change',
    'log_stock_movement_change','sync_expense_from_loading','sync_expense_from_roster','sync_expenses_from_payroll_run'];
  grp_b text[] := array['apply_leave_balance_usage','fn_assigned_site_check','fn_assigned_site_stamp','fn_late_entry_check',
    'fn_late_entry_log','fn_pr_close_when_delivered','fn_production_dust_calc','fn_production_exceptions_trigger',
    'fn_production_post_materials','fn_production_recorded_by_stamp','fn_staff_pin_off_when_inactive',
    'fn_waybill_client_site_block','guard_lpo_md_decision','realize_advance_repayments'];
  helpers regprocedure[] := array['public.has_role(text)','public.has_any_role(text[])','public.my_effective_roles()']::regprocedure[];
  fails text[] := '{}';
  r jsonb := '{}';
  n int;
  res text;
begin
  -- PRECHECK: stop unless the live catalog still matches the reviewed baseline (17 Dec 2026)
  if (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                      where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_a) x)
     or (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and has_function_privilege('authenticated', p.oid, 'EXECUTE')
          and not exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                          where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_b) x)
     or (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
          and p.prorettype = 'trigger'::regtype) <> 77
     or (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where p.prosecdef and s.nspname not in ('pg_catalog', 'information_schema')
            and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                        where a.grantee = 0 and a.privilege_type = 'EXECUTE')) <> 29
     or (select proconfig::text from pg_proc where oid = 'public.has_role(text)'::regprocedure) is distinct from '{search_path=public}'
     or (select proconfig from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure) is not null
     or (select proconfig from pg_proc where oid = 'public.my_effective_roles()'::regprocedure) is not null
     or exists (select 1 from pg_default_acl where defaclrole = 'postgres'::regrole and defaclnamespace = 0 and defaclobjtype = 'f')
     or not exists (select 1 from pg_default_acl d, aclexplode(d.defaclacl) a
                    where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'public'::regnamespace
                      and d.defaclobjtype = 'f' and a.grantee = 'anon'::regrole)
  then
    raise exception 'PRECHECK_FAILED: live catalog differs from the reviewed baseline; nothing tested';
  end if;

  -- E1 (before): can authenticated / anon bind a SECURITY DEFINER trigger function to their own temp table?
  --   Creating the trigger only checks EXECUTE; nothing fires.
  set local role authenticated;
  create temp table s4_e_auth_before (x int) on commit drop;
  begin
    create trigger s4_t before insert on pg_temp.s4_e_auth_before for each row execute function public.fn_notify_lpo_new();
    res := 'allowed';
  exception when insufficient_privilege then res := 'denied';
  end;
  r := r || jsonb_build_object('E1_before_authenticated_groupA', res);
  begin
    create trigger s4_t2 before insert on pg_temp.s4_e_auth_before for each row execute function public.fn_late_entry_check();
    res := 'allowed';
  exception when insufficient_privilege then res := 'denied';
  end;
  r := r || jsonb_build_object('E1_before_authenticated_groupB', res);
  reset role;

  -- APPLY: the migration, verbatim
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

  -- T1: SECURITY DEFINER exposure after the change
  select count(*) into n from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where p.prosecdef and s.nspname not in ('pg_catalog', 'information_schema')
     and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                 where a.grantee = 0 and a.privilege_type = 'EXECUTE');
  r := r || jsonb_build_object('T1_sd_public_exec_any_schema', n);
  if n <> 0 then fails := array_append(fails, 'T1 PUBLIC still executes a SECURITY DEFINER function'::text); end if;

  select count(*) into n from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
     and (has_function_privilege('anon', p.oid, 'EXECUTE') or has_function_privilege('authenticated', p.oid, 'EXECUTE')
          or has_function_privilege('codex_reviewer', p.oid, 'EXECUTE'));
  r := r || jsonb_build_object('T1_sd_triggers_exec_by_anon_auth_or_public_only_role', n);
  if n <> 0 then fails := array_append(fails, 'T1 a SECURITY DEFINER trigger function is still executable by anon/authenticated/PUBLIC'::text); end if;

  select count(*) into n from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
     and has_function_privilege('service_role', p.oid, 'EXECUTE') and has_function_privilege('postgres', p.oid, 'EXECUTE');
  r := r || jsonb_build_object('T1_sd_triggers_exec_by_postgres_and_service_role', n);
  if n <> 77 then fails := array_append(fails, 'T1 postgres/service_role lost EXECUTE on a trigger function'::text); end if;

  -- T2: helpers
  select count(*) into n from unnest(helpers) h
   where exists (select 1 from aclexplode((select proacl from pg_proc where oid = h)) a where a.grantee = 0)
      or not has_function_privilege('anon', h, 'EXECUTE')
      or not has_function_privilege('authenticated', h, 'EXECUTE')
      or not has_function_privilege('service_role', h, 'EXECUTE')
      or has_function_privilege('codex_reviewer', h, 'EXECUTE')
      or (select proconfig::text from pg_proc where oid = h) is distinct from '{"search_path=public, pg_temp"}';
  r := r || jsonb_build_object('T2_helpers_not_as_expected', n);
  if n <> 0 then fails := array_append(fails, 'T2 helper grants or search_path not as expected'::text); end if;

  -- E2 (after): the same binding must now be refused, for authenticated and anon
  set local role authenticated;
  create temp table s4_e_auth_after (x int) on commit drop;
  begin
    create trigger s4_t before insert on pg_temp.s4_e_auth_after for each row execute function public.fn_notify_lpo_new();
    res := 'allowed';
  exception when insufficient_privilege then res := 'denied';
  end;
  r := r || jsonb_build_object('E2_after_authenticated_groupA', res);
  if res <> 'denied' then fails := array_append(fails, 'E2 authenticated can still bind a group A function'::text); end if;
  begin
    create trigger s4_t2 before insert on pg_temp.s4_e_auth_after for each row execute function public.fn_late_entry_check();
    res := 'allowed';
  exception when insufficient_privilege then res := 'denied';
  end;
  r := r || jsonb_build_object('E2_after_authenticated_groupB', res);
  if res <> 'denied' then fails := array_append(fails, 'E2 authenticated can still bind a group B function'::text); end if;
  reset role;
  set local role anon;
  create temp table s4_e_anon_after (x int) on commit drop;
  begin
    create trigger s4_t before insert on pg_temp.s4_e_anon_after for each row execute function public.sync_expense_from_roster();
    res := 'allowed';
  exception when insufficient_privilege then res := 'denied';
  end;
  r := r || jsonb_build_object('E2_after_anon_groupA', res);
  if res <> 'denied' then fails := array_append(fails, 'E2 anon can still bind a group A function'::text); end if;
  reset role;

  -- T6: a SECURITY DEFINER trigger function the writer cannot EXECUTE still fires
  create table public.s4_probe (x int);
  create function public.s4_probe_trg() returns trigger language plpgsql security definer
    set search_path = public, pg_temp as $f$ begin new.x := 42; return new; end $f$;
  revoke execute on function public.s4_probe_trg() from public, anon, authenticated;
  create trigger s4_probe_t before insert on public.s4_probe for each row execute function public.s4_probe_trg();
  grant insert, select on public.s4_probe to authenticated;
  set local role authenticated;
  insert into public.s4_probe values (1);
  select x into n from public.s4_probe;
  r := r || jsonb_build_object('T6_fired_as_authenticated', n = 42,
                               'T6_authenticated_can_execute', has_function_privilege('public.s4_probe_trg()', 'EXECUTE'));
  reset role;
  if n is distinct from 42 then fails := array_append(fails, 'T6 trigger did not fire for a writer without EXECUTE'::text); end if;

  -- T7: a function created after the change
  create function public.s4_probe_fn() returns int language sql as $f$ select 1 $f$;
  r := r || jsonb_build_object(
    'T7_public', exists (select 1 from aclexplode((select proacl from pg_proc where oid = 'public.s4_probe_fn()'::regprocedure)) a where a.grantee = 0),
    'T7_anon', has_function_privilege('anon', 'public.s4_probe_fn()', 'EXECUTE'),
    'T7_authenticated', has_function_privilege('authenticated', 'public.s4_probe_fn()', 'EXECUTE'),
    'T7_service_role', has_function_privilege('service_role', 'public.s4_probe_fn()', 'EXECUTE'));
  if (r->>'T7_public')::boolean or (r->>'T7_anon')::boolean
     or not (r->>'T7_authenticated')::boolean or not (r->>'T7_service_role')::boolean then
    fails := array_append(fails, 'T7 defaults for new functions not as expected'::text);
  end if;

  -- The before-state must have shown the exposure, or the after-state proves nothing
  if r->>'E1_before_authenticated_groupA' <> 'allowed' or r->>'E1_before_authenticated_groupB' <> 'allowed' then
    fails := array_append(fails, 'E1 the before-state did not show the binding route'::text);
  end if;

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;

-- =====================================================================
-- Block 2 of 5: helper results for EVERY user (active, inactive, with
-- active / expired / revoked grants) and for anon, before vs after
-- =====================================================================
do $$
declare
  grp_a text[] := array['create_expense_on_disbursement','daily_roster_audit_stamp','fn_block_handover_transport_check',
    'fn_handover_breakage_sync','fn_handover_cure_check','fn_handover_cure_follow_up','fn_handover_exceptions_trigger',
    'fn_notification_email_alert','fn_notify_ico_new_payment_request','fn_notify_lpo_decision','fn_notify_lpo_new',
    'fn_notify_payment_request','fn_notify_schedule_decision','fn_notify_schedule_new','fn_notify_weekly_payroll',
    'fn_payment_request_default_client_fund','fn_pr_own_account_closed','fn_site_auto_batch_damage',
    'fn_site_auto_batch_production','fn_warning_follow_up_comment','fn_warning_follow_up_status','log_staff_role_change',
    'log_stock_movement_change','sync_expense_from_loading','sync_expense_from_roster','sync_expenses_from_payroll_run'];
  grp_b text[] := array['apply_leave_balance_usage','fn_assigned_site_check','fn_assigned_site_stamp','fn_late_entry_check',
    'fn_late_entry_log','fn_pr_close_when_delivered','fn_production_dust_calc','fn_production_exceptions_trigger',
    'fn_production_post_materials','fn_production_recorded_by_stamp','fn_staff_pin_off_when_inactive',
    'fn_waybill_client_site_block','guard_lpo_md_decision','realize_advance_repayments'];
  helpers regprocedure[] := array['public.has_role(text)','public.has_any_role(text[])','public.my_effective_roles()']::regprocedure[];
  fails text[] := '{}';
  r jsonb := '{}';
  roles text[];
  u record;
  rl text;
  line text;
  acc_before text := '';
  acc_after text := '';
  pass int;
begin
  -- PRECHECK: stop unless the live catalog still matches the reviewed baseline (17 Dec 2026)
  if (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                      where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_a) x)
     or (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and has_function_privilege('authenticated', p.oid, 'EXECUTE')
          and not exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                          where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_b) x)
     or (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
          and p.prorettype = 'trigger'::regtype) <> 77
     or (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where p.prosecdef and s.nspname not in ('pg_catalog', 'information_schema')
            and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                        where a.grantee = 0 and a.privilege_type = 'EXECUTE')) <> 29
     or (select proconfig::text from pg_proc where oid = 'public.has_role(text)'::regprocedure) is distinct from '{search_path=public}'
     or (select proconfig from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure) is not null
     or (select proconfig from pg_proc where oid = 'public.my_effective_roles()'::regprocedure) is not null
     or exists (select 1 from pg_default_acl where defaclrole = 'postgres'::regrole and defaclnamespace = 0 and defaclobjtype = 'f')
     or not exists (select 1 from pg_default_acl d, aclexplode(d.defaclacl) a
                    where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'public'::regnamespace
                      and d.defaclobjtype = 'f' and a.grantee = 'anon'::regrole)
  then
    raise exception 'PRECHECK_FAILED: live catalog differs from the reviewed baseline; nothing tested';
  end if;

  -- every role name the app or data knows, so has_role/has_any_role are asked about each
  select array_agg(distinct x order by x) into roles from (
    select role as x from public.user_profiles
    union select role from public.user_role_grants
    union select unnest(array['md','ico','accountant','hr_officer','production_manager','assistant_production_manager',
                              'logistics_manager','store_officer','bdm','marketer','board_member','driver','staff',
                              'kiosk_device','investor'])) s;

  -- Synthetic cases, rolled back with the block (uuid ids, no triggers on user_role_grants):
  -- an expired grant on an active user and an active grant on an inactive user, so those
  -- groups are tested even where live data has none.
  insert into public.user_role_grants (user_id, role, expires_at, reason)
    select id, 'marketer', now() - interval '1 day', 's4 test, rolled back' from public.user_profiles
     where is_active and role <> 'md' order by created_at limit 1;
  insert into public.user_role_grants (user_id, role, reason)
    select id, 'marketer', 's4 test, rolled back' from public.user_profiles
     where not is_active order by created_at limit 1;

  -- equivalence groups covered (counts only, no identifiers)
  select jsonb_build_object(
    'users_total', count(*),
    'active', count(*) filter (where p.is_active),
    'inactive', count(*) filter (where not p.is_active),
    'with_active_grant', count(*) filter (where exists (select 1 from public.user_role_grants g where g.user_id = p.id
        and g.revoked_at is null and (g.expires_at is null or g.expires_at > now()))),
    'with_expired_grant', count(*) filter (where exists (select 1 from public.user_role_grants g where g.user_id = p.id
        and g.revoked_at is null and g.expires_at <= now())),
    'with_revoked_grant', count(*) filter (where exists (select 1 from public.user_role_grants g where g.user_id = p.id
        and g.revoked_at is not null)),
    'roles_asked', cardinality(roles))
  into r from public.user_profiles p;

  for pass in 1..2 loop
    if pass = 2 then
      -- APPLY: the migration, verbatim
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
    end if;
    for u in select id from public.user_profiles order by id loop
      perform set_config('request.jwt.claims', json_build_object('sub', u.id, 'role', 'authenticated')::text, true);
      set local role authenticated;
      line := coalesce((select string_agg(x, ',' order by x) from unnest(public.my_effective_roles()) x), '<none>')
              || '|' || public.has_any_role(roles)::text;
      foreach rl in array roles loop
        line := line || '|' || public.has_role(rl)::text || public.has_any_role(array[rl])::text;
      end loop;
      reset role;
      if pass = 1 then acc_before := acc_before || md5(line); else acc_after := acc_after || md5(line); end if;
    end loop;
    -- anon (no user)
    perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
    set local role anon;
    line := coalesce(array_to_string(public.my_effective_roles(), ','), '<null>') || '|' || public.has_any_role(roles)::text
            || '|' || public.has_role('md')::text;
    reset role;
    if pass = 1 then acc_before := acc_before || md5(line); else acc_after := acc_after || md5(line); end if;
  end loop;

  r := r || jsonb_build_object('helper_results_identical', md5(acc_before) = md5(acc_after),
                               'identities_checked', length(acc_before) / 32);
  if md5(acc_before) <> md5(acc_after) then fails := array_append(fails, 'helper results changed for at least one user or anon'::text); end if;

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;

-- =====================================================================
-- Block 3 of 5: RLS read results as real app identities, before vs after
--   Identities: one active user per active role, a site-locked user, a user with an
--   active role grant, and anon. Split over blocks 3 and 4 to stay under the
--   2-minute statement timeout (this block: part 1 of 2).
--   Tables: every public table with a policy that calls a helper, plus storage.objects.
-- =====================================================================
do $$
declare
  grp_a text[] := array['create_expense_on_disbursement','daily_roster_audit_stamp','fn_block_handover_transport_check',
    'fn_handover_breakage_sync','fn_handover_cure_check','fn_handover_cure_follow_up','fn_handover_exceptions_trigger',
    'fn_notification_email_alert','fn_notify_ico_new_payment_request','fn_notify_lpo_decision','fn_notify_lpo_new',
    'fn_notify_payment_request','fn_notify_schedule_decision','fn_notify_schedule_new','fn_notify_weekly_payroll',
    'fn_payment_request_default_client_fund','fn_pr_own_account_closed','fn_site_auto_batch_damage',
    'fn_site_auto_batch_production','fn_warning_follow_up_comment','fn_warning_follow_up_status','log_staff_role_change',
    'log_stock_movement_change','sync_expense_from_loading','sync_expense_from_roster','sync_expenses_from_payroll_run'];
  grp_b text[] := array['apply_leave_balance_usage','fn_assigned_site_check','fn_assigned_site_stamp','fn_late_entry_check',
    'fn_late_entry_log','fn_pr_close_when_delivered','fn_production_dust_calc','fn_production_exceptions_trigger',
    'fn_production_post_materials','fn_production_recorded_by_stamp','fn_staff_pin_off_when_inactive',
    'fn_waybill_client_site_block','guard_lpo_md_decision','realize_advance_repayments'];
  helpers regprocedure[] := array['public.has_role(text)','public.has_any_role(text[])','public.my_effective_roles()']::regprocedure[];
  fails text[] := '{}';
  r jsonb := '{}';
  ids jsonb;
  ident jsonb;
  tbls text[];
  tb text;
  k int := 0;
  n bigint;
  line text;
  before_h jsonb := '{}';
  after_h jsonb := '{}';
  t0 timestamptz;
  ms jsonb := '{}';
  pass int;
  label text;
begin
  -- PRECHECK: stop unless the live catalog still matches the reviewed baseline (17 Dec 2026)
  if (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                      where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_a) x)
     or (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and has_function_privilege('authenticated', p.oid, 'EXECUTE')
          and not exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                          where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_b) x)
     or (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
          and p.prorettype = 'trigger'::regtype) <> 77
     or (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where p.prosecdef and s.nspname not in ('pg_catalog', 'information_schema')
            and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                        where a.grantee = 0 and a.privilege_type = 'EXECUTE')) <> 29
     or (select proconfig::text from pg_proc where oid = 'public.has_role(text)'::regprocedure) is distinct from '{search_path=public}'
     or (select proconfig from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure) is not null
     or (select proconfig from pg_proc where oid = 'public.my_effective_roles()'::regprocedure) is not null
     or exists (select 1 from pg_default_acl where defaclrole = 'postgres'::regrole and defaclnamespace = 0 and defaclobjtype = 'f')
     or not exists (select 1 from pg_default_acl d, aclexplode(d.defaclacl) a
                    where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'public'::regnamespace
                      and d.defaclobjtype = 'f' and a.grantee = 'anon'::regrole)
  then
    raise exception 'PRECHECK_FAILED: live catalog differs from the reviewed baseline; nothing tested';
  end if;

  select array_agg(format('%I.%I', s.nspname, c.relname) order by s.nspname, c.relname) into tbls
    from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where (s.nspname = 'public' and c.oid in (select polrelid from pg_policy
            where coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')
                  ~ '(has_any_role|has_role|my_effective_roles)\s*\(')
         ) or (s.nspname = 'storage' and c.relname = 'objects');

  -- identities (ids stay inside the block; only labels are reported)
  select jsonb_agg(x order by x->>'label') into ids from (
    select jsonb_build_object('label', 'role:' || p.role, 'sub', (array_agg(p.id order by p.created_at))[1]) x
      from public.user_profiles p where p.is_active group by p.role
    union all
    select jsonb_build_object('label', 'site_locked_user', 'sub', (array_agg(p.id order by p.created_at))[1])
      from public.user_profiles p where p.is_active and p.assigned_site_id is not null
    union all
    select jsonb_build_object('label', 'active_grant_holder', 'sub', (array_agg(g.user_id order by g.granted_at))[1])
      from public.user_role_grants g join public.user_profiles p on p.id = g.user_id
     where p.is_active and g.revoked_at is null and (g.expires_at is null or g.expires_at > now())
    union all
    select jsonb_build_object('label', 'anon', 'sub', null)) s
   where x->>'label' = 'anon' or x->>'sub' is not null;

  for pass in 1..2 loop
    if pass = 2 then
      -- APPLY: the migration, verbatim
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
    end if;
    k := 0;
    for ident in select * from jsonb_array_elements(ids) loop
      k := k + 1;
      continue when k % 2 <> 1;
      label := ident->>'label';
      if label = 'anon' then
        perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
        set local role anon;
      else
        perform set_config('request.jwt.claims', json_build_object('sub', ident->>'sub', 'role', 'authenticated')::text, true);
        set local role authenticated;
      end if;
      line := '';
      t0 := clock_timestamp();
      foreach tb in array tbls loop
        begin
          execute 'select count(*) from ' || tb into n;
          line := line || tb || '=' || n || ';';
        exception when others then
          line := line || tb || '=ERR:' || sqlstate || ';';
        end;
      end loop;
      reset role;
      if pass = 1 then
        before_h := before_h || jsonb_build_object(label, md5(line));
        ms := ms || jsonb_build_object(label, jsonb_build_object('before_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)));
      else
        after_h := after_h || jsonb_build_object(label, md5(line));
        ms := jsonb_set(ms, array[label, 'after_ms'], to_jsonb(round(extract(epoch from clock_timestamp() - t0) * 1000)));
      end if;
    end loop;
  end loop;

  r := jsonb_build_object('tables_per_identity', cardinality(tbls),
                          'identities', (select jsonb_agg(key order by key) from jsonb_object_keys(before_h) key),
                          'identical', before_h = after_h,
                          'changed', (select jsonb_agg(key) from jsonb_each_text(before_h) b where b.value is distinct from after_h->>b.key),
                          'timing', ms);
  if before_h <> after_h then fails := array_append(fails, 'RLS read results changed for an identity'::text); end if;

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;

-- =====================================================================
-- Block 4 of 5: RLS read results as real app identities, before vs after
--   Identities: one active user per active role, a site-locked user, a user with an
--   active role grant, and anon. Split over blocks 3 and 4 to stay under the
--   2-minute statement timeout (this block: part 2 of 2).
--   Tables: every public table with a policy that calls a helper, plus storage.objects.
-- =====================================================================
do $$
declare
  grp_a text[] := array['create_expense_on_disbursement','daily_roster_audit_stamp','fn_block_handover_transport_check',
    'fn_handover_breakage_sync','fn_handover_cure_check','fn_handover_cure_follow_up','fn_handover_exceptions_trigger',
    'fn_notification_email_alert','fn_notify_ico_new_payment_request','fn_notify_lpo_decision','fn_notify_lpo_new',
    'fn_notify_payment_request','fn_notify_schedule_decision','fn_notify_schedule_new','fn_notify_weekly_payroll',
    'fn_payment_request_default_client_fund','fn_pr_own_account_closed','fn_site_auto_batch_damage',
    'fn_site_auto_batch_production','fn_warning_follow_up_comment','fn_warning_follow_up_status','log_staff_role_change',
    'log_stock_movement_change','sync_expense_from_loading','sync_expense_from_roster','sync_expenses_from_payroll_run'];
  grp_b text[] := array['apply_leave_balance_usage','fn_assigned_site_check','fn_assigned_site_stamp','fn_late_entry_check',
    'fn_late_entry_log','fn_pr_close_when_delivered','fn_production_dust_calc','fn_production_exceptions_trigger',
    'fn_production_post_materials','fn_production_recorded_by_stamp','fn_staff_pin_off_when_inactive',
    'fn_waybill_client_site_block','guard_lpo_md_decision','realize_advance_repayments'];
  helpers regprocedure[] := array['public.has_role(text)','public.has_any_role(text[])','public.my_effective_roles()']::regprocedure[];
  fails text[] := '{}';
  r jsonb := '{}';
  ids jsonb;
  ident jsonb;
  tbls text[];
  tb text;
  k int := 0;
  n bigint;
  line text;
  before_h jsonb := '{}';
  after_h jsonb := '{}';
  t0 timestamptz;
  ms jsonb := '{}';
  pass int;
  label text;
begin
  -- PRECHECK: stop unless the live catalog still matches the reviewed baseline (17 Dec 2026)
  if (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                      where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_a) x)
     or (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and has_function_privilege('authenticated', p.oid, 'EXECUTE')
          and not exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                          where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_b) x)
     or (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
          and p.prorettype = 'trigger'::regtype) <> 77
     or (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where p.prosecdef and s.nspname not in ('pg_catalog', 'information_schema')
            and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                        where a.grantee = 0 and a.privilege_type = 'EXECUTE')) <> 29
     or (select proconfig::text from pg_proc where oid = 'public.has_role(text)'::regprocedure) is distinct from '{search_path=public}'
     or (select proconfig from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure) is not null
     or (select proconfig from pg_proc where oid = 'public.my_effective_roles()'::regprocedure) is not null
     or exists (select 1 from pg_default_acl where defaclrole = 'postgres'::regrole and defaclnamespace = 0 and defaclobjtype = 'f')
     or not exists (select 1 from pg_default_acl d, aclexplode(d.defaclacl) a
                    where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'public'::regnamespace
                      and d.defaclobjtype = 'f' and a.grantee = 'anon'::regrole)
  then
    raise exception 'PRECHECK_FAILED: live catalog differs from the reviewed baseline; nothing tested';
  end if;

  select array_agg(format('%I.%I', s.nspname, c.relname) order by s.nspname, c.relname) into tbls
    from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where (s.nspname = 'public' and c.oid in (select polrelid from pg_policy
            where coalesce(pg_get_expr(polqual, polrelid), '') || coalesce(pg_get_expr(polwithcheck, polrelid), '')
                  ~ '(has_any_role|has_role|my_effective_roles)\s*\(')
         ) or (s.nspname = 'storage' and c.relname = 'objects');

  -- identities (ids stay inside the block; only labels are reported)
  select jsonb_agg(x order by x->>'label') into ids from (
    select jsonb_build_object('label', 'role:' || p.role, 'sub', (array_agg(p.id order by p.created_at))[1]) x
      from public.user_profiles p where p.is_active group by p.role
    union all
    select jsonb_build_object('label', 'site_locked_user', 'sub', (array_agg(p.id order by p.created_at))[1])
      from public.user_profiles p where p.is_active and p.assigned_site_id is not null
    union all
    select jsonb_build_object('label', 'active_grant_holder', 'sub', (array_agg(g.user_id order by g.granted_at))[1])
      from public.user_role_grants g join public.user_profiles p on p.id = g.user_id
     where p.is_active and g.revoked_at is null and (g.expires_at is null or g.expires_at > now())
    union all
    select jsonb_build_object('label', 'anon', 'sub', null)) s
   where x->>'label' = 'anon' or x->>'sub' is not null;

  for pass in 1..2 loop
    if pass = 2 then
      -- APPLY: the migration, verbatim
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
    end if;
    k := 0;
    for ident in select * from jsonb_array_elements(ids) loop
      k := k + 1;
      continue when k % 2 <> 0;
      label := ident->>'label';
      if label = 'anon' then
        perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
        set local role anon;
      else
        perform set_config('request.jwt.claims', json_build_object('sub', ident->>'sub', 'role', 'authenticated')::text, true);
        set local role authenticated;
      end if;
      line := '';
      t0 := clock_timestamp();
      foreach tb in array tbls loop
        begin
          execute 'select count(*) from ' || tb into n;
          line := line || tb || '=' || n || ';';
        exception when others then
          line := line || tb || '=ERR:' || sqlstate || ';';
        end;
      end loop;
      reset role;
      if pass = 1 then
        before_h := before_h || jsonb_build_object(label, md5(line));
        ms := ms || jsonb_build_object(label, jsonb_build_object('before_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)));
      else
        after_h := after_h || jsonb_build_object(label, md5(line));
        ms := jsonb_set(ms, array[label, 'after_ms'], to_jsonb(round(extract(epoch from clock_timestamp() - t0) * 1000)));
      end if;
    end loop;
  end loop;

  r := jsonb_build_object('tables_per_identity', cardinality(tbls),
                          'identities', (select jsonb_agg(key order by key) from jsonb_object_keys(before_h) key),
                          'identical', before_h = after_h,
                          'changed', (select jsonb_agg(key) from jsonb_each_text(before_h) b where b.value is distinct from after_h->>b.key),
                          'timing', ms);
  if before_h <> after_h then fails := array_append(fails, 'RLS read results changed for an identity'::text); end if;

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;

-- =====================================================================
-- Block 5 of 5: the undo restores the reviewed baseline exactly
--   (apply, then undo, then the same PRECHECK conditions must hold again)
-- =====================================================================
do $$
declare
  grp_a text[] := array['create_expense_on_disbursement','daily_roster_audit_stamp','fn_block_handover_transport_check',
    'fn_handover_breakage_sync','fn_handover_cure_check','fn_handover_cure_follow_up','fn_handover_exceptions_trigger',
    'fn_notification_email_alert','fn_notify_ico_new_payment_request','fn_notify_lpo_decision','fn_notify_lpo_new',
    'fn_notify_payment_request','fn_notify_schedule_decision','fn_notify_schedule_new','fn_notify_weekly_payroll',
    'fn_payment_request_default_client_fund','fn_pr_own_account_closed','fn_site_auto_batch_damage',
    'fn_site_auto_batch_production','fn_warning_follow_up_comment','fn_warning_follow_up_status','log_staff_role_change',
    'log_stock_movement_change','sync_expense_from_loading','sync_expense_from_roster','sync_expenses_from_payroll_run'];
  grp_b text[] := array['apply_leave_balance_usage','fn_assigned_site_check','fn_assigned_site_stamp','fn_late_entry_check',
    'fn_late_entry_log','fn_pr_close_when_delivered','fn_production_dust_calc','fn_production_exceptions_trigger',
    'fn_production_post_materials','fn_production_recorded_by_stamp','fn_staff_pin_off_when_inactive',
    'fn_waybill_client_site_block','guard_lpo_md_decision','realize_advance_repayments'];
  helpers regprocedure[] := array['public.has_role(text)','public.has_any_role(text[])','public.my_effective_roles()']::regprocedure[];
  fails text[] := '{}';
  r jsonb := '{}';
  acl_before jsonb;
  acl_after jsonb;
begin
  -- PRECHECK: stop unless the live catalog still matches the reviewed baseline (17 Dec 2026)
  if (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                      where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_a) x)
     or (select array_agg(p.proname::text order by p.proname) from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
          and has_function_privilege('authenticated', p.oid, 'EXECUTE')
          and not exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                          where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
       is distinct from (select array_agg(x order by x) from unnest(grp_b) x)
     or (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
          and p.prorettype = 'trigger'::regtype) <> 77
     or (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
          where p.prosecdef and s.nspname not in ('pg_catalog', 'information_schema')
            and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                        where a.grantee = 0 and a.privilege_type = 'EXECUTE')) <> 29
     or (select proconfig::text from pg_proc where oid = 'public.has_role(text)'::regprocedure) is distinct from '{search_path=public}'
     or (select proconfig from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure) is not null
     or (select proconfig from pg_proc where oid = 'public.my_effective_roles()'::regprocedure) is not null
     or exists (select 1 from pg_default_acl where defaclrole = 'postgres'::regrole and defaclnamespace = 0 and defaclobjtype = 'f')
     or not exists (select 1 from pg_default_acl d, aclexplode(d.defaclacl) a
                    where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'public'::regnamespace
                      and d.defaclobjtype = 'f' and a.grantee = 'anon'::regrole)
  then
    raise exception 'PRECHECK_FAILED: live catalog differs from the reviewed baseline; nothing tested';
  end if;

  select jsonb_object_agg(p.oid::regprocedure::text,
           (select jsonb_agg(e order by e) from (
              select (case when a.grantee = 0 then 'PUBLIC' else a.grantee::regrole::text end)
                     || ':' || a.privilege_type || ':' || a.is_grantable as e
                from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a) z)
           || jsonb_build_object('cfg', coalesce(p.proconfig::text, '')))
    into acl_before
    from pg_proc p where p.pronamespace = 'public'::regnamespace
     and (p.proname = any(grp_a) or p.proname = any(grp_b) or p.oid = any(helpers));

  -- APPLY: the migration, verbatim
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

  -- UNDO, verbatim from docs/tasks/s4-hardening.undo.sql
  -- 1a. Group A (26): back to PUBLIC, anon, authenticated
  grant execute on function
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
  to public, anon, authenticated;

  -- 1b. Group B (14): back to authenticated
  grant execute on function
    public.apply_leave_balance_usage(), public.fn_assigned_site_check(),
    public.fn_assigned_site_stamp(), public.fn_late_entry_check(), public.fn_late_entry_log(),
    public.fn_pr_close_when_delivered(), public.fn_production_dust_calc(),
    public.fn_production_exceptions_trigger(), public.fn_production_post_materials(),
    public.fn_production_recorded_by_stamp(), public.fn_staff_pin_off_when_inactive(),
    public.fn_waybill_client_site_block(), public.guard_lpo_md_decision(),
    public.realize_advance_repayments()
  to authenticated;

  -- 2. Role helpers: PUBLIC back; search paths as before
  grant execute on function
    public.has_role(text), public.has_any_role(text[]), public.my_effective_roles()
  to public;
  alter function public.has_role(text)            set search_path = public;
  alter function public.has_any_role(text[])      reset search_path;
  alter function public.my_effective_roles()      reset search_path;

  -- 3. Defaults as before
  alter default privileges for role postgres grant execute on functions to public;
  alter default privileges for role postgres in schema public grant execute on functions to anon;

  select jsonb_object_agg(p.oid::regprocedure::text,
           (select jsonb_agg(e order by e) from (
              select (case when a.grantee = 0 then 'PUBLIC' else a.grantee::regrole::text end)
                     || ':' || a.privilege_type || ':' || a.is_grantable as e
                from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a) z)
           || jsonb_build_object('cfg', coalesce(p.proconfig::text, '')))
    into acl_after
    from pg_proc p where p.pronamespace = 'public'::regnamespace
     and (p.proname = any(grp_a) or p.proname = any(grp_b) or p.oid = any(helpers));

  r := r || jsonb_build_object('functions_compared', (select count(*) from jsonb_object_keys(acl_before)),
                               'acl_and_search_path_restored', acl_before = acl_after);
  if acl_before <> acl_after then fails := array_append(fails, 'undo did not restore function ACLs/search paths exactly'::text); end if;

  begin
    -- PRECHECK: stop unless the live catalog still matches the reviewed baseline (17 Dec 2026)
    if (select array_agg(p.proname::text order by p.proname) from pg_proc p
          where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
            and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                        where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
         is distinct from (select array_agg(x order by x) from unnest(grp_a) x)
       or (select array_agg(p.proname::text order by p.proname) from pg_proc p
          where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prorettype = 'trigger'::regtype
            and has_function_privilege('authenticated', p.oid, 'EXECUTE')
            and not exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                            where a.grantee = 0 and a.privilege_type = 'EXECUTE'))
         is distinct from (select array_agg(x order by x) from unnest(grp_b) x)
       or (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosecdef
            and p.prorettype = 'trigger'::regtype) <> 77
       or (select count(*) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where p.prosecdef and s.nspname not in ('pg_catalog', 'information_schema')
              and exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                          where a.grantee = 0 and a.privilege_type = 'EXECUTE')) <> 29
       or (select proconfig::text from pg_proc where oid = 'public.has_role(text)'::regprocedure) is distinct from '{search_path=public}'
       or (select proconfig from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure) is not null
       or (select proconfig from pg_proc where oid = 'public.my_effective_roles()'::regprocedure) is not null
       or exists (select 1 from pg_default_acl where defaclrole = 'postgres'::regrole and defaclnamespace = 0 and defaclobjtype = 'f')
       or not exists (select 1 from pg_default_acl d, aclexplode(d.defaclacl) a
                      where d.defaclrole = 'postgres'::regrole and d.defaclnamespace = 'public'::regnamespace
                        and d.defaclobjtype = 'f' and a.grantee = 'anon'::regrole)
    then
      raise exception 'PRECHECK_FAILED: live catalog differs from the reviewed baseline; nothing tested';
    end if;
    r := r || jsonb_build_object('baseline_precheck_after_undo', 'passes');
  exception when raise_exception then
    r := r || jsonb_build_object('baseline_precheck_after_undo', 'fails');
    fails := array_append(fails, 'undo did not restore the reviewed baseline (precheck fails)'::text);
  end;

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;
