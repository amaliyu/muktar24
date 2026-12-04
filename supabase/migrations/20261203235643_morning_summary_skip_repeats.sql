-- Morning summary: "Waiting for you" no longer repeats the follow-up items,
-- new-task notices and task reminders already listed above it (Kayode had 37
-- such repeats among 50), nor the ICO's explained warnings (his review items).

-- Unread action items for the morning summary, leaving out notices that only
-- repeat what the summary already lists: task reminders, new tasks, follow-up
-- items, and (for the ICO) explained warnings, which are his review items.
create or replace function public.fn_summary_waiting(p_user uuid)
returns setof public.notifications
language sql
stable
security definer
set search_path to 'public'
as $f$
  select n.* from notifications n
   where n.recipient_id = p_user and n.read_at is null and n.type = 'action_required'
     and n.created_at > now() - interval '14 days'
     and n.title not like 'Reminder:%' and n.title not like 'Follow up%' and n.title not like 'New task from the MD%'
     and not (n.title like 'Explained%' and exists (select 1 from user_profiles up where up.id = p_user and up.role = 'ico'))
$f$;
revoke execute on function public.fn_summary_waiting(uuid) from public, anon, authenticated;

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

  -- Unread items that need action, without repeats of the follow-ups listed above.
  select count(*) into v_wait from fn_summary_waiting(p_user);
  select count(*) into v_unread from notifications where recipient_id = p_user and read_at is null;
  if v_wait > 0 then
    h := h || '<h3 style="font-size:16px;margin:22px 0 6px">Waiting for you (' || v_wait || ')</h3><ul style="margin:0;padding-left:20px">';
    x := x || E'\nWAITING FOR YOU (' || v_wait || E')\n';
    for n in select * from fn_summary_waiting(p_user) order by created_at desc limit 15 loop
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
             (select count(*) from fn_summary_waiting(up.id))::int waiting,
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
