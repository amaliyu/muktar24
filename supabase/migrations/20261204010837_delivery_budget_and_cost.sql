-- Delivery budget and actual delivery cost at client sites (MD 4 Dec).
-- Budget = Addendum No. 2 BOQ (12 Oct 2026), which the MD says is the same for
-- both sites: delivery diesel 2,142 L for 121,869 gross 9" blocks = 7 L per load
-- of 400 (6": 766 L / 500 per load = 7 L), diesel NGN 2,000/L, loading/offloading
-- NGN 10 per block, driver NGN 150,000 a month.
-- Actuals: truck diesel in vehicle_fuel_log (new site_id), loader pay per load in
-- block_handovers.loading_paid. site_delivery_cost() compares them for a period.

alter table public.site_block_standards
  add column if not exists blocks_per_load integer,
  add column if not exists delivery_diesel_l_per_load numeric,
  add column if not exists loading_rate_per_block numeric;
alter table public.production_sites
  add column if not exists driver_monthly_budget numeric,
  add column if not exists delivery_diesel_price_budget numeric;
alter table public.vehicle_fuel_log add column if not exists site_id uuid references public.production_sites(id);
create index if not exists vehicle_fuel_log_site_date on public.vehicle_fuel_log (site_id, date);
alter table public.block_handovers add column if not exists loading_paid numeric;
alter table public.block_handovers drop constraint if exists block_handovers_loading_paid_check;
alter table public.block_handovers add constraint block_handovers_loading_paid_check check (loading_paid is null or loading_paid >= 0);

update public.site_block_standards
   set blocks_per_load = case when block_type like '6%' then 500 else 400 end,
       delivery_diesel_l_per_load = 7, loading_rate_per_block = 10,
       notes = coalesce(notes, '') || ' [4 Dec 2026: delivery budget from Addendum No. 2 BOQ, same for both sites (MD) — 7 L diesel per load (400 × 9" / 500 × 6"), loading/offloading NGN 10 per block]'
 where site_id in ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003');
update public.production_sites set driver_monthly_budget = 150000, delivery_diesel_price_budget = 2000
 where id in ('00000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003');

-- Budget vs actual delivery cost for a site over a period (by day and in total).
create or replace function public.site_delivery_cost(p_site_id uuid, p_from date, p_to date)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $f$
declare s production_sites%rowtype; v_price numeric; v_days jsonb; t record; v_driver numeric;
begin
  if not has_any_role(array['md','ico','accountant','board_member','logistics_manager','production_manager','assistant_production_manager','store_officer'])
     or not can_see_site(p_site_id) then
    raise exception 'Not allowed for this site.' using errcode = '42501';
  end if;
  if p_from is null or p_to is null or p_to < p_from then raise exception 'Choose a valid period.'; end if;
  select * into s from production_sites where id = p_site_id;
  if not found then raise exception 'Site not found.'; end if;
  v_price := coalesce(s.delivery_diesel_price_budget, 0);
  v_driver := round(coalesce(s.driver_monthly_budget, 0) * (p_to - p_from + 1) / 30.0);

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

  return jsonb_build_object(
    'site_id', p_site_id, 'site_name', s.name, 'from', p_from, 'to', p_to,
    'yardsticks', jsonb_build_object('diesel_price', v_price, 'driver_monthly', s.driver_monthly_budget,
       'by_block_type', (select coalesce(jsonb_agg(jsonb_build_object('block_type', block_type, 'blocks_per_load', blocks_per_load,
                          'diesel_l_per_load', delivery_diesel_l_per_load, 'loading_rate_per_block', loading_rate_per_block)), '[]'::jsonb)
                          from site_block_standards where site_id = p_site_id)),
    'days', v_days,
    'totals', jsonb_build_object(
      'loads', t.loads, 'blocks', t.blocks,
      'budget_diesel_l', t.budget_l, 'budget_diesel', t.budget_l * v_price,
      'budget_loading', t.budget_loading, 'budget_driver', v_driver,
      'budget_total', t.budget_l * v_price + t.budget_loading + v_driver,
      'actual_diesel_l', t.actual_l, 'actual_diesel', t.actual_diesel, 'fuel_entries', t.fuel_entries,
      'actual_loading', t.actual_loading, 'loads_without_loading_paid', t.loading_missing,
      'actual_recorded_total', t.actual_diesel + coalesce(t.actual_loading, 0),
      'actual_diesel_l_per_load', case when t.loads > 0 then round(t.actual_l / t.loads, 2) end,
      'budget_diesel_l_per_load', case when t.loads > 0 then round(t.budget_l / t.loads, 2) end,
      'diesel_variance', t.actual_diesel - t.budget_l * v_price,
      'loading_variance', case when t.loading_missing = 0 and t.loads > 0 then t.actual_loading - t.budget_loading end));
end $f$;
revoke execute on function public.site_delivery_cost(uuid, date, date) from public, anon;
grant execute on function public.site_delivery_cost(uuid, date, date) to authenticated;

-- MD 4 Dec: for the 3 Dec Kado deliveries diesel was bought once, 30 L for each truck at about NGN 1,890/L.
-- Yellow's request is in WhatsApp on 1 Dec 22:04 (30 L, NGN 56,700); Green's purchase date is not confirmed.
insert into public.vehicle_fuel_log (vehicle_id, date, litres_dispensed, cost_per_litre, total_cost, purpose, site_id, notes)
values
  ('70201f56-c727-4576-8708-eb149d15fab8', '2026-12-01', 30, 1890, 56700, 'delivery', '00000000-0000-4000-8000-000000000002',
   'For the 3 Dec Kado deliveries (MD 4 Dec). WhatsApp request by Abubakar 1 Dec 22:04, NGN 1,890/L.'),
  ('2539b204-05bf-48e7-a8cf-a55f5a7ae2f3', '2026-12-03', 30, 1890, 56700, 'delivery', '00000000-0000-4000-8000-000000000002',
   'For the 3 Dec Kado deliveries (MD 4 Dec: 30 L at about NGN 1,890/L). Purchase date to be confirmed by the ICO.');
