-- Wages paid outside the app (MD 4 Dec).
-- Site wages were paid in cash or by transfer without the app, so rosters (including
-- backfilled ones) stay "unpaid" for ever: paying in the app needs every worker's
-- check-in, and the MD's missed-check-in fix only reaches back 7 days.
-- * The MD, ICO or accountant records one payment that covered one or more past roster
--   days at one site: amount (must equal the rosters' total), date paid, who received
--   it, reference (optional) and why it was paid outside the app. The ICO or accountant
--   needs the MD's approval of each roster first; the MD recording it approves it.
-- * If the wages went out through an app payment request, link it: that request's
--   expense then carries the cost and the roster's own expense is removed, so the
--   wages are counted once. The cost page counts any part of a linked request above
--   the rosters it paid (e.g. an operator allowance) as a site running cost.
-- * The MD can undo a wrong record.

alter table public.daily_roster
  add column if not exists paid_outside_app boolean not null default false,
  add column if not exists paid_outside_reason text,
  add column if not exists payment_request_id uuid references public.payment_requests(id);
create index if not exists daily_roster_payment_request on public.daily_roster (payment_request_id)
  where payment_request_id is not null;

-- A roster paid through a payment request takes no expense of its own.
create or replace function public.sync_expense_from_roster()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $f$
declare v_cat uuid;
begin
  if new.payment_request_id is not null then
    delete from expenses where daily_roster_id = new.id and ingestion_source = 'daily_roster';
    return new;
  end if;
  if coalesce(new.total_daily_cost, 0) = 0
     and not exists (select 1 from expenses where daily_roster_id = new.id) then
    return new;
  end if;
  select id into v_cat from expense_categories where name = 'Labour' limit 1;
  insert into expenses (daily_roster_id, amount, expense_date, category_id, description,
                        status, approval_status, approval_date, ingestion_source, notes)
  values (new.id, coalesce(new.total_daily_cost, 0), new.roster_date, v_cat,
          'Daily labour — ' || coalesce(new.worker_count, 0) || ' worker(s)',
          'approved', 'approved', current_date, 'daily_roster',
          'Auto-recognized on recording; corrected automatically if the roster is edited.')
  on conflict (daily_roster_id) do update set
    amount = excluded.amount, expense_date = excluded.expense_date,
    description = excluded.description, updated_at = now();
  return new;
end $f$;

create or replace trigger trg_expense_from_roster
  after insert or update of total_daily_cost, worker_count, roster_date, payment_request_id on public.daily_roster
  for each row execute function public.sync_expense_from_roster();

create or replace function public.record_wages_paid_outside(
  p_roster_ids uuid[], p_amount numeric, p_paid_on date, p_paid_to text, p_reason text,
  p_reference text default null, p_payment_request_id uuid default null)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $f$
declare
  v_ids uuid[]; v_n int; v_sites int; v_site uuid; v_site_name text; v_total numeric; v_min date;
  v_bad text; v_md boolean; v_name text; v_linked numeric; v_dates text; v_body text;
  v_today date := lagos_today(); pr payment_requests%rowtype;
begin
  if not has_any_role(array['md','ico','accountant']) then
    raise exception 'Only the MD, ICO or accountant can record wages paid outside the app.' using errcode = '42501';
  end if;
  select array_agg(distinct x) into v_ids from unnest(p_roster_ids) x where x is not null;
  if v_ids is null then raise exception 'Choose the roster day(s) this payment covered.'; end if;
  if length(btrim(coalesce(p_reason, ''))) < 10 then
    raise exception 'Say why this was paid outside the app (at least 10 characters).';
  end if;
  if coalesce(btrim(p_paid_to), '') = '' then raise exception 'Say who received the money.'; end if;
  if p_paid_on is null or p_paid_on > v_today then raise exception 'Enter the date the money was paid (not a future date).'; end if;

  perform 1 from daily_roster where id = any(v_ids) for update;
  select count(*)::int, count(distinct site_id)::int, (array_agg(site_id))[1], sum(total_daily_cost), min(roster_date)
    into v_n, v_sites, v_site, v_total, v_min
    from daily_roster where id = any(v_ids);
  if v_n <> cardinality(v_ids) then raise exception 'One or more of these rosters were not found.'; end if;
  if v_sites > 1 then raise exception 'Choose days from one site at a time.'; end if;
  select name into v_site_name from production_sites where id = v_site;
  if not exists (select 1 from production_sites where id = v_site and labour_pay_mode = 'daily') then
    raise exception 'Wages at % are paid through the weekly payroll.', coalesce(v_site_name, 'this site');
  end if;

  select string_agg(to_char(roster_date, 'FMDD Mon') || ' (' || why || ')', ', ' order by roster_date) into v_bad
    from (select roster_date,
                 case when payment_status = 'paid' then 'already paid'
                      when payroll_id is not null then 'in a weekly payroll'
                      when coalesce(total_daily_cost, 0) <= 0 then 'no wages on it'
                      when md_status = 'rejected' then 'rejected'
                      when roster_date >= v_today then 'today — pay it in the app'
                 end why
            from daily_roster where id = any(v_ids)) x
   where why is not null;
  if v_bad is not null then raise exception 'These days can''t be recorded: %.', v_bad; end if;

  v_md := has_any_role(array['md']);
  if not v_md then
    select string_agg(to_char(roster_date, 'FMDD Mon'), ', ' order by roster_date) into v_bad
      from daily_roster where id = any(v_ids) and md_status is distinct from 'approved';
    if v_bad is not null then raise exception 'The MD must approve these rosters first: %.', v_bad; end if;
  end if;

  if p_amount is null or round(p_amount, 2) <> round(v_total, 2) then
    raise exception 'The amount paid (₦%) does not match the roster total for the day(s) chosen (₦%). Correct the roster or the amount.',
      to_char(coalesce(p_amount, 0), 'FM999,999,990'), to_char(v_total, 'FM999,999,990');
  end if;
  if p_paid_on < v_min then
    raise exception 'The payment date is before the first roster day (%).', to_char(v_min, 'FMDD Mon');
  end if;

  if p_payment_request_id is not null then
    select * into pr from payment_requests where id = p_payment_request_id for update;
    if not found then raise exception 'Payment request not found.'; end if;
    if pr.site_id is distinct from v_site then raise exception '% is not for %.', pr.reference, v_site_name; end if;
    if pr.status not in ('disbursed', 'closed') then
      raise exception '% has not been paid out yet (%). Link it once it is disbursed.', pr.reference, pr.status;
    end if;
    select coalesce(sum(total_daily_cost), 0) into v_linked
      from daily_roster where payment_request_id = pr.id and not (id = any(v_ids));
    if v_linked + v_total > pr.amount then
      raise exception 'These rosters (₦%) plus those already linked to % (₦%) come to more than it paid (₦%).',
        to_char(v_total, 'FM999,999,990'), pr.reference, to_char(v_linked, 'FM999,999,990'), to_char(pr.amount, 'FM999,999,990');
    end if;
  end if;

  select full_name into v_name from user_profiles where id = auth.uid();
  perform set_config('app.daily_wage_pay', 'on', true);
  update daily_roster
     set payment_status = 'paid', paid_outside_app = true, paid_outside_reason = btrim(p_reason),
         paid_at = (p_paid_on + time '12:00') at time zone 'Africa/Lagos', paid_amount = total_daily_cost,
         paid_to = btrim(p_paid_to), payment_reference = coalesce(nullif(btrim(p_reference), ''), pr.reference),
         paid_by_name = v_name, paid_from_account_id = null, payment_request_id = p_payment_request_id,
         md_status = case when v_md then 'approved' else md_status end,
         md_approved_by = case when v_md and md_status is distinct from 'approved' then v_name else md_approved_by end,
         md_approval_date = case when v_md and md_status is distinct from 'approved' then now() else md_approval_date end,
         notes = concat_ws(' | ', nullif(notes, ''), 'Paid outside the app on ' || to_char(p_paid_on, 'FMDD Mon YYYY')
                   || ', recorded by ' || coalesce(v_name, 'unknown') || ': ' || btrim(p_reason))
   where id = any(v_ids);
  perform set_config('app.daily_wage_pay', 'off', true);

  select string_agg(to_char(roster_date, 'FMDD Mon'), ', ' order by roster_date) into v_dates
    from daily_roster where id = any(v_ids);
  v_body := '₦' || to_char(v_total, 'FM999,999,990') || ' for ' || v_n || ' day(s) (' || v_dates || '), paid to '
            || btrim(p_paid_to) || ' on ' || to_char(p_paid_on, 'FMDD Mon') || coalesce(' through ' || pr.reference, '') || '.';
  perform fn_notify_site_users(v_site, 'info', 'Wages paid outside the app: ' || v_site_name, v_body, 'daily_roster', v_ids[1]);
  if not v_md then
    perform fn_notify_role('md', 'info', 'Wages paid outside the app: ' || v_site_name,
      v_body || ' Recorded by ' || coalesce(v_name, 'unknown') || ': ' || btrim(p_reason), 'daily_roster', v_ids[1]);
  end if;
  return v_n;
end $f$;
revoke execute on function public.record_wages_paid_outside(uuid[], numeric, date, text, text, text, uuid) from public, anon;
grant execute on function public.record_wages_paid_outside(uuid[], numeric, date, text, text, text, uuid) to authenticated;

create or replace function public.undo_wages_paid_outside(p_roster_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $f$
declare r daily_roster%rowtype; v_name text;
begin
  if not has_any_role(array['md']) then raise exception 'Only the MD can undo a payment record.' using errcode = '42501'; end if;
  if length(btrim(coalesce(p_reason, ''))) < 10 then raise exception 'Give a reason (at least 10 characters).'; end if;
  select * into r from daily_roster where id = p_roster_id for update;
  if not found then raise exception 'Roster not found.'; end if;
  if not r.paid_outside_app or r.payment_status is distinct from 'paid' then
    raise exception 'This roster is not recorded as paid outside the app.';
  end if;
  select full_name into v_name from user_profiles where id = auth.uid();
  update daily_roster
     set payment_status = 'unpaid', paid_outside_app = false, paid_outside_reason = null, paid_at = null,
         paid_amount = null, paid_to = null, payment_reference = null, paid_by_name = null, payment_request_id = null,
         notes = concat_ws(' | ', nullif(notes, ''), 'Outside payment undone by ' || coalesce(v_name, 'MD') || ': ' || btrim(p_reason))
   where id = p_roster_id;
end $f$;
revoke execute on function public.undo_wages_paid_outside(uuid, text) from public, anon;
grant execute on function public.undo_wages_paid_outside(uuid, text) to authenticated;

-- Disbursed payment requests at a site that wages could be linked to.
create or replace function public.wage_payment_request_options(p_site_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $f$
begin
  if not has_any_role(array['md','ico','accountant']) then raise exception 'Not allowed.' using errcode = '42501'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'reference', x.reference, 'date', x.d, 'amount', x.amount,
             'purpose', x.purpose, 'payee', x.payee_name, 'linked', x.linked, 'remaining', x.amount - x.linked,
             'looks_like_wages', x.purpose ~* '(worker|labour|labor|wage|salar|crew|casual)')
             order by (x.purpose ~* '(worker|labour|labor|wage|salar|crew|casual)') desc, x.d desc)
      from (select pr.id, pr.reference, coalesce(pr.transaction_date, pr.created_at::date) d, pr.amount,
                   coalesce(pr.purpose, '') purpose, pr.payee_name,
                   coalesce((select sum(r.total_daily_cost) from daily_roster r where r.payment_request_id = pr.id), 0) linked
              from payment_requests pr
             where pr.site_id = p_site_id and pr.status in ('disbursed', 'closed')
               and coalesce(pr.transaction_date, pr.created_at::date) >= lagos_today() - 120) x
     where x.amount - x.linked > 0), '[]'::jsonb);
