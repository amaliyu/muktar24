-- Action-required emails (MD 5 Dec):
-- * A new payment request now tells the ICO in the app (action required). Before this,
--   nobody was told until the ICO had approved it, so Kado's diesel request APC-PR-00182
--   sat unseen.
-- * An action-required item is emailed only if, 30 minutes after it arrived, the person
--   has not opened it and has not come on the app since it arrived (user_profiles.last_login
--   is stamped each time the app opens). If they came on the app, no email: they have seen
--   it there. Quiet hours 22:00–06:00 still hold emails until 06:00. Applies to everyone
--   who gets alert emails (MD, ICO, accountant, site and logistics managers, store officer).

create or replace function public.fn_notify_ico_new_payment_request()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $f$
declare v_site text; v_who text;
begin
  if new.status is distinct from 'draft' then return null; end if;
  select name into v_site from production_sites where id = new.site_id;
  select full_name into v_who from user_profiles where id = new.requested_by;
  perform fn_notify_role('ico', 'action_required', 'New payment request to check',
    'Reference ' || new.reference || ' (₦' || to_char(new.amount, 'FM999,999,999') || ') from ' || coalesce(v_who, 'a staff member')
      || coalesce(' at ' || v_site, '') || ': ' || left(coalesce(nullif(btrim(new.purpose), ''), 'no purpose given'), 160)
      || '. Approve it or recall it with a note.',
    'payment_requests', new.id);
  return null;
end $f$;

create or replace trigger trg_zz_pr_notify_ico_new
  after insert on public.payment_requests
  for each row execute function public.fn_notify_ico_new_payment_request();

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
  -- Already opened in the app, or the person came on the app after it arrived: no email.
  delete from email_alert_pending p using notifications nt
   where nt.id = p.notification_id and nt.read_at is not null;
  delete from email_alert_pending p using user_profiles up
   where up.id = p.recipient_id and up.last_login is not null and up.last_login > p.created_at;
  if not p_ignore_quiet_hours and (v_hour >= 22 or v_hour < 6) then return 0; end if;

  for r in select p.recipient_id, max(au.email) email, max(up.full_name) full_name
             from email_alert_pending p join user_profiles up on up.id = p.recipient_id join auth.users au on au.id = up.id
            where p.created_at < now() - interval '30 minutes'
            group by p.recipient_id loop
    v_ids := array(select notification_id from email_alert_pending
                    where recipient_id = r.recipient_id and created_at < now() - interval '30 minutes');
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
    v_subject := case when v_cnt = 1 then 'Action needed: ' || left(v_subject, 120) else v_cnt || ' items need your action' end;
    h := '<div style="font-family:Arial,Helvetica,sans-serif;color:#1a1a1a;font-size:15px;line-height:1.45;max-width:640px">'
      || '<p style="margin:0 0 10px">' || fn_html_esc(v_first) || ', '
      || case when v_cnt = 1 then 'this has been waiting for your action for over 30 minutes:' else 'these ' || v_cnt || ' items have been waiting for your action for over 30 minutes:' end || '</p>'
      || '<ul style="margin:0 0 14px;padding-left:20px">' || h || '</ul>'
      || '<p style="margin:0 0 8px"><a href="' || v_app || '" style="background:#1d4ed8;color:#fff;padding:10px 16px;border-radius:6px;text-decoration:none;display:inline-block">Open APCL Manager</a></p>'
      || '<p style="margin:22px 0 0;color:#888;font-size:12px">APCL Manager emails you when something has waited 30 minutes for your action and you have not been on the app. Deal with it in the app — replies to this email go to the MD.</p></div>';
    x := v_first || ', ' || case when v_cnt = 1 then 'this has been waiting for your action for over 30 minutes:' else 'these ' || v_cnt || ' items have been waiting for your action for over 30 minutes:' end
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
