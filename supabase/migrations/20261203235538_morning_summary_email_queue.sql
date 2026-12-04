-- Morning summary by email (MD 4 Dec): staff were not reading the in-app bell
-- (Kayode: 146 of 156 unread). Each morning every active staff user with
-- something open gets one email: their open follow-ups, what is waiting for
-- them, and their unread count. The MD's copy adds a team table.
-- Sent through Resend from alerts@notify.abujaprecast.com by the edge
-- function send-email-outbox, which only drains this queue.
-- The daily schedule is added separately, after the MD approves the test.

create extension if not exists pg_net;

create table if not exists public.email_outbox (
  id uuid primary key default gen_random_uuid(),
  to_email text not null,
  recipient_id uuid,
  kind text not null,
  subject text not null,
  body_html text not null,
  body_text text not null,
  idempotency_key text unique,
  status text not null default 'pending' check (status in ('pending','sending','sent','failed')),
  attempts integer not null default 0,
  provider_id text,
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  sent_at timestamptz
);
alter table public.email_outbox enable row level security;
create policy email_outbox_md_select on public.email_outbox for select to authenticated using (has_any_role(array['md']));
grant select on public.email_outbox to authenticated;

create or replace function public.fn_html_esc(p text)
returns text language sql immutable set search_path to 'public' as $f$
  select replace(replace(replace(replace(coalesce(p, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;'), '"', '&quot;')
$f$;

create or replace function public.fn_role_label(p_role text)
returns text language sql immutable set search_path to 'public' as $f$
  select case p_role when 'md' then 'MD' when 'ico' then 'ICO' when 'logistics_manager' then 'Logistics / site manager'
    when 'assistant_production_manager' then 'Asst. production manager' when 'production_manager' then 'Production manager'
    when 'store_officer' then 'Store officer' when 'accountant' then 'Accountant' when 'site_manager' then 'Site manager'
    else initcap(replace(coalesce(p_role, ''), '_', ' ')) end
$f$;

-- One person's morning summary: {subject, html, text, has_content, follow_ups, waiting, unread}.
create or replace function public.fn_daily_summary(p_user uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $f$
declare
  u record; t record; i record; n record; s record;
  v_today date := lagos_today(); v_first text; v_app text := 'https://abujaprecast.vercel.app';
  h text := ''; x text := ''; v_items int := 0; v_wait int := 0; v_wait_shown int := 0; v_unread int := 0;
  v_due text; v_n int; v_team text := ''; v_team_x text := '';
  st_h text := 'font-family:Arial,Helvetica,sans-serif;color:#1a1a1a;font-size:15px;line-height:1.45';
begin
  select up.id, up.full_name, up.role into u from user_profiles up where up.id = p_user;
  if not found then return null; end if;
  v_first := initcap(split_part(btrim(u.full_name), ' ', 1));

  -- Open follow-ups (staff tasks and their open checklist items).
  for t in select * from staff_tasks where assigned_to = p_user and status in ('open','submitted')
           order by due_on nulls last, created_at loop
    v_due := case when t.status = 'submitted' then 'sent to the MD to confirm'
                  when t.due_on is null then null
                  when t.due_on < v_today then 'OVERDUE — was due ' || to_char(t.due_on, 'FMDD Mon')
                  when t.due_on = v_today then 'due today'
                  else 'due ' || to_char(t.due_on, 'FMDy FMDD Mon') end;
    h := h || '<h3 style="font-size:16px;margin:18px 0 6px">' || fn_html_esc(t.title) || '</h3>'
           || case when v_due is null then '' else '<div style="color:' || case when v_due like 'OVERDUE%' then '#b42318' else '#555' end
                || ';font-size:13px;margin-bottom:6px">' || fn_html_esc(v_due) || '</div>' end;
    x := x || E'\n' || upper(t.title) || coalesce(' (' || v_due || ')', '') || E'\n';
    v_n := 0;
    for i in select e.value, e.ord from jsonb_array_elements(coalesce(t.checklist, '[]'::jsonb)) with ordinality e(value, ord)
             where not coalesce((e.value->>'done')::boolean, false) order by e.ord loop
      if v_n = 0 then h := h || '<ol style="margin:0;padding-left:22px">'; end if;
      v_n := v_n + 1;
      h := h || '<li style="margin-bottom:8px">' || fn_html_esc(i.value->>'label') || '</li>';
      x := x || v_n || '. ' || (i.value->>'label') || E'\n';
    end loop;
    if v_n > 0 then
      h := h || '</ol>';
      v_items := v_items + v_n;
    elsif t.status = 'open' then
      h := h || '<p style="margin:0">' || fn_html_esc(left(coalesce(t.details, ''), 400)) || '</p>';
      x := x || left(coalesce(t.details, ''), 400) || E'\n';
      v_items := v_items + 1;
    end if;
  end loop;

  -- Unread items that need action (task reminders left out: the tasks are listed above).
  select count(*) into v_wait from notifications
   where recipient_id = p_user and read_at is null and type = 'action_required'
     and created_at > now() - interval '14 days' and title not like 'Reminder:%';
  select count(*) into v_unread from notifications where recipient_id = p_user and read_at is null;
  if v_wait > 0 then
    h := h || '<h3 style="font-size:16px;margin:22px 0 6px">Waiting for you (' || v_wait || ')</h3><ul style="margin:0;padding-left:20px">';
    x := x || E'\nWAITING FOR YOU (' || v_wait || E')\n';
    for n in select * from notifications
              where recipient_id = p_user and read_at is null and type = 'action_required'
                and created_at > now() - interval '14 days' and title not like 'Reminder:%'
              order by created_at desc limit 15 loop
      v_wait_shown := v_wait_shown + 1;
      h := h || '<li style="margin-bottom:8px"><b>' || fn_html_esc(n.title) || '</b>'
             || case when coalesce(n.body, '') = '' then '' else '<br><span style="color:#444">' || fn_html_esc(left(n.body, 220)) || '</span>' end
             || ' <span style="color:#888;font-size:12px">' || to_char(n.created_at at time zone 'Africa/Lagos', 'FMDD Mon') || '</span></li>';
      x := x || '- ' || n.title || coalesce(': ' || left(nullif(n.body, ''), 220), '') || E'\n';
    end loop;
    h := h || '</ul>';
    if v_wait > v_wait_shown then
      h := h || '<p style="margin:6px 0 0;color:#555">…and ' || (v_wait - v_wait_shown) || ' more in the app.</p>';
      x := x || '...and ' || (v_wait - v_wait_shown) || E' more in the app.\n';
    end if;
  end if;

  -- MD: the team at a glance.
  if u.role = 'md' then
    for s in
      select up.full_name, up.role, au.last_sign_in_at,
             coalesce((select sum(greatest((select count(*) from jsonb_array_elements(coalesce(st.checklist, '[]'::jsonb)) e
                                             where not coalesce((e->>'done')::boolean, false)), case when st.status = 'open' then 1 else 0 end))
                         from staff_tasks st where st.assigned_to = up.id and st.status in ('open','submitted')), 0)::int open_items,
             (select min(st.created_at)::date from staff_tasks st where st.assigned_to = up.id and st.status = 'open') oldest,
             (select count(*) from notifications nn where nn.recipient_id = up.id and nn.read_at is null and nn.type = 'action_required'
                and nn.created_at > now() - interval '14 days' and nn.title not like 'Reminder:%')::int waiting,
             (select count(*) from notifications nn where nn.recipient_id = up.id and nn.read_at is null)::int unread,
             (select max(nn.read_at) from notifications nn where nn.recipient_id = up.id)::date last_read
        from user_profiles up join auth.users au on au.id = up.id
       where coalesce(up.is_active, true) and up.id <> p_user
         and up.role in ('ico','logistics_manager','assistant_production_manager','production_manager','store_officer','accountant','site_manager')
       order by up.role = 'ico' desc, up.full_name
    loop
      continue when s.open_items = 0 and s.waiting = 0 and s.unread = 0;
      v_team := v_team || '<tr><td style="padding:6px 8px;border-top:1px solid #e5e5e5"><b>' || fn_html_esc(initcap(s.full_name)) || '</b><br><span style="color:#666;font-size:12px">'
        || fn_role_label(s.role) || '</span></td>'
        || '<td style="padding:6px 8px;border-top:1px solid #e5e5e5;text-align:right">' || s.open_items
        || case when s.oldest is not null then '<br><span style="color:#666;font-size:12px">oldest ' || (v_today - s.oldest) || ' d</span>' else '' end || '</td>'
        || '<td style="padding:6px 8px;border-top:1px solid #e5e5e5;text-align:right">' || s.waiting || '</td>'
        || '<td style="padding:6px 8px;border-top:1px solid #e5e5e5;text-align:right;color:' || case when s.unread >= 20 then '#b42318' else '#1a1a1a' end || '">' || s.unread
        || '<br><span style="color:#666;font-size:12px">read ' || coalesce(to_char(s.last_read, 'FMDD Mon'), 'never') || '</span></td>'
        || '<td style="padding:6px 8px;border-top:1px solid #e5e5e5;text-align:right;font-size:12px;color:#666">' || coalesce(to_char(s.last_sign_in_at at time zone 'Africa/Lagos', 'FMDD Mon'), 'never') || '</td></tr>';
      v_team_x := v_team_x || '- ' || initcap(s.full_name) || ' (' || fn_role_label(s.role) || '): ' || s.open_items || ' open'
        || coalesce(', oldest ' || (v_today - s.oldest) || ' d', '') || '; ' || s.waiting || ' waiting; ' || s.unread || ' unread (last read '
        || coalesce(to_char(s.last_read, 'FMDD Mon'), 'never') || E')\n';
    end loop;
    if v_team <> '' then
      h := h || '<h3 style="font-size:16px;margin:22px 0 6px">Team</h3>'
             || '<table style="border-collapse:collapse;width:100%;font-size:14px"><tr style="color:#666;font-size:12px;text-align:right">'
             || '<th style="text-align:left;padding:4px 8px">Staff</th><th style="padding:4px 8px">Open</th><th style="padding:4px 8px">Waiting</th>'
             || '<th style="padding:4px 8px">Unread</th><th style="padding:4px 8px">Signed in</th></tr>' || v_team || '</table>';
      x := x || E'\nTEAM\n' || v_team_x;
    end if;
  end if;

  h := '<div style="' || st_h || ';max-width:640px">'
    || '<p style="margin:0 0 4px">Good morning ' || fn_html_esc(v_first) || ',</p>'
    || '<p style="margin:0 0 12px;color:#444">' || case when v_items + v_wait = 0 then 'Nothing is waiting for you today.'
         else 'You have <b>' || v_items || '</b> open follow-up' || case when v_items = 1 then '' else 's' end
           || ' and <b>' || v_wait || '</b> item' || case when v_wait = 1 then '' else 's' end || ' waiting for you.' end
    || case when v_unread > 0 then ' ' || v_unread || ' notification' || case when v_unread = 1 then ' is' else 's are' end || ' unread in the app.' else '' end || '</p>'
    || '<p style="margin:0 0 8px"><a href="' || v_app || '" style="background:#1d4ed8;color:#fff;padding:10px 16px;border-radius:6px;text-decoration:none;display:inline-block">Open APCL Manager</a></p>'
    || h
    || '<p style="margin:26px 0 0;color:#888;font-size:12px">Sent every morning by APCL Manager. Work each item in the app and report there — replies to this email go to the MD.</p></div>';
  x := 'Good morning ' || v_first || E',\n'
    || case when v_items + v_wait = 0 then 'Nothing is waiting for you today.'
         else 'You have ' || v_items || ' open follow-up(s) and ' || v_wait || ' item(s) waiting for you.' end
    || case when v_unread > 0 then ' ' || v_unread || ' unread notification(s) in the app.' else '' end
    || E'\nOpen APCL Manager: ' || v_app || E'\n' || x
    || E'\nSent every morning by APCL Manager. Replies go to the MD.';

  return jsonb_build_object(
    'subject', 'APCL morning summary, ' || to_char(v_today, 'FMDy FMDD Mon') || ': '
               || v_items || ' follow-up' || case when v_items = 1 then '' else 's' end || ', ' || v_wait || ' waiting',
    'html', h, 'text', x,
    'has_content', v_items + v_wait > 0 or u.role = 'md',
    'follow_ups', v_items, 'waiting', v_wait, 'unread', v_unread);
end $f$;
revoke execute on function public.fn_daily_summary(uuid) from public, anon, authenticated;

-- Queue the morning summaries. p_only: one person. p_redirect_to: send a preview to this address instead.
create or replace function public.queue_daily_summaries(p_only uuid default null, p_redirect_to text default null)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $f$
declare r record; d jsonb; v_n int := 0; v_key text; v_rows int;
begin
  for r in select up.id, up.full_name, au.email
             from user_profiles up join auth.users au on au.id = up.id
            where coalesce(up.is_active, true) and au.email is not null and au.email_confirmed_at is not null
              and up.role in ('md','ico','logistics_manager','assistant_production_manager','production_manager','store_officer','accountant','site_manager')
              and (p_only is null or up.id = p_only) loop
    d := fn_daily_summary(r.id);
    continue when d is null or not (d->>'has_content')::boolean;
    v_key := case when p_redirect_to is null then 'daily:' || lagos_today() || ':' || r.id
                  else 'preview:' || r.id || ':' || floor(extract(epoch from clock_timestamp()) * 1000) end;
    insert into email_outbox (to_email, recipient_id, kind, subject, body_html, body_text, idempotency_key)
    values (coalesce(p_redirect_to, r.email), r.id, case when p_redirect_to is null then 'daily_summary' else 'preview' end,
            case when p_redirect_to is null then '' else '[Preview for ' || initcap(r.full_name) || '] ' end || (d->>'subject'),
            d->>'html', d->>'text', v_key)
    on conflict (idempotency_key) do nothing;
    get diagnostics v_rows = row_count;
    v_n := v_n + v_rows;
  end loop;
  return v_n;
end $f$;
revoke execute on function public.queue_daily_summaries(uuid, text) from public, anon, authenticated;

-- Used only by the edge function (service role).
create or replace function public.claim_email_batch(p_limit integer default 20)
returns setof public.email_outbox
language sql
security definer
set search_path to 'public'
as $f$
  update email_outbox set status = 'sending', attempts = attempts + 1, updated_at = now()
   where id in (select id from email_outbox
                 where attempts < 3 and (status = 'pending' or (status = 'sending' and updated_at < now() - interval '10 minutes'))
                 order by created_at limit p_limit for update skip locked)
  returning *;
$f$;

create or replace function public.mark_email_result(p_id uuid, p_ok boolean, p_provider_id text default null, p_error text default null)
returns void
language sql
security definer
set search_path to 'public'
as $f$
  update email_outbox
     set status = case when p_ok then 'sent' when attempts >= 3 then 'failed' else 'pending' end,
         provider_id = coalesce(p_provider_id, provider_id), error = case when p_ok then null else left(p_error, 1000) end,
         sent_at = case when p_ok then now() else sent_at end, updated_at = now()
   where id = p_id;
$f$;
revoke execute on function public.claim_email_batch(integer) from public, anon, authenticated;
revoke execute on function public.mark_email_result(uuid, boolean, text, text) from public, anon, authenticated;
grant execute on function public.claim_email_batch(integer) to service_role;
grant execute on function public.mark_email_result(uuid, boolean, text, text) to service_role;

-- Ask the edge function to send whatever is queued (it runs after this transaction commits).
create or replace function public.fn_kick_email_sender()
returns bigint
language sql
security definer
set search_path to 'public'
as $f$
  select net.http_post(url := 'https://kcijsspzteglqqnffokb.supabase.co/functions/v1/send-email-outbox',
                       body := '{}'::jsonb, headers := '{"Content-Type": "application/json"}'::jsonb, timeout_milliseconds := 60000);
$f$;
revoke execute on function public.fn_kick_email_sender() from public, anon, authenticated;

create or replace function public.run_daily_summary_emails()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $f$
declare v int;
begin
  v := queue_daily_summaries();
  if v > 0 then perform fn_kick_email_sender(); end if;
  return v;
end $f$;
revoke execute on function public.run_daily_summary_emails() from public, anon, authenticated;
