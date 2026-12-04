-- Email alerts (MD 4 Dec): "send mail every time a new item requiring action
-- comes up — that is what an alert is". Every new action_required notification
-- (except the daily "Reminder:" repeats, which the morning summary covers) is
-- emailed to its recipient. Items arriving within the same few minutes go in one
-- email; items already read in the app are not emailed; between 22:00 and 06:00
-- Lagos they wait and go out at 06:00.
-- Also switches on the morning summary at 07:30 Lagos (06:30 UTC).

create table if not exists public.email_alert_pending (
  notification_id uuid primary key references public.notifications(id) on delete cascade,
  recipient_id uuid not null,
  created_at timestamptz not null default now()
);
alter table public.email_alert_pending enable row level security;

create or replace function public.fn_notification_email_alert()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $f$
begin
  if new.type = 'action_required' and coalesce(new.title, '') not like 'Reminder:%'
     and exists (select 1 from user_profiles up join auth.users au on au.id = up.id
                  where up.id = new.recipient_id and coalesce(up.is_active, true) and au.email is not null and au.email_confirmed_at is not null
                    and up.role in ('md','ico','logistics_manager','assistant_production_manager','production_manager','store_officer','accountant','site_manager')) then
    insert into email_alert_pending (notification_id, recipient_id) values (new.id, new.recipient_id) on conflict do nothing;
  end if;
  return null;
end $f$;

create trigger trg_zz_notification_email_alert
  after insert on public.notifications
  for each row execute function public.fn_notification_email_alert();

-- Every 5 minutes: one email per person for the action items that came in since the last run.
create or replace function public.run_alert_emails(p_ignore_quiet_hours boolean default false)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $f$
declare
  r record; n record; v_ids uuid[]; v_cnt int; v_shown int; v_n int := 0; v_first text;
  h text; x text; v_subject text; v_app text := 'https://abujaprecast.vercel.app';
  v_hour int := extract(hour from now() at time zone 'Africa/Lagos');
begin
  delete from email_alert_pending p using notifications nt where nt.id = p.notification_id and nt.read_at is not null;
  if not p_ignore_quiet_hours and (v_hour >= 22 or v_hour < 6) then return 0; end if;

  for r in select p.recipient_id, max(au.email) email, max(up.full_name) full_name
             from email_alert_pending p join user_profiles up on up.id = p.recipient_id join auth.users au on au.id = up.id
            group by p.recipient_id
           having max(p.created_at) < now() - interval '2 minutes' loop
    v_ids := array(select notification_id from email_alert_pending where recipient_id = r.recipient_id);
    v_cnt := coalesce(array_length(v_ids, 1), 0);
    continue when v_cnt = 0;
    v_first := initcap(split_part(btrim(r.full_name), ' ', 1));
    h := ''; x := ''; v_shown := 0;
    for n in select * from notifications where id = any(v_ids) order by created_at limit 15 loop
      v_shown := v_shown + 1;
      if v_shown = 1 then v_subject := n.title; end if;
      h := h || '<li style="margin-bottom:10px"><b>' || fn_html_esc(n.title) || '</b>'
             || case when coalesce(n.body, '') = '' then '' else '<br><span style="color:#444">' || fn_html_esc(left(n.body, 400)) || '</span>' end
             || ' <span style="color:#888;font-size:12px">' || to_char(n.created_at at time zone 'Africa/Lagos', 'FMHH12:MI am, FMDD Mon') || '</span></li>';
      x := x || '- ' || n.title || coalesce(': ' || left(nullif(n.body, ''), 400), '') || E'\n';
    end loop;
    if v_cnt > v_shown then
      h := h || '<li style="color:#555">…and ' || (v_cnt - v_shown) || ' more in the app.</li>';
      x := x || '...and ' || (v_cnt - v_shown) || E' more in the app.\n';
    end if;
    v_subject := case when v_cnt = 1 then 'Action needed: ' || left(v_subject, 120) else v_cnt || ' new items need your action' end;
    h := '<div style="font-family:Arial,Helvetica,sans-serif;color:#1a1a1a;font-size:15px;line-height:1.45;max-width:640px">'
      || '<p style="margin:0 0 10px">' || fn_html_esc(v_first) || ', '
      || case when v_cnt = 1 then 'this needs your action:' else 'these ' || v_cnt || ' items need your action:' end || '</p>'
      || '<ul style="margin:0 0 14px;padding-left:20px">' || h || '</ul>'
      || '<p style="margin:0 0 8px"><a href="' || v_app || '" style="background:#1d4ed8;color:#fff;padding:10px 16px;border-radius:6px;text-decoration:none;display:inline-block">Open APCL Manager</a></p>'
      || '<p style="margin:22px 0 0;color:#888;font-size:12px">APCL Manager emails you when something needs your action. Deal with it in the app — replies to this email go to the MD.</p></div>';
    x := v_first || ', ' || case when v_cnt = 1 then 'this needs your action:' else 'these ' || v_cnt || ' items need your action:' end
      || E'\n' || x || E'\nOpen APCL Manager: ' || v_app || E'\n\nReplies to this email go to the MD.';
    insert into email_outbox (to_email, recipient_id, kind, subject, body_html, body_text, idempotency_key)
    values (r.email, r.recipient_id, 'alert', v_subject, h, x, 'alert:' || r.recipient_id || ':' || v_ids[1])
    on conflict (idempotency_key) do nothing;
    delete from email_alert_pending where notification_id = any(v_ids);
    v_n := v_n + 1;
  end loop;
  if v_n > 0 then perform fn_kick_email_sender(); end if;
  return v_n;
end $f$;
revoke execute on function public.run_alert_emails(boolean) from public, anon, authenticated;

select cron.schedule('email-alerts-every-5-min', '*/5 * * * *', 'select public.run_alert_emails()');
select cron.schedule('morning-summary-emails-daily', '30 6 * * *', 'select public.run_daily_summary_emails()');
