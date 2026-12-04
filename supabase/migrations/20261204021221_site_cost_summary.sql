-- Site cost against budget at a glance (MD 4 Dec): production and delivery, line by
-- line and in total, over or within budget.
-- Basis (MD: as recommended): budget and actual quantities are both priced at the
-- bill's rates (Addendum No. 2: cement NGN 11,600/bag, dust NGN 12,500/t plus
-- haulage NGN 120,000 per 28.85 t trip, diesel NGN 2,000/L, site running cost
-- NGN 124,278.46 per production day incl. labour, loaders NGN 10/block, driver),
-- so the page shows usage against budget, not price swings. Spend at real prices is
-- shown alongside where the app has it.
-- Driver (MD): monthly pay spread over that month's trips (client-site loads and
-- Dutse waybills); for the current month only the days so far are counted.

alter table public.production_sites
  add column if not exists cement_price_budget numeric,
  add column if not exists dust_price_budget_per_t numeric,
  add column if not exists dust_haulage_budget_per_t numeric,
  add column if not exists site_opex_budget_per_day numeric,
  add column if not exists driver_budget_per_trip numeric;

update public.production_sites
   set cement_price_budget = 11600, dust_price_budget_per_t = 12500,
       dust_haulage_budget_per_t = round(120000 * 131 / 3780.0, 2),  -- 131 trips for 3,780 t in the bill
       site_opex_budget_per_day = 124278.46,
       driver_budget_per_trip = 985                                 -- NGN 300,000 for 305 loads of 9" in the bill
 where id in ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003');

-- Driver cost per delivery load: the driver's monthly pay (staff record, else the
-- site budget) spread over all his trips that month; the current month counts only
-- the days so far.
create or replace function public.fn_delivery_driver_costs(p_site_id uuid, p_from date, p_to date)
returns table (handover_id uuid, driver_id uuid, trip_cost numeric)
language sql
stable
security definer
set search_path to 'public'
as $f$
  with hv as (
    select h.id, h.site_id, h.handover_date d,
           coalesce(h.driver_staff_id,
                    (select st.id from staff st where upper(btrim(st.full_name)) = upper(btrim(h.driver_name)) limit 1),
                    v.assigned_driver_id) drv
      from block_handovers h left join vehicles v on v.id = h.vehicle_id),
  trips as (
    select drv, date_trunc('month', d)::date m, count(*) n
      from (select drv, d from hv union all select w.driver_id, w.waybill_date from waybills w where w.driver_id is not null) x
     where drv is not null group by 1, 2)
  select hv.id, hv.drv,
         case when hv.drv is null then null else
           coalesce((select nullif(monthly_salary, 0) from staff where id = hv.drv),
                    (select driver_monthly_budget from production_sites where id = p_site_id))
           * (least(lagos_today(), (date_trunc('month', hv.d) + interval '1 month - 1 day')::date) - date_trunc('month', hv.d)::date + 1)
           / extract(day from date_trunc('month', hv.d) + interval '1 month - 1 day')
           / nullif((select n from trips t where t.drv = hv.drv and t.m = date_trunc('month', hv.d)::date), 0) end
    from hv
   where hv.site_id = p_site_id and hv.d between p_from and p_to
$f$;
revoke execute on function public.fn_delivery_driver_costs(uuid, date, date) from public, anon, authenticated;

create or replace function public.fn_cost_line(p_key text, p_label text, p_unit text, p_bq numeric, p_aq numeric,
                                               p_ba numeric, p_aa numeric, p_spend numeric, p_complete boolean, p_note text)
returns jsonb
language sql
immutable
set search_path to 'public'
as $f$
  select jsonb_build_object('key', p_key, 'label', p_label, 'unit', p_unit,
    'budget_qty', p_bq, 'actual_qty', p_aq, 'budget_amount', round(p_ba), 'actual_amount', round(p_aa),
    'variance', case when p_ba is not null and p_aa is not null and p_complete then round(p_aa - p_ba) end,
    'over', case when p_ba is not null and p_aa is not null and p_complete then p_aa > p_ba end,
    'spend', round(p_spend), 'complete', p_complete, 'note', p_note)
