-- Site payment rules (MD 4 Dec):
-- * Each site requests its own diesel, loading/offloading and truck repairs in the
--   app, paid into the vendor's or labourer's account. Where there is no account the
--   site manager may request it into his own account, with a reason, and must present
--   the evidence within 4 days of the payment being confirmed (disbursed).
-- * Truck repairs are recorded against the site where the truck developed the fault.
-- * Kado 25 Nov loads: loaders paid NGN 12,000 (1,200 blocks × NGN 10) on 29 Nov,
--   paid to Kayode Ojo (MD 4 Dec) — NGN 4,000 per load.

alter table public.payment_requests
  add column if not exists paid_to_requester boolean not null default false,
  add column if not exists own_account_reason text,
  add column if not exists evidence_due_on date;

create or replace function public.fn_pr_own_account()
returns trigger
language plpgsql
set search_path to 'public'
as $f$
begin
  new.own_account_reason := nullif(btrim(new.own_account_reason), '');
  if new.paid_to_requester and length(coalesce(new.own_account_reason, '')) < 10 then
    raise exception 'Say why this is paid into your own account (at least 10 characters) — for example, the labourer or vendor has no bank account.';
  end if;
  if tg_op = 'UPDATE' and new.paid_to_requester and new.status = 'disbursed'
     and (old.status is distinct from 'disbursed' or not old.paid_to_requester) and new.evidence_due_on is null then
    new.evidence_due_on := lagos_today() + 4;
  end if;
  if not new.paid_to_requester then new.evidence_due_on := null; end if;
  return new;
end $f$;

create trigger trg_zz_pr_own_account
  before insert or update on public.payment_requests
  for each row execute function public.fn_pr_own_account();

create table if not exists public.pr_evidence_reminders (
  payment_request_id uuid primary key references public.payment_requests(id) on delete cascade,
  first_reminded_on date not null,
  last_reminded_on date not null
);
alter table public.pr_evidence_reminders enable row level security;

-- Daily: own-account payments still without evidence after 4 days.
create or replace function public.run_own_account_evidence_checks()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $f$
declare r record; v_today date := lagos_today(); v_n int := 0; v_first boolean;
begin
  for r in select pr.id, pr.reference, pr.amount, pr.purpose, pr.requested_by, pr.evidence_due_on, up.full_name,
                  ps.name site_name, er.first_reminded_on
             from payment_requests pr
             left join user_profiles up on up.id = pr.requested_by
             left join production_sites ps on ps.id = pr.site_id
             left join pr_evidence_reminders er on er.payment_request_id = pr.id
            where pr.paid_to_requester and pr.status = 'disbursed' and pr.evidence_due_on < v_today
              and (er.last_reminded_on is null or er.last_reminded_on < v_today) loop
    v_first := r.first_reminded_on is null;
    if r.requested_by is not null then
      perform fn_create_notification(r.requested_by, 'action_required', 'Evidence overdue: ' || r.reference,
        'Paid into your own account (NGN ' || to_char(r.amount, 'FM999,999,990') || ' — ' || left(coalesce(r.purpose, ''), 80)
          || '). The receipts were due by ' || to_char(r.evidence_due_on, 'FMDD Mon') || '. Upload them and close the request.',
        'payment_requests', r.id);
    end if;
    if v_first then
      perform fn_ico_follow_up_add('own-acct-evidence:' || r.id,
        r.reference || ' (' || coalesce(r.site_name, 'no site') || ', ' || coalesce(r.full_name, 'requester') || '): NGN '
          || to_char(r.amount, 'FM999,999,990') || ' paid into the requester''s own account; evidence was due '
          || to_char(r.evidence_due_on, 'FMDD Mon') || ' and is not in. Get the receipts uploaded and the request closed, and report to the MD.',
        'payment_requests', r.id);
      perform fn_notify_role('md', 'info', 'Evidence overdue: ' || r.reference,
        coalesce(r.full_name, 'Requester') || ' — NGN ' || to_char(r.amount, 'FM999,999,990') || ' paid into own account, evidence due '
          || to_char(r.evidence_due_on, 'FMDD Mon') || '. The ICO is following up.', 'payment_requests', r.id);
    end if;
    insert into pr_evidence_reminders (payment_request_id, first_reminded_on, last_reminded_on) values (r.id, v_today, v_today)
    on conflict (payment_request_id) do update set last_reminded_on = v_today;
    v_n := v_n + 1;
  end loop;
  return v_n;
end $f$;
revoke execute on function public.run_own_account_evidence_checks() from public, anon, authenticated;

-- Close the ICO item when the request is closed.
create or replace function public.fn_pr_own_account_closed()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $f$
begin
  if new.status = 'closed' and old.status is distinct from 'closed' and new.paid_to_requester then
    perform fn_ico_follow_up_tick('own-acct-evidence:' || new.id, 'Evidence in, request closed.');
  end if;
  return null;
end $f$;

create trigger trg_zz_pr_own_account_closed
  after update of status on public.payment_requests
  for each row execute function public.fn_pr_own_account_closed();

select cron.schedule('own-account-evidence-daily', '15 7 * * *', 'select public.run_own_account_evidence_checks()');

-- Truck repairs belong to the site where the fault developed.
alter table public.vehicle_maintenance add column if not exists site_id uuid references public.production_sites(id);
create index if not exists vehicle_maintenance_site_date on public.vehicle_maintenance (site_id, maintenance_date);

-- Kado 25 Nov loads (Green truck, 1,200 blocks): loaders paid NGN 12,000 on 29 Nov.
update public.block_handovers set loading_paid = 4000
 where site_id = '00000000-0000-4000-8000-000000000002' and handover_date = '2026-11-25' and loading_paid is null;
