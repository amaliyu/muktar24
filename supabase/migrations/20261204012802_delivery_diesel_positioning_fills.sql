-- Yellow truck's 28 Nov diesel was also for the Kado deliveries (MD 4 Dec).
-- Fills that include the drive from Dutse to the site are marked "positioning":
-- they stay recorded (cost) but are kept out of the measured litres per load,
-- like a truck's first fill at a site.

alter table public.vehicle_fuel_log add column if not exists positioning boolean not null default false;
comment on column public.vehicle_fuel_log.positioning is 'Fill includes a drive to or from the site (e.g. filled in Dutse, driven to Kado) — not a true litres-per-load measure.';

insert into public.vehicle_fuel_log (vehicle_id, date, litres_dispensed, cost_per_litre, total_cost, purpose, site_id, positioning, notes)
values ('70201f56-c727-4576-8708-eb149d15fab8', '2026-11-28', 30, 1930, 57900, 'delivery', '00000000-0000-4000-8000-000000000002', true,
        'Yellow truck, for the Kado deliveries (MD 4 Dec). WhatsApp request by Abubakar 28 Nov 07:02, NGN 1,930/L. Same day: clutch repair NGN 11,500.');

update public.vehicle_fuel_log set positioning = true
 where site_id = '00000000-0000-4000-8000-000000000002'
   and ((vehicle_id = '2539b204-05bf-48e7-a8cf-a55f5a7ae2f3' and date = '2026-11-24')
     or (vehicle_id = '70201f56-c727-4576-8708-eb149d15fab8' and date = '2026-12-01'));

create or replace function public.site_delivery_fills(p_site_id uuid, p_from date, p_to date)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $f$
  with fills as (
    select f.id, f.vehicle_id, f.date, f.litres_dispensed l, f.positioning,
           case when coalesce(f.total_cost, 0) > 0 then f.total_cost else f.litres_dispensed * coalesce(f.cost_per_litre, 0) end amt,
           lead(f.date) over (partition by f.vehicle_id order by f.date, f.created_at) next_date,
           row_number() over (partition by f.vehicle_id order by f.date, f.created_at) = 1 first_fill
      from vehicle_fuel_log f where f.site_id = p_site_id),
  per_fill as (
    select fl.*, (select count(*)::int from block_handovers h
                   where h.site_id = p_site_id and h.vehicle_id = fl.vehicle_id and h.handover_date >= fl.date
                     and (fl.next_date is null or h.handover_date < fl.next_date)) loads
      from fills fl where fl.date between p_from and p_to)
  select coalesce(jsonb_agg(jsonb_build_object(
           'fuel_id', p.id, 'vehicle_id', p.vehicle_id,
           'vehicle', coalesce(nullif(btrim(v.vehicle_name), ''), v.vehicle_number), 'vehicle_number', v.vehicle_number,
           'date', p.date, 'litres', p.l, 'amount', p.amt, 'loads', p.loads,
           'tank_open', p.next_date is null, 'next_fill', p.next_date, 'first_fill', p.first_fill, 'positioning', p.positioning,
           'litres_per_load', case when p.loads > 0 then round(p.l / p.loads, 2) end,
           'counts_in_measure', p.next_date is not null and not p.first_fill and not p.positioning and p.loads > 0)
           order by v.vehicle_number, p.date), '[]'::jsonb)
    from per_fill p left join vehicles v on v.id = p.vehicle_id
$f$;
revoke execute on function public.site_delivery_fills(uuid, date, date) from public, anon, authenticated;
