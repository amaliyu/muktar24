-- Delivery cost card: driver budgeted per trip (NGN 985 a load, from the bill) and the
-- driver's actual cost = monthly pay spread over that month's trips (MD 4 Dec), the
-- same basis as site_cost_summary. Adds actual_driver and loads_without_driver.

create or replace function public.site_delivery_cost(p_site_id uuid, p_from date, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $f$
declare s production_sites%rowtype; v_price numeric; v_days jsonb; t record; v_driver numeric;
        v_fills jsonb; m record; v_driver_actual numeric; v_driver_unknown int;
begin
  if not has_any_role(array['md','ico','accountant','board_member','logistics_manager','production_manager','assistant_production_manager','store_officer'])
     or not can_see_site(p_site_id) then
    raise exception 'Not allowed for this site.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Choose a valid period.'; end if;
  select * into s from production_sites where id = p_site_id;
  if not found then raise exception 'Site not found.'; end if;
  v_price := coalesce(s.delivery_diesel_price_budget, 0);

  with h as (
    select h.handover_date d, h.qty_handed_over q, h.loading_paid,
           coalesce(st.delivery_diesel_l_per_load, 0) l_load, coalesce(st.loading_rate_per_block, 0) rate
      from block_handovers h
      left join site_block_standards st on st.site_id = h.site_id and st.block_type = h.block_type
     where h.site_id = p_site_id and h.handover_date between p_from and p_to),
  hd as (select d, count(*)::int loads, sum(q)::int blocks, sum(l_load) budget_l, sum(q * rate) budget_loading,
                sum(loading_paid) actual_loading, (count(*) filter (where loading_paid is null))::int loading_missing
           from h group by d),
  f as (select date d, sum(litres_dispensed) l,
               sum(case when coalesce(total_cost, 0) > 0 then total_cost else litres_dispensed * coalesce(cost_per_litre, 0) end) amt,
               count(*)::int n
          from vehicle_fuel_log where site_id = p_site_id and date between p_from and p_to group by date)
  select coalesce(jsonb_agg(jsonb_build_object(
           'date', coalesce(hd.d, f.d), 'loads', coalesce(hd.loads, 0), 'blocks', coalesce(hd.blocks, 0),
           'budget_diesel_l', coalesce(hd.budget_l, 0), 'budget_diesel', coalesce(hd.budget_l, 0) * v_price,
           'budget_loading', coalesce(hd.budget_loading, 0),
           'actual_diesel_l', coalesce(f.l, 0), 'actual_diesel', coalesce(f.amt, 0), 'fuel_entries', coalesce(f.n, 0),
           'actual_loading', hd.actual_loading, 'loads_without_loading_paid', coalesce(hd.loading_missing, 0))
           order by coalesce(hd.d, f.d)), '[]'::jsonb)
    into v_days
    from hd full join f on f.d = hd.d;

  select coalesce(sum((e->>'loads')::int), 0)::int loads, coalesce(sum((e->>'blocks')::int), 0)::int blocks,
         coalesce(sum((e->>'budget_diesel_l')::numeric), 0) budget_l, coalesce(sum((e->>'budget_loading')::numeric), 0) budget_loading,
         sum((e->>'actual_loading')::numeric) actual_loading, coalesce(sum((e->>'loads_without_loading_paid')::int), 0)::int loading_missing,
         coalesce(sum((e->>'actual_diesel_l')::numeric), 0) actual_l, coalesce(sum((e->>'actual_diesel')::numeric), 0) actual_diesel,
         coalesce(sum((e->>'fuel_entries')::int), 0)::int fuel_entries
    into t from jsonb_array_elements(v_days) e;

  v_fills := site_delivery_fills(p_site_id, p_from, p_to);
  v_driver := t.loads * coalesce(s.driver_budget_per_trip, 0);
  select round(sum(trip_cost)), (count(*) filter (where trip_cost is null))::int into v_driver_actual, v_driver_unknown
    from fn_delivery_driver_costs(p_site_id, p_from, p_to);
  select coalesce(sum((e->>'litres')::numeric) filter (where (e->>'counts_in_measure')::boolean), 0) l,
         coalesce(sum((e->>'loads')::int) filter (where (e->>'counts_in_measure')::boolean), 0)::int loads,
         (count(*) filter (where (e->>'tank_open')::boolean))::int open_tanks
    into m from jsonb_array_elements(v_fills) e;

  return jsonb_build_object(
    'site_id', p_site_id, 'site_name', s.name, 'from', p_from, 'to', p_to,
    'yardsticks', jsonb_build_object('diesel_price', v_price, 'driver_monthly', s.driver_monthly_budget,
       'by_block_type', (select coalesce(jsonb_agg(jsonb_build_object('block_type', block_type, 'blocks_per_load', blocks_per_load,
                          'diesel_l_per_load', delivery_diesel_l_per_load, 'loading_rate_per_block', loading_rate_per_block)), '[]'::jsonb)
                          from site_block_standards where site_id = p_site_id)),
    'days', v_days,
    'fills', v_fills,
    'totals', jsonb_build_object(
      'loads', t.loads, 'blocks', t.blocks,
      'budget_diesel_l', t.budget_l, 'budget_diesel', t.budget_l * v_price,
      'budget_loading', t.budget_loading, 'budget_driver', v_driver,
      'budget_total', t.budget_l * v_price + t.budget_loading + v_driver,
      'actual_diesel_l', t.actual_l, 'actual_diesel', t.actual_diesel, 'fuel_entries', t.fuel_entries,
      'actual_loading', t.actual_loading, 'loads_without_loading_paid', t.loading_missing,
      'actual_driver', v_driver_actual, 'loads_without_driver', v_driver_unknown,
      'actual_recorded_total', t.actual_diesel + coalesce(t.actual_loading, 0) + coalesce(v_driver_actual, 0),
      'open_tanks', m.open_tanks,
      'measured_litres', m.l, 'measured_loads', m.loads,
      'measured_l_per_load', case when m.loads > 0 then round(m.l / m.loads, 2) end,
      'actual_diesel_l_per_load', case when m.loads > 0 then round(m.l / m.loads, 2) end,
      'budget_diesel_l_per_load', case when t.loads > 0 then round(t.budget_l / t.loads, 2) end,
      'diesel_variance', case when m.open_tanks = 0 then t.actual_diesel - t.budget_l * v_price end,
      'loading_variance', case when t.loading_missing = 0 and t.loads > 0 then t.actual_loading - t.budget_loading end));
end $f$;
revoke execute on function public.site_delivery_cost(uuid, date, date) from public, anon;
grant execute on function public.site_delivery_cost(uuid, date, date) to authenticated;
