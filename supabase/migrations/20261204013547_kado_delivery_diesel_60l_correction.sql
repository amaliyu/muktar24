-- MD 4 Dec: each truck got 30 L for the Kado deliveries — 60 L in all (Green 24 Nov,
-- Yellow 1 Dec at NGN 1,890). The Yellow 28 Nov fill recorded earlier the same night
-- is removed; the 28 Nov WhatsApp request (30 L, NGN 57,900) goes to the ICO to explain.
-- Emmanuel James drove both trucks on 3 Dec, shuttling them between loading and
-- offloading (MD), so the handover driver records are right.
delete from public.vehicle_fuel_log
 where vehicle_id = '70201f56-c727-4576-8708-eb149d15fab8' and site_id = '00000000-0000-4000-8000-000000000002'
   and date = '2026-11-28' and litres_dispensed = 30 and total_cost = 57900;