$f$;

create or replace function public.site_cost_summary(p_site_id uuid, p_from date, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $f$
declare
  s production_sites%rowtype; q record; sp record; dc jsonb; dt jsonb;
  v_diesel_price numeric; v_dust_rate numeric; v_dmg numeric; v_lab numeric; v_opex numeric; v_mach numeric;
  v_driver numeric; v_driver_unknown int; v_repairs numeric; v_loads int; v_blocks int;
  v_prod jsonb := '[]'; v_del jsonb := '[]'; v_other jsonb := '[]';
  pb numeric; pa numeric; db numeric; da numeric; p_ok boolean; d_ok boolean;
begin
  if not has_any_role(array['md','ico','accountant','board_member','logistics_manager','production_manager','assistant_production_manager','store_officer'])
     or not can_see_site(p_site_id) then
    raise exception 'Not allowed for this site.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Choose a valid period.'; end if;
  select * into s from production_sites where id = p_site_id;
  if not found then raise exception 'Site not found.'; end if;
  v_diesel_price := coalesce(s.delivery_diesel_price_budget, 0);
  v_dust_rate := coalesce(s.dust_price_budget_per_t, 0) + coalesce(s.dust_haulage_budget_per_t, 0);

  -- Production quantities, day by day.
  with day as (
    select pl.date, sum(pl.quantity_produced) made,
           sum(pl.quantity_produced / nullif(sb.blocks_per_bag, 0)) bud_bags, sum(coalesce(pl.cement_bags, 0)) bags,
           sum(pl.quantity_produced * coalesce(sb.dust_kg_per_block, 0)) / 1000.0 bud_dust_t, sum(coalesce(pl.granite_dust_kg, 0)) / 1000.0 dust_t,
           sum(pl.quantity_produced * coalesce(sb.chippings_kg_per_block, 0)) / 1000.0 bud_chip_t, sum(coalesce(pl.chippings_kg, 0)) / 1000.0 chip_t,
           sum(pl.quantity_produced * coalesce(sb.diesel_l_per_1000, 0)) / 1000.0 bud_l_blocks, sum(coalesce(pl.diesel_litres, 0)) l
      from production_log pl left join site_block_standards sb on sb.site_id = pl.site_id and sb.block_type = pl.block_type
     where pl.site_id = p_site_id and pl.date between p_from and p_to group by pl.date)
  select count(*)::int days, coalesce(sum(made), 0) made, coalesce(sum(bud_bags), 0) bud_bags, coalesce(sum(bags), 0) bags,
         coalesce(sum(bud_dust_t), 0) bud_dust_t, coalesce(sum(dust_t), 0) dust_t,
         coalesce(sum(bud_chip_t), 0) bud_chip_t, coalesce(sum(chip_t), 0) chip_t,
         coalesce(sum(greatest(coalesce(s.diesel_l_per_day, 0), bud_l_blocks)), 0) bud_l, coalesce(sum(l), 0) l
    into q from day;

  -- Spend at real prices (materials issued to production with a cost).
  select sum(sm.total_cost) filter (where i.material = 'cement') cement, sum(sm.total_cost) filter (where i.material = 'dust') dust,
         sum(sm.total_cost) filter (where i.material = 'diesel') diesel
    into sp
    from stock_movements sm join inventory_items i on i.id = sm.item_id
   where sm.site_id = p_site_id and sm.date between p_from and p_to and sm.movement_type = 'out' and sm.issued_to = 'Production';

  select coalesce(sum(quantity_damaged), 0) into v_dmg from damage_log
   where site_id = p_site_id and date between p_from and p_to and stage in ('production', 'stacking');
  select coalesce(sum(total_daily_cost), 0) into v_lab from daily_roster where site_id = p_site_id and roster_date between p_from and p_to;
  select coalesce(sum(pr.amount) filter (where coalesce(ec.name, '') not in ('Raw Materials','Production Fuel','Delivery Fuel','Loading and Offloading','Truck Maintenance','External Haulage','Machine Maintenance')
                                           and coalesce(pr.purpose, '') !~* '(worker|labour|labor|wage|salar)'), 0),
         coalesce(sum(pr.amount) filter (where ec.name = 'Machine Maintenance'), 0)
    into v_opex, v_mach
    from payment_requests pr left join expense_categories ec on ec.id = pr.expense_category_id
   where pr.site_id = p_site_id and pr.status in ('disbursed', 'closed')
     and coalesce(pr.transaction_date, pr.created_at::date) between p_from and p_to;

  v_prod := v_prod
    || fn_cost_line('cement', 'Cement', 'bags', round(q.bud_bags, 1), q.bags, q.bud_bags * s.cement_price_budget, q.bags * s.cement_price_budget, sp.cement, true, null)
    || fn_cost_line('dust', 'Quarry dust (with haulage)', 't', round(q.bud_dust_t, 2), round(q.dust_t, 2), q.bud_dust_t * v_dust_rate, q.dust_t * v_dust_rate, sp.dust, true, null)
    || fn_cost_line('diesel', 'Production diesel', 'L', round(q.bud_l, 1), q.l, q.bud_l * v_diesel_price, q.l * v_diesel_price, sp.diesel, true, null)
    || fn_cost_line('running', 'Labour and site running costs', 'days', q.days, q.days, q.days * s.site_opex_budget_per_day, v_lab + v_opex, v_lab + v_opex, true,
                    'Labour from the daily roster NGN ' || to_char(v_lab, 'FM999,999,990') || ' + site costs paid NGN ' || to_char(v_opex, 'FM999,999,990'));
  if q.bud_chip_t > 0 or q.chip_t > 0 then
    v_other := v_other || fn_cost_line('chippings', '3/8 chippings', 't', round(q.bud_chip_t, 2), round(q.chip_t, 2), null, null, null, true, 'Not in the bill — quantity only');
  end if;
  v_other := v_other || fn_cost_line('breakage', 'Breakage (production and stacking)', 'blocks',
               round(q.made * (coalesce(s.production_breakage_pct, 0) + coalesce(s.stacking_breakage_pct, 0)) / 100.0), v_dmg, null, null, null, true,
               'Allowed ' || (coalesce(s.production_breakage_pct, 0) + coalesce(s.stacking_breakage_pct, 0)) || '% of blocks made');
  if v_mach > 0 then
    v_other := v_other || fn_cost_line('machine_repairs', 'Machine repairs', 'NGN', null, null, null, v_mach, v_mach, true, 'Not in the bill');
  end if;

  -- Delivery.
  dc := site_delivery_cost(p_site_id, p_from, p_to);
  dt := dc->'totals';
  v_loads := (dt->>'loads')::int; v_blocks := (dt->>'blocks')::int;
  select sum(trip_cost), (count(*) filter (where trip_cost is null))::int into v_driver, v_driver_unknown
    from fn_delivery_driver_costs(p_site_id, p_from, p_to);
  select coalesce(sum(cost), 0) into v_repairs from vehicle_maintenance
   where site_id = p_site_id and maintenance_date between p_from and p_to;

  if v_loads > 0 or (dt->>'fuel_entries')::int > 0 then
    v_del := v_del
      || fn_cost_line('truck_diesel', 'Truck diesel', 'L', (dt->>'budget_diesel_l')::numeric, (dt->>'actual_diesel_l')::numeric,
                      (dt->>'budget_diesel')::numeric, (dt->>'actual_diesel_l')::numeric * v_diesel_price, (dt->>'actual_diesel')::numeric,
                      true, case when (dt->>'open_tanks')::int > 0 then 'Diesel bought; ' || (dt->>'open_tanks') || ' tank(s) not empty yet' end)
      || fn_cost_line('loaders', 'Loading and offloading', 'blocks', v_blocks, v_blocks, (dt->>'budget_loading')::numeric,
                      coalesce((dt->>'actual_loading')::numeric, 0), (dt->>'actual_loading')::numeric,
                      (dt->>'loads_without_loading_paid')::int = 0,
                      case when (dt->>'loads_without_loading_paid')::int > 0 then (dt->>'loads_without_loading_paid') || ' load(s) not recorded' end)
      || fn_cost_line('driver', 'Driver', 'loads', v_loads, v_loads, v_loads * coalesce(s.driver_budget_per_trip, 0), v_driver, v_driver,
                      v_driver_unknown = 0,
                      'Monthly pay spread over the month''s trips' || case when v_driver_unknown > 0 then '; ' || v_driver_unknown || ' load(s) without a driver' else '' end);
  end if;
  if v_repairs > 0 then
    v_other := v_other || fn_cost_line('truck_repairs', 'Truck repairs', 'NGN', null, null, null, v_repairs, v_repairs, true, 'Not in the bill');
  end if;

  select coalesce(sum((e->>'budget_amount')::numeric), 0), coalesce(sum((e->>'actual_amount')::numeric), 0), bool_and((e->>'complete')::boolean)
    into pb, pa, p_ok from jsonb_array_elements(v_prod) e;
  select coalesce(sum((e->>'budget_amount')::numeric), 0), coalesce(sum((e->>'actual_amount')::numeric), 0), coalesce(bool_and((e->>'complete')::boolean), true)
    into db, da, d_ok from jsonb_array_elements(v_del) e;

  return jsonb_build_object(
    'site_id', p_site_id, 'site_name', s.name, 'contract_model', s.contract_model, 'from', p_from, 'to', p_to,
    'basis', 'Budget and actual quantities priced at the bill rates (Addendum No. 2). "Spend" is what the app shows was paid at real prices, where recorded.',
    'prices', jsonb_build_object('cement_per_bag', s.cement_price_budget, 'dust_per_t', s.dust_price_budget_per_t, 'dust_haulage_per_t', s.dust_haulage_budget_per_t,
                                 'diesel_per_l', v_diesel_price, 'site_running_per_day', s.site_opex_budget_per_day, 'driver_per_trip', s.driver_budget_per_trip),
    'production', jsonb_build_object('blocks_made', q.made, 'production_days', q.days, 'lines', v_prod,
        'budget_total', round(pb), 'actual_total', round(pa), 'variance', round(pa - pb), 'over', pa > pb, 'complete', p_ok,
        'budget_per_block', case when q.made > 0 then round(pb / q.made, 2) end, 'actual_per_block', case when q.made > 0 then round(pa / q.made, 2) end),
    'delivery', jsonb_build_object('loads', v_loads, 'blocks', v_blocks, 'lines', v_del,
        'budget_total', round(db), 'actual_total', round(da), 'variance', round(da - db), 'over', da > db, 'complete', d_ok,
        'budget_per_block', case when v_blocks > 0 then round(db / v_blocks, 2) end, 'actual_per_block', case when v_blocks > 0 then round(da / v_blocks, 2) end),
    'other', v_other,
    'overall', jsonb_build_object('budget_total', round(pb + db), 'actual_total', round(pa + da), 'variance', round(pa + da - pb - db),
        'over', pa + da > pb + db, 'complete', p_ok and d_ok,
        'not_in_bill_total', round(coalesce(v_mach, 0) + coalesce(v_repairs, 0))));
end $f$;
revoke execute on function public.site_cost_summary(uuid, date, date) from public, anon;
grant execute on function public.site_cost_summary(uuid, date, date) to authenticated;
