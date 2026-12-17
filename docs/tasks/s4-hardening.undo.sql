-- s4-hardening.undo.sql — exact inverse of migration s4_public_exec_hardening
--
-- ONLY with a separate, explicit MD go-ahead. This RESTORES the exposure the migration closes
-- (PUBLIC/anon EXECUTE on SECURITY DEFINER trigger functions, the trigger-binding route, and
-- unpinned helper search paths). The codex_reviewer login stays switched off throughout.
-- Apply as one tracked migration (one transaction). The final check aborts it, undoing everything,
-- if the reviewed baseline is not restored.
-- Reverting the defaults does NOT change the ACL of any function created while the migration was
-- in force: list those first (created after the apply date) and decide on each separately.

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

-- Check: the reviewed baseline must hold again, or the whole undo aborts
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
begin
  -- CHECK: the reviewed baseline (17 Dec 2026) must hold again after the undo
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
    raise exception 'UNDO_CHECK_FAILED: the reviewed baseline is not restored; the whole undo rolls back';
  end if;
end $$;
