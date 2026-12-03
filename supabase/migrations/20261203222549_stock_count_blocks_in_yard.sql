-- Blocks in the yard on the stock count (Kayode's request, MD 3 Dec).
-- The count covered materials only; nobody checked the yard. Now a count can
-- carry one line per block type: counted vs the app's yard figure on the count day
-- (batches made up to that day - breakage after batching - handed over).
-- On approval: a SHORTAGE is posted as "lost in the yard" (damage_log stage
-- 'curing', on the oldest batches), so the ready-to-hand-over count stays honest;
-- a SURPLUS is not added — the site manager and ICO are told to record the
-- missing production.

create table if not exists public.stock_count_block_lines (
  id uuid primary key default gen_random_uuid(),
  count_id uuid not null references public.stock_counts(id) on delete cascade,
  block_type text not null,
  counted_qty integer not null check (counted_qty >= 0),
  system_qty integer,
  variance_qty integer,
  over_tolerance boolean not null default false,
  lost_posted integer not null default 0,
  note text,
  created_at timestamptz not null default now(),
  unique (count_id, block_type)
);
alter table public.stock_count_block_lines enable row level security;
create policy stock_count_block_lines_select on public.stock_count_block_lines for select to authenticated
  using (exists (select 1 from public.stock_counts c where c.id = count_id and can_see_site(c.site_id)
                 and has_any_role(array['md','ico','board_member','accountant','production_manager','assistant_production_manager','store_officer','logistics_manager'])));
grant select on public.stock_count_block_lines to authenticated;

-- The app's yard figure for one block type at a site at the end of a day.
create or replace function public.fn_site_blocks_as_of(p_site_id uuid, p_block_type text, p_date date)
returns integer
language sql
stable
security definer
set search_path to 'public'
as $f$
  select (coalesce((select sum(qty_accepted) from batches
                     where site_id = p_site_id and block_type = p_block_type and date_cured <= p_date), 0)
        - coalesce((select sum(d.quantity_damaged) from damage_log d
                     where d.site_id = p_site_id and d.block_type = p_block_type and d.date <= p_date
                       and (d.batch_id is not null or d.handover_id is not null)), 0)
        - coalesce((select sum(qty_handed_over) from block_handovers
                     where site_id = p_site_id and block_type = p_block_type and handover_date <= p_date), 0))::int
$f$;
revoke execute on function public.fn_site_blocks_as_of(uuid, text, date) from public, anon;
grant execute on function public.fn_site_blocks_as_of(uuid, text, date) to authenticated;

-- The count form needs the block types to count at a site.
create or replace function public.stock_count_sheet(p_site_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
begin
  if not has_any_role(array['md','ico']) or not can_see_site(p_site_id) then raise exception 'Not allowed for this site.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'site_id', p_site_id,
    'site_name', (select name from production_sites where id = p_site_id),
    'has_approved_count', exists (select 1 from stock_counts where site_id = p_site_id and status = 'approved'),
    'last_approved_date', (select max(count_date) from stock_counts where site_id = p_site_id and status = 'approved'),
    'items', coalesce((select jsonb_agg(jsonb_build_object('item_id', i.id, 'name', i.name, 'unit', i.unit, 'material', i.material, 'owner', i.owner)
                        order by i.material, i.name) from inventory_items i where i.site_id = p_site_id), '[]'::jsonb),
    'block_types', coalesce((select jsonb_agg(bt order by bt) from (
                        select distinct block_type bt from batches b join production_sites ps on ps.id = b.site_id
                         where b.site_id = p_site_id and ps.site_type = 'client_site'
                        union
                        select distinct block_type from production_log pl join production_sites ps on ps.id = pl.site_id
                         where pl.site_id = p_site_id and ps.site_type = 'client_site') x), '[]'::jsonb));
end $function$;

-- submit_stock_count gains p_block_lines: [{block_type, counted_qty, note}]
drop function if exists public.submit_stock_count(uuid, date, jsonb, text, boolean, text);
create or replace function public.submit_stock_count(p_site_id uuid, p_count_date date, p_lines jsonb, p_notes text default null,
                                                     p_is_opening boolean default false, p_late_reason text default null,
                                                     p_block_lines jsonb default '[]'::jsonb)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_id uuid; v_name text; s production_sites%rowtype; i record; v_line jsonb; v_qty numeric; v_sys numeric; v_var numeric;
        v_pct numeric; v_cost numeric; v_summary text := ''; v_total numeric := 0; v_flag boolean;
        b jsonb; v_bt text; v_bqty integer; v_bsys integer; v_bvar integer;
begin
  if not has_any_role(array['md','ico']) then raise exception 'Only the ICO or MD can record a stock count.'; end if;
  if not can_see_site(p_site_id) then raise exception 'You do not have access to that site.'; end if;
  select * into s from production_sites where id = p_site_id;
  if not found then raise exception 'Site not found.'; end if;
  if p_count_date is null then raise exception 'Choose the count date.'; end if;
  if exists (select 1 from stock_counts where site_id = p_site_id and count_date = p_count_date and status <> 'rejected') then
    raise exception 'A count for % already exists at this site. Ask the MD to reject it first if it is wrong.', to_char(p_count_date, 'FMDD Mon');
  end if;
  if exists (select 1 from stock_counts where site_id = p_site_id and status = 'approved' and count_date >= p_count_date) then
    raise exception 'A count on or after this date is already approved for this site. Count on a later date.';
  end if;
  if jsonb_typeof(coalesce(p_lines, 'null'::jsonb)) <> 'array' then raise exception 'Enter the counted quantities.'; end if;
  if jsonb_typeof(coalesce(p_block_lines, '[]'::jsonb)) <> 'array' then raise exception 'Block counts must be a list.'; end if;
  select full_name into v_name from user_profiles where id = auth.uid();

  insert into stock_counts (site_id, count_date, is_opening, notes, late_reason, counted_by, counted_by_name)
  values (p_site_id, p_count_date, coalesce(p_is_opening, false), nullif(btrim(p_notes), ''), nullif(btrim(p_late_reason), ''), auth.uid(), v_name)
  returning id into v_id;

  for i in select * from inventory_items where site_id = p_site_id order by material, name loop
    select x into v_line from jsonb_array_elements(p_lines) x where x->>'item_id' = i.id::text limit 1;
    if v_line is null or nullif(v_line->>'counted_qty', '') is null then raise exception 'Enter a count for %.', i.name; end if;
    v_qty := (v_line->>'counted_qty')::numeric;
    if v_qty < 0 then raise exception 'The count for % cannot be negative.', i.name; end if;
    v_sys := fn_stock_as_of(i.id, p_count_date);
    v_var := v_qty - v_sys;
    v_pct := case when abs(v_sys) > 0 then round(v_var / abs(v_sys) * 100, 1) end;
    v_cost := case when i.owner = 'client' then null else nullif(i.unit_cost, 0) end;
    v_flag := not coalesce(p_is_opening, false) and v_var <> 0 and (v_pct is null or abs(v_pct) > coalesce(s.variance_tolerance_pct, 5));
    insert into stock_count_lines (count_id, item_id, counted_qty, system_qty, variance_qty, variance_pct, unit_cost, variance_value, over_tolerance, note)
    values (v_id, i.id, v_qty, v_sys, v_var, v_pct, v_cost, case when v_cost is not null then round(v_var * v_cost, 2) end, v_flag,
            nullif(btrim(v_line->>'note'), ''));
    if v_var <> 0 then
      v_summary := v_summary || case when v_summary = '' then '' else '; ' end || initcap(coalesce(i.material, i.name)) || ' '
        || case when v_var > 0 then '+' else '' end
        || case when i.unit = 'kg' then round(v_var / 1000, 2) || ' t' else round(v_var, 1) || ' ' || i.unit end;
      v_total := v_total + coalesce(round(v_var * v_cost, 2), 0);
    end if;
  end loop;

  for b in select * from jsonb_array_elements(coalesce(p_block_lines, '[]'::jsonb)) loop
    v_bt := nullif(btrim(b->>'block_type'), '');
    if v_bt is null or not exists (select 1 from products where name = v_bt) then
      raise exception 'Choose a valid block type for the block count.';
    end if;
    if nullif(b->>'counted_qty', '') is null then raise exception 'Enter the number of % in the yard.', v_bt; end if;
    v_bqty := (b->>'counted_qty')::numeric::int;
    if v_bqty < 0 or (b->>'counted_qty')::numeric <> v_bqty then raise exception 'Count % as a whole number (0 or more).', v_bt; end if;
    v_bsys := fn_site_blocks_as_of(p_site_id, v_bt, p_count_date);
    v_bvar := v_bqty - v_bsys;
    insert into stock_count_block_lines (count_id, block_type, counted_qty, system_qty, variance_qty, over_tolerance, note)
    values (v_id, v_bt, v_bqty, v_bsys, v_bvar,
            not coalesce(p_is_opening, false) and v_bvar <> 0 and abs(v_bvar) > greatest(20, abs(v_bsys) * 0.01),
            nullif(btrim(b->>'note'), ''));
    if v_bvar <> 0 then
      v_summary := v_summary || case when v_summary = '' then '' else '; ' end || v_bt || ' '
        || case when v_bvar > 0 then '+' else '' end || v_bvar || ' blocks';
    end if;
  end loop;

  perform fn_notify_role('md', 'action_required', 'Stock count to approve: ' || s.name || ' ' || to_char(p_count_date, 'FMDD Mon'),
    case when coalesce(p_is_opening, false) then 'Opening count. ' else '' end
    || case when v_summary = '' then 'No difference from the app.' else v_summary || '. Value ₦' || to_char(v_total, 'FM999,999,999,990') || '.' end,
    'stock_counts', v_id);
  return v_id;
end $function$;
revoke execute on function public.submit_stock_count(uuid, date, jsonb, text, boolean, text, jsonb) from public, anon;
grant execute on function public.submit_stock_count(uuid, date, jsonb, text, boolean, text, jsonb) to authenticated;

create or replace function public.review_stock_count(p_count_id uuid, p_action text, p_note text default null)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare c stock_counts%rowtype; s production_sites%rowtype; l record; v_name text; v_sys numeric; v_var numeric; v_pct numeric;
        v_mov uuid; v_flags int := 0; v_total numeric := 0;
        bl record; v_bsys integer; v_bvar integer; v_left integer; v_take integer; bt record; v_last uuid; v_note text;
        v_surplus text := '';
begin
  if not has_any_role(array['md']) then raise exception 'Only the MD can approve or reject a stock count.'; end if;
  select * into c from stock_counts where id = p_count_id for update;
  if not found then raise exception 'Stock count not found.'; end if;
  if c.status <> 'submitted' then raise exception 'This count is already %.', c.status; end if;
  select * into s from production_sites where id = c.site_id;
  select full_name into v_name from user_profiles where id = auth.uid();

  if p_action = 'reject' then
    if coalesce(btrim(p_note), '') = '' then raise exception 'Say why the count is rejected.'; end if;
    update stock_counts set status = 'rejected', reviewed_by = auth.uid(), reviewed_by_name = v_name, reviewed_at = now(), review_note = btrim(p_note) where id = p_count_id;
    if c.counted_by is not null then
      perform fn_create_notification(c.counted_by, 'rejected', 'Stock count rejected: ' || s.name || ' ' || to_char(c.count_date, 'FMDD Mon'), btrim(p_note), 'stock_counts', p_count_id);
    end if;
    return;
  elsif p_action <> 'approve' then
    raise exception 'Unknown action.';
  end if;

  if exists (select 1 from stock_counts where site_id = c.site_id and status = 'approved' and count_date >= c.count_date) then
    raise exception 'A later count is already approved for this site. Reject this one.';
  end if;
  if s.day_status_from is not null and c.count_date >= s.day_status_from
     and not exists (select 1 from production_log where site_id = c.site_id and date = c.count_date)
     and not exists (select 1 from site_day_status where site_id = c.site_id and on_date = c.count_date) then
    raise exception 'Production (or a no-production day) for % is not recorded yet at %. Approve after it is, so the app''s stock is complete.',
      to_char(c.count_date, 'FMDD Mon'), s.name;
  end if;

  -- Recompute against the book stock as it stands now, then post the differences dated on the count day.
  perform set_config('app.stock_count_post', 'on', true);
  for l in select scl.*, i.name, i.unit, i.owner from stock_count_lines scl join inventory_items i on i.id = scl.item_id where scl.count_id = p_count_id loop
    v_sys := fn_stock_as_of(l.item_id, c.count_date);
    v_var := l.counted_qty - v_sys;
    v_pct := case when abs(v_sys) > 0 then round(v_var / abs(v_sys) * 100, 1) end;
    v_mov := null;
    if v_var <> 0 then
      insert into stock_movements (item_id, movement_type, quantity, unit_cost, total_cost, supplier, issued_to, reference, staff_name, date, notes)
      values (l.item_id, case when v_var > 0 then 'in' else 'out' end, abs(v_var), l.unit_cost,
              case when l.unit_cost is not null then round(abs(v_var) * l.unit_cost, 2) end,
              case when v_var > 0 then 'Stock count' end, case when v_var < 0 then 'Stock count' end,
              'COUNT-' || left(p_count_id::text, 8), v_name, c.count_date,
              case when c.is_opening then 'Opening stock count adjustment' else 'Stock count adjustment' end
                || ' (counted ' || l.counted_qty || ', app ' || v_sys || ')')
      returning id into v_mov;
    end if;
    update stock_count_lines
       set system_qty = v_sys, variance_qty = v_var, variance_pct = v_pct,
           variance_value = case when unit_cost is not null then round(v_var * unit_cost, 2) end,
           over_tolerance = not c.is_opening and v_var <> 0 and (v_pct is null or abs(v_pct) > coalesce(s.variance_tolerance_pct, 5)),
           adjustment_movement_id = v_mov
     where id = l.id;
  end loop;
  perform set_config('app.stock_count_post', 'off', true);

  -- Blocks in the yard: shortage posted as lost in the yard (oldest batches first); surplus only flagged.
  for bl in select * from stock_count_block_lines where count_id = p_count_id loop
    v_bsys := fn_site_blocks_as_of(c.site_id, bl.block_type, c.count_date);
    v_bvar := bl.counted_qty - v_bsys;
    v_left := 0;
    if v_bvar < 0 then
      v_left := -v_bvar;
      v_note := 'Lost in the yard — stock count of ' || to_char(c.count_date, 'FMDD Mon') || ' (counted ' || bl.counted_qty || ', app ' || v_bsys || ')';
      v_last := null;
      for bt in select id, qty_remaining from batches
                 where site_id = c.site_id and block_type = bl.block_type and date_cured <= c.count_date and coalesce(qty_remaining, 0) > 0
                 order by date_cured, created_at loop
        exit when v_left <= 0;
        v_take := least(v_left, bt.qty_remaining);
        insert into damage_log (date, block_type, stage, quantity_damaged, batch_id, site_id, notes, late_reason, recorded_by)
        values (c.count_date, bl.block_type, 'curing', v_take, bt.id, c.site_id, v_note,
                'Posted by the approved stock count of ' || to_char(c.count_date, 'FMDD Mon YYYY'), auth.uid());
        v_left := v_left - v_take;
        v_last := bt.id;
      end loop;
      if v_left > 0 then
        select id into v_last from batches where site_id = c.site_id and block_type = bl.block_type and date_cured <= c.count_date
         order by date_cured desc, created_at desc limit 1;
        if v_last is null then raise exception 'No batch of % at % to post the yard shortage against.', bl.block_type, s.name; end if;
        insert into damage_log (date, block_type, stage, quantity_damaged, batch_id, site_id, notes, late_reason, recorded_by)
        values (c.count_date, bl.block_type, 'curing', v_left, v_last, c.site_id, v_note,
                'Posted by the approved stock count of ' || to_char(c.count_date, 'FMDD Mon YYYY'), auth.uid());
      end if;
    elsif v_bvar > 0 then
      v_surplus := v_surplus || case when v_surplus = '' then '' else '; ' end || v_bvar || ' more ' || bl.block_type || ' than the app expects';
    end if;
    update stock_count_block_lines
       set system_qty = v_bsys, variance_qty = v_bvar,
           over_tolerance = not c.is_opening and v_bvar <> 0 and abs(v_bvar) > greatest(20, abs(v_bsys) * 0.01),
           lost_posted = greatest(-v_bvar, 0)
     where id = bl.id;
  end loop;

  update stock_counts set status = 'approved', reviewed_by = auth.uid(), reviewed_by_name = v_name, reviewed_at = now(), review_note = nullif(btrim(p_note), '')
   where id = p_count_id;
  select count(*) filter (where over_tolerance), coalesce(sum(variance_value), 0) into v_flags, v_total from stock_count_lines where count_id = p_count_id;
  v_flags := v_flags + (select count(*) from stock_count_block_lines where count_id = p_count_id and over_tolerance);
  perform fn_notify_site_users(c.site_id, 'info', 'Stock count approved: ' || s.name || ' ' || to_char(c.count_date, 'FMDD Mon'),
    'The app''s stock now matches the count.' || case when v_flags > 0 then ' ' || v_flags || ' line(s) outside tolerance.' else '' end,
    'stock_counts', p_count_id);
  if c.counted_by is not null then
    perform fn_create_notification(c.counted_by, 'approved', 'Stock count approved: ' || s.name || ' ' || to_char(c.count_date, 'FMDD Mon'),
      'Difference value ₦' || to_char(v_total, 'FM999,999,999,990') || '.', 'stock_counts', p_count_id);
  end if;
  if v_surplus <> '' then
    perform fn_notify_site_users(c.site_id, 'action_required', 'More blocks counted than recorded: ' || s.name,
      'The stock count of ' || to_char(c.count_date, 'FMDD Mon') || ' found ' || v_surplus || '. Record the missing production days.', 'stock_counts', p_count_id);
    perform fn_ico_follow_up_add('count-blocks-surplus:' || p_count_id,
      split_part(s.name, ' ', 1) || ' ' || to_char(c.count_date, 'FMDD Mon') || ' count: ' || v_surplus
        || '. Get the site manager to record the missing production (or explain), then report to the MD.',
      'stock_counts', p_count_id);
  end if;
end $function$;

-- Current app figures for a count, for the review screen (materials and blocks), as Approve will use them.
create or replace function public.stock_count_current_figures(p_count_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare c stock_counts%rowtype;
begin
  select * into c from stock_counts where id = p_count_id;
  if not found then raise exception 'Stock count not found.'; end if;
  if not has_any_role(array['md','ico']) or not can_see_site(c.site_id) then raise exception 'Not allowed for this site.' using errcode = '42501'; end if;
  return jsonb_build_object(
    'count_id', c.id,
    'items', coalesce((select jsonb_agg(jsonb_build_object('line_id', l.id, 'item_id', l.item_id,
                         'system_now', fn_stock_as_of(l.item_id, c.count_date),
                         'variance_now', l.counted_qty - fn_stock_as_of(l.item_id, c.count_date),
                         'value_now', case when l.unit_cost is not null then round((l.counted_qty - fn_stock_as_of(l.item_id, c.count_date)) * l.unit_cost, 2) end))
                       from stock_count_lines l where l.count_id = c.id), '[]'::jsonb),
    'blocks', coalesce((select jsonb_agg(jsonb_build_object('line_id', b.id, 'block_type', b.block_type,
                         'system_now', fn_site_blocks_as_of(c.site_id, b.block_type, c.count_date),
                         'variance_now', b.counted_qty - fn_site_blocks_as_of(c.site_id, b.block_type, c.count_date)))
                       from stock_count_block_lines b where b.count_id = c.id), '[]'::jsonb),
    'changed_since_submit', exists (
        select 1 from stock_count_lines l where l.count_id = c.id and l.system_qty is distinct from fn_stock_as_of(l.item_id, c.count_date))
      or exists (
        select 1 from stock_count_block_lines b where b.count_id = c.id and b.system_qty is distinct from fn_site_blocks_as_of(c.site_id, b.block_type, c.count_date)));
end $function$;
revoke execute on function public.stock_count_current_figures(uuid) from public, anon;
grant execute on function public.stock_count_current_figures(uuid) to authenticated;
