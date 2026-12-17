-- Setup step 4: what any database login gets by default (MD go-ahead, 17 Dec 2026).
-- Spec: docs/tasks/s4-hardening.md (ChatGPT red-list verdict at a36c50d; merged in #213).
-- Tests: docs/tasks/s4-hardening.test.sql (all five blocks passed on the day). Undo: docs/tasks/s4-hardening.undo.sql.
-- 1. All 77 SECURITY DEFINER trigger functions become executable only by postgres and service_role.
--    Triggers keep firing: EXECUTE on a trigger function is checked only at CREATE TRIGGER.
-- 2. Role helpers: no PUBLIC EXECUTE (anon, authenticated, service_role keep theirs); search_path pinned, pg_temp last.
-- 3. Functions created later by postgres: no PUBLIC EXECUTE anywhere; no anon EXECUTE in schema public.
-- Not changed: platform-owned net/cron grants (supabase_admin), TEMP, other SECURITY DEFINER search paths.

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