end $f$;
revoke execute on function public.wage_payment_request_options(uuid) from public, anon;
grant execute on function public.wage_payment_request_options(uuid) to authenticated;

-- Locked-workers message: a roster paid outside the app is corrected by the MD undoing that record.
create or replace function public.fn_roster_entries_lock()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $f$
declare v_roster uuid; v_pay text; v_wp text; v_outside boolean;
begin
  if current_setting('app.payroll_guard', true) = 'on' or auth.uid() is null then
    return coalesce(NEW, OLD);
  end if;
  foreach v_roster in array array[case when TG_OP <> 'INSERT' then OLD.roster_id end,
                                  case when TG_OP <> 'DELETE' then NEW.roster_id end] loop
    continue when v_roster is null;
    select r.payment_status, w.status, r.paid_outside_app into v_pay, v_wp, v_outside
      from daily_roster r left join weekly_labour_payroll w on w.id = r.payroll_id
     where r.id = v_roster;
    if v_pay = 'paid' and v_outside then
      raise exception 'This roster is recorded as paid outside the app — its workers are locked. The MD can undo that record to correct it.';
    end if;
    if v_pay = 'paid' or v_wp in ('ico_approved','md_approved','paid') then
      raise exception 'This roster is % — its workers are locked. Revert the payroll to draft to correct it.',
        case when v_pay = 'paid' then 'paid' else 'in a ' || v_wp || ' payroll' end;
    end if;
  end loop;
  return coalesce(NEW, OLD);
end $f$;
