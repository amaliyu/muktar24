-- Deliveries dated on or before an approved stock count (MD 29 Nov).
-- The count already holds whatever was left of them, so they must not change
-- stock again (fn_stock_count_lock refused them, and Abubakar could not record
-- Life Camp's 17-23 Nov deliveries). They are still needed on record: supplied
-- against the requisition, and to check vendor invoices (Bilaad pays vendors).
-- * record_material_receipt: on/before the latest approved count -> receipt is
--   saved with supply_only = true, no stock movement, no stock or cost change.
-- * void_material_receipt: a supply-only receipt is voided without a reversal.
-- * update_material_receipt_details: vendor, delivery note/truck, photo, notes and
--   requisition can be filled in later; quantities and dates stay locked.
-- * Links Life Camp's 4 unlinked receipts to REQ-LIFECAMP-BIL-001.

alter table public.material_receipts add column if not exists supply_only boolean not null default false;

create or replace function public.record_material_receipt(p_item_id uuid, p_received_on date, p_qty_delivered numeric, p_qty_accepted numeric, p_rejection_reason text, p_supplier text, p_ref text, p_photo_path text, p_notes text, p_late_reason text default null, p_requisition_id uuid default null, p_unit_cost numeric default null, p_payment_request_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_item inventory_items%rowtype; v_id uuid; v_mov uuid; v_name text; v_role text; v_site text; v_site_type text;
        v_req client_requisitions%rowtype; v_cost numeric; v_pr payment_requests%rowtype; v_cat text; v_mech text;
        v_date date := coalesce(p_received_on, lagos_today()); v_lock date; v_supply_only boolean := false; v_notes text;
begin
  if not has_any_role(array['md','store_officer','production_manager','assistant_production_manager']) then
    raise exception 'You do not have permission to record material deliveries.';
  end if;
  select * into v_item from inventory_items where id = p_item_id for update;
  if not found then raise exception 'Stock item not found.'; end if;
  select site_type into v_site_type from production_sites where id = v_item.site_id;
  if p_qty_delivered is null or p_qty_delivered <= 0 then raise exception 'Delivered quantity must be more than zero.'; end if;
  if v_item.unit = 'kg' and p_qty_delivered > 100000 then
    raise exception 'That is % tonnes in one delivery. Check that you entered tonnes, not kilograms.', round(p_qty_delivered / 1000, 1);
  end if;
  if v_item.unit = 'litres' and p_qty_delivered > 40000 then raise exception '% litres in one delivery is more than a tanker holds. Check the quantity.', p_qty_delivered; end if;
  if v_item.unit = 'bags' and p_qty_delivered > 3000 then raise exception '% bags in one delivery is more than a trailer holds. Check the quantity.', p_qty_delivered; end if;
  if p_qty_accepted is null or p_qty_accepted < 0 or p_qty_accepted > p_qty_delivered then
    raise exception 'Accepted quantity must be between 0 and the delivered quantity.';
  end if;
  if p_qty_accepted < p_qty_delivered and coalesce(trim(p_rejection_reason),'') = '' then
    raise exception 'Give a reason for the rejected quantity.';
  end if;
  if p_requisition_id is not null then
    select * into v_req from client_requisitions where id = p_requisition_id;
    if not found then raise exception 'Requisition not found.'; end if;
    if v_req.site_id is distinct from v_item.site_id then raise exception 'That requisition is for a different site.'; end if;
    if v_req.status not in ('sent','client_approved') then
      raise exception 'Deliveries can only be recorded against a requisition that has been sent to the client (current: %).', v_req.status;
    end if;
  end if;
  if p_payment_request_id is not null then
    select * into v_pr from payment_requests where id = p_payment_request_id for update;
    if not found then raise exception 'Payment request not found.'; end if;
    if v_item.owner = 'client' then raise exception 'Client-supplied materials are not linked to APCL payment requests.'; end if;
    if v_pr.site_id is distinct from v_item.site_id then raise exception 'That payment request is for a different site.'; end if;
    if v_pr.status not in ('md_approved','funded','disbursed') then
      raise exception 'Link a delivery only to an approved or paid request (current: %).', v_pr.status;
    end if;
    select name, closure_mechanism into v_cat, v_mech from expense_categories where id = v_pr.expense_category_id;
    if v_mech is distinct from 'stock_movements' then raise exception 'That request is not for materials or fuel (category: %).', coalesce(v_cat, '-'); end if;
    if v_cat = 'Production Fuel' and coalesce(v_item.material, '') <> 'diesel' then raise exception 'A Production Fuel request can only be linked to a diesel delivery.'; end if;
    if v_cat = 'Raw Materials' and coalesce(v_item.material, '') = 'diesel' then raise exception 'Diesel is bought under Production Fuel, not Raw Materials.'; end if;
  end if;

  -- On or before the latest approved stock count: record for supply only.
  select max(count_date) into v_lock from stock_counts where site_id = v_item.site_id and status = 'approved';
  v_supply_only := v_lock is not null and v_date <= v_lock;

  if v_item.owner = 'client' then
    v_cost := null;
  else
    v_cost := case when p_unit_cost is not null and p_unit_cost > 0 then p_unit_cost end;
    if p_unit_cost is not null and p_unit_cost <= 0 then raise exception 'Price must be more than zero.'; end if;
    if v_cost is null and p_qty_accepted > 0 and v_site_type = 'client_site' and app_flag('site_delivery_price_required') then
      raise exception 'Enter the price per % for this delivery.', case v_item.unit when 'bags' then 'bag' when 'litres' then 'litre' when 'kg' then 'tonne' else v_item.unit end;
    end if;
  end if;

  v_notes := case when v_supply_only
                  then 'Before the ' || to_char(v_lock, 'FMDD Mon') || ' stock count — recorded for supply only, stock not changed.'
                       || coalesce(' ' || nullif(trim(p_notes), ''), '')
                  else p_notes end;

  select full_name, role into v_name, v_role from user_profiles where id = auth.uid();
  insert into material_receipts (site_id, item_id, received_on, qty_delivered, qty_accepted, rejection_reason,
      supplier_or_source, truck_or_waybill_ref, photo_path, notes, received_by_name, late_reason, requisition_id, unit_cost,
      payment_request_id, supply_only)
    values (v_item.site_id, p_item_id, v_date, p_qty_delivered, p_qty_accepted,
      nullif(trim(p_rejection_reason),''), p_supplier, p_ref, p_photo_path, v_notes, v_name, nullif(trim(p_late_reason),''),
      p_requisition_id, v_cost, p_payment_request_id, v_supply_only)
    returning id into v_id;
  if p_qty_accepted > 0 and not v_supply_only then
    if v_cost is not null then
      update inventory_items
         set unit_cost = case when coalesce(current_stock, 0) <= 0 or coalesce(unit_cost, 0) <= 0 then v_cost
                              else round((current_stock * unit_cost + p_qty_accepted * v_cost) / (current_stock + p_qty_accepted), 4) end
       where id = p_item_id;
    end if;
    insert into stock_movements (item_id, movement_type, quantity, supplier, reference, staff_name, date, notes, unit_cost, total_cost, payment_request_id)
      values (p_item_id, 'in', p_qty_accepted, p_supplier, 'RCPT-'||left(v_id::text,8), v_name,
              v_date, 'Material receipt (accepted quantity)',
              v_cost, case when v_cost is not null then round(p_qty_accepted * v_cost, 2) end, p_payment_request_id)
      returning id into v_mov;
    update inventory_items set current_stock = coalesce(current_stock,0) + p_qty_accepted, updated_at = now() where id = p_item_id;
    update material_receipts set stock_movement_id = v_mov where id = v_id;

    -- A paid request is closed by its delivery (evidence = this stock movement).
    if p_payment_request_id is not null and v_pr.status = 'disbursed' then
      perform set_config('app.payment_request_guard', 'on', true);
      update payment_requests set status = 'closed' where id = p_payment_request_id;
      perform set_config('app.payment_request_guard', 'off', true);
      insert into payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
      values (p_payment_request_id, auth.uid(), coalesce(v_name, 'System'), v_role, 'close', 'disbursed', 'closed',
              'Closed by delivery ' || 'RCPT-' || left(v_id::text, 8) || ' (' || p_qty_accepted || ' ' || v_item.unit || ' of ' || v_item.name || ')');
    end if;
  end if;
  if p_qty_accepted < p_qty_delivered then
    select name into v_site from production_sites where id = v_item.site_id;
    perform fn_notify_role('md', 'action_required', 'Material rejected at '||v_site,
      (p_qty_delivered - p_qty_accepted)||' '||v_item.unit||' of '||v_item.name||' rejected: '||trim(p_rejection_reason)
      ||case when v_item.owner = 'client' then '. Client-supplied — send the rejection notice to the client.' else '.' end,
      'material_receipts', v_id);
  end if;
  return v_id;
end $function$;

create or replace function public.void_material_receipt(p_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare r material_receipts%rowtype; v_mov uuid; v_name text; v_lock date; v_void_date date;
begin
  if not has_any_role(array['md','store_officer']) then raise exception 'Only the MD or Store Officer can void a delivery record.'; end if;
  if coalesce(trim(p_reason),'') = '' then raise exception 'Give a reason for voiding this delivery.'; end if;
  select * into r from material_receipts where id = p_id for update;
  if not found then raise exception 'Delivery record not found.'; end if;
  if r.voided then raise exception 'This delivery record is already void.'; end if;
  select full_name into v_name from user_profiles where id = auth.uid();
  select max(count_date) into v_lock from stock_counts where site_id = r.site_id and status = 'approved';
  v_void_date := case when v_lock is not null and r.received_on <= v_lock then lagos_today() else r.received_on end;
  if r.qty_accepted > 0 and not r.supply_only then
    insert into stock_movements (item_id, movement_type, quantity, reference, staff_name, date, notes)
      values (r.item_id, 'out', r.qty_accepted, 'RCPT-VOID-'||left(r.id::text,8), v_name, v_void_date,
              'Reversal of voided material receipt: '||trim(p_reason))
      returning id into v_mov;
    update inventory_items set current_stock = coalesce(current_stock,0) - r.qty_accepted, updated_at = now() where id = r.item_id;
  end if;
  update material_receipts set voided = true, void_reason = trim(p_reason), void_movement_id = v_mov where id = p_id;
end $function$;

create or replace function public.update_material_receipt_details(p_id uuid, p_supplier text, p_ref text, p_photo_path text, p_notes text, p_requisition_id uuid)
returns material_receipts
language plpgsql
security definer
set search_path to 'public'
as $function$
declare r material_receipts%rowtype; v_req client_requisitions%rowtype;
begin
  if not has_any_role(array['md','store_officer','production_manager','assistant_production_manager']) then
    raise exception 'You do not have permission to change delivery records.' using errcode = '42501';
  end if;
  select * into r from material_receipts where id = p_id for update;
  if not found then raise exception 'Delivery record not found.'; end if;
  if not can_see_site(r.site_id) then raise exception 'Not allowed for this site.' using errcode = '42501'; end if;
  if r.voided then raise exception 'This delivery record is void.'; end if;
  if p_requisition_id is not null then
    select * into v_req from client_requisitions where id = p_requisition_id;
    if not found then raise exception 'Requisition not found.'; end if;
    if v_req.site_id is distinct from r.site_id then raise exception 'That requisition is for a different site.'; end if;
    if v_req.status not in ('sent','client_approved','closed') then
      raise exception 'Link deliveries only to a requisition that has been sent to the client (current: %).', v_req.status;
    end if;
  end if;
  update material_receipts
     set supplier_or_source = nullif(trim(p_supplier), ''),
         truck_or_waybill_ref = nullif(trim(p_ref), ''),
         photo_path = coalesce(nullif(trim(p_photo_path), ''), photo_path),
         notes = nullif(trim(p_notes), ''),
         requisition_id = p_requisition_id
   where id = p_id
   returning * into r;
  return r;
end $function$;

revoke execute on function public.update_material_receipt_details(uuid, text, text, text, text, uuid) from public, anon;
grant execute on function public.update_material_receipt_details(uuid, text, text, text, text, uuid) to authenticated;

-- Life Camp: link the 4 earlier deliveries (17, 18, 21 Nov cement; 19 Nov diesel) to REQ-LIFECAMP-BIL-001.
update public.material_receipts mr
   set requisition_id = r.id
  from public.client_requisitions r
 where r.reference = 'REQ-LIFECAMP-BIL-001'
   and mr.site_id = r.site_id and mr.requisition_id is null and not mr.voided
   and mr.received_on between r.covers_from and r.needed_by;
