-- Life Camp: on 29 Nov a second stock item "diesel " (owner apcl, no material) was
-- created and two diesel deliveries (30 L on 26 Nov, 30 L on 28 Nov) were recorded on
-- it instead of "DIESEL - LIFE CAMP (BILAAD-OWNED)". Move both deliveries and their
-- stock movements to the Bilaad diesel item (the stock ledger trigger moves the
-- stock and audits the change), drop the duplicate's line from the pending 27 Nov
-- count, and remove the duplicate. Quantities are unchanged (MD 3 Dec).
do $f$
declare v_dup uuid := '5e50763a-ce9a-4a65-837d-fd7dbaa1957c'; v_main uuid;
begin
  select id into v_main from inventory_items
   where site_id = '00000000-0000-4000-8000-000000000003' and material = 'diesel' and owner = 'client';
  if v_main is null then raise exception 'Bilaad diesel item not found'; end if;
  if not exists (select 1 from inventory_items where id = v_dup and site_id = '00000000-0000-4000-8000-000000000003') then
    raise exception 'Duplicate diesel item not found';
  end if;

  perform set_config('app.receipt_movement', 'on', true);
  update material_receipts set item_id = v_main, unit_cost = null where item_id = v_dup;
  update stock_movements set item_id = v_main, unit_cost = null, total_cost = null where item_id = v_dup;
  perform set_config('app.receipt_movement', 'off', true);

  if exists (select 1 from stock_movements where item_id = v_dup) or exists (select 1 from material_receipts where item_id = v_dup) then
    raise exception 'Duplicate diesel item still has records';
  end if;
  delete from stock_count_lines l using stock_counts c
   where l.count_id = c.id and l.item_id = v_dup and c.status = 'submitted';
  delete from inventory_items where id = v_dup;
end $f$;
