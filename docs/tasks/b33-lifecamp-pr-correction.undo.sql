-- b33 undo — DRAFT for review (v6). Run only with the MD's specific go-ahead, including the DELETE of the 12 expenses
-- that b33 created (AGENTS.md §7). One transaction; aborts if anything has changed or been linked since b33.
-- Uses ops.change_pins: the reviewed pins (requests, 00199/00167 expenses) and the 12 'created' expense pins b33 wrote.
-- Restores the business data exactly. Notices are never set back to unread (no email, MD 29 Dec).
-- b33's 26 audit rows are kept and 14 reversal rows are added. The pins stay as the record.
do $b33u$
declare
  c_lc    constant uuid := '00000000-0000-4000-8000-000000000003';
  c_kado  constant uuid := '00000000-0000-4000-8000-000000000002';
  c_src   constant uuid := 'c93f16c4-d13b-4984-a13f-f8ada3751d24';
  c_mm    constant uuid := '1a8b39ac-edfb-42e1-96dc-fb0a4c8e5c76';
  c_pf    constant uuid := '8258bb37-8c04-4663-a013-5342ddaa7c75';
  c_rm    constant uuid := '239e1fdd-3b13-479a-bc96-bb6a1de0a89a';
  c_seal  constant text := '7c032ea493272f4680254b202332a5c6';
  c_actor constant text := 'Backfill b33 (Claude, MD go-ahead)';
  c_undo  constant text := 'Undo b33 (Claude, MD go-ahead)';
  v_u timestamptz := now();
  v_t timestamptz; v_t2 timestamptz; v_n int; v_sum numeric; v_acct int;
  v_167 uuid; v_199 uuid; v_e167 uuid; v_e199 uuid; v_exp_ids uuid[]; v_pr_ids uuid[];
  r record;
begin
  -- Serialise against SPV month computation, hold the pins, and block new links to these records while the undo runs.
  lock table public.ndc_periods in access exclusive mode;
  lock table ops.change_pins in share row exclusive mode;
  lock table public.receipts, public.bank_transactions, public.bank_transaction_match_audit, public.daily_roster,
             public.material_receipts, public.vehicle_maintenance, public.vehicle_fuel_log, public.external_haulage_log,
             public.stock_movements, public.pr_evidence_reminders, public.supplier_transactions in share mode;

  drop table if exists pg_temp.b33_und;
  create temp table b33_und (ref text primary key, amount numeric not null, bank_date date not null,
    cat_before uuid, cat_after uuid not null, fund_before text, fund_after text) on commit drop;
  insert into pg_temp.b33_und values
    ('APC-PR-00161',   9500, '2026-11-21', null, c_mm, 'operating', null),
    ('APC-PR-00169',  57900, '2026-11-19', c_rm, c_pf, 'diesel',    null),
    ('APC-PR-00177',  42000, '2026-12-02', null, c_mm, 'operating', null),
    ('APC-PR-00178',  50800, '2026-12-01', null, c_mm, 'operating', null),
    ('APC-PR-00179',  13500, '2026-12-01', null, c_mm, 'operating', null),
    ('APC-PR-00181',  56700, '2026-12-02', c_pf, c_pf, 'diesel',    null),
    ('APC-PR-00183', 113400, '2026-12-06', c_pf, c_pf, 'diesel',    null),
    ('APC-PR-00197',   5000, '2026-12-15', c_mm, c_mm, null,        null),
    ('APC-PR-00198',   9450, '2026-12-15', c_mm, c_mm, null,        null),
    ('APC-PR-00201',  40000, '2026-12-15', c_mm, c_mm, null,        null),
    ('APC-PR-00202',  59600, '2026-12-16', c_pf, c_pf, 'diesel',    null),
    ('APC-PR-00203',  30000, '2026-12-16', c_mm, c_mm, null,        null);

  -- The pins: the reviewed set unchanged, and exactly 12 created expense pins.
  if (select md5(string_agg(concat_ws('|', kind, ref, pinned_id, detail::text), ',' order by kind, ref, pinned_id))
        from ops.change_pins where change_id = 'b33' and stage = 'reviewed') is distinct from c_seal then
    raise exception 'b33 undo abort: the reviewed pins are missing or have changed';
  end if;
  select array_agg(pinned_id), count(*) into v_exp_ids, v_n
    from ops.change_pins where change_id = 'b33' and stage = 'created' and kind = 'expense_created';
  if v_n <> 12 or (select count(*) from ops.change_pins where change_id = 'b33' and stage = 'created') <> 12 then
    raise exception 'b33 undo abort: expected exactly 12 created expense pins';
  end if;

  -- b33's transaction time, from its own audit rows.
  select min(created_at), max(created_at), count(*) into v_t, v_t2, v_n from public.payment_request_audit where actor_name = c_actor;
  if v_n <> 26 or v_t <> v_t2 then raise exception 'b33 undo abort: b33 audit rows are % (expected 26, one time)', v_n; end if;
  if exists (select 1 from public.payment_request_audit where actor_name = c_undo) then
    raise exception 'b33 undo abort: already undone';
  end if;

  -- The pinned requests, locked.
  perform 1 from public.payment_requests pr join ops.change_pins p on p.pinned_id = pr.id
   where p.change_id = 'b33' and p.kind = 'request' for update of pr;
  select array_agg(pr.id) into v_pr_ids
    from public.payment_requests pr join pg_temp.b33_und t on t.ref = pr.reference
    join ops.change_pins p on p.change_id = 'b33' and p.kind = 'request' and p.ref = pr.reference and p.pinned_id = pr.id;
  select p.pinned_id into v_199 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'request' and p.ref = 'APC-PR-00199';
  select p.pinned_id into v_167 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'request' and p.ref = 'APC-PR-00167';
  select p.pinned_id into v_e199 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'expense' and p.ref = 'APC-PR-00199';
  select p.pinned_id into v_e167 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'expense' and p.ref = 'APC-PR-00167';
  if cardinality(v_pr_ids) <> 12 or v_199 is null or v_167 is null or v_e199 is null or v_e167 is null then
    raise exception 'b33 undo abort: a pinned request or expense is missing';
  end if;

  -- Preconditions: everything exactly as b33 left it, and nothing done since.
  select count(*) into v_n
    from public.payment_requests pr join pg_temp.b33_und t on t.ref = pr.reference
   where pr.id = any(v_pr_ids) and pr.site_id = c_lc and pr.status = 'disbursed' and pr.amount = t.amount
     and pr.bank_account_id = c_src and pr.transaction_date = t.bank_date and pr.evidence_due_on is null
     and pr.client_fund is not distinct from t.fund_after and pr.order_item_id is null and not pr.paid_to_requester
     and pr.expense_category_id = t.cat_after
     and (select count(*) from public.payment_request_audit a where a.payment_request_id = pr.id) = 4;
  if v_n <> 12 then raise exception 'b33 undo abort: % of 12 requests are as b33 left them', v_n; end if;

  if exists (select 1 from public.payment_request_audit a
              where (a.payment_request_id = any(v_pr_ids) or a.payment_request_id in (v_199, v_167)) and a.created_at > v_t) then
    raise exception 'b33 undo abort: a request changed or was audited after b33';
  end if;

  -- The 12 created expenses and the two existing ones, locked; the 12 exactly the pinned ones, every column still as the
  -- posting trigger wrote it at b33, and still as recorded in their created pins.
  perform 1 from public.expenses where id = any(v_exp_ids) or id in (v_e199, v_e167) for update;
  select count(*), sum(e.amount) into v_n, v_sum
    from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join pg_temp.b33_und t on t.ref = pr.reference
    join ops.change_pins p on p.change_id = 'b33' and p.stage = 'created' and p.pinned_id = e.id and p.ref = pr.reference
   where e.id = any(v_exp_ids) and pr.id = any(v_pr_ids) and (p.detail->>'request_id')::uuid = pr.id
     and e.created_at = v_t and e.updated_at is null and e.amount = t.amount and e.expense_date = t.bank_date
     and e.category_id = t.cat_after and e.site_id = c_lc
     and e.description is not distinct from pr.purpose and e.vendor is not distinct from pr.payee_name
     and e.paid_to is not distinct from pr.payee_name and e.supplier_id is not distinct from pr.supplier_id
     and e.status = 'approved' and e.approval_status = 'approved' and e.approved_by is null and e.receipt_url is null
     and e.approval_date in (v_t::date, (v_t at time zone 'UTC')::date, (v_t at time zone 'Africa/Lagos')::date)
     and e.ingestion_source = 'payment_request' and e.notes = 'Auto-created from ' || pr.reference
     and e.daily_roster_id is null and e.payroll_run_id is null and e.payroll_line_id is null and e.truck_loading_log_id is null
     and e.amount = (p.detail->>'amount')::numeric and e.expense_date = (p.detail->>'expense_date')::date
     and e.category_id = (p.detail->>'category_id')::uuid;
  if v_n <> 12 or v_sum <> 487850
     or (select count(*) from public.expenses where payment_request_id = any(v_pr_ids)) <> 12 then
    raise exception 'b33 undo abort: the 12 expenses are not exactly as b33 created them';
  end if;

  -- Nothing has been linked to the 14 requests (beyond their own expenses) or to any of the 14 expenses.
  if exists (select 1 from public.receipts where expense_id = any(v_exp_ids) or expense_id in (v_e199, v_e167))
     or exists (select 1 from public.supplier_transactions where linked_expense_id = any(v_exp_ids) or linked_expense_id in (v_e199, v_e167))
     or exists (select 1 from public.vehicle_maintenance where linked_expense_id = any(v_exp_ids) or linked_expense_id in (v_e199, v_e167))
     or exists (select 1 from public.bank_transactions where matched_to_id = any(v_exp_ids) or matched_to_id in (v_e199, v_e167)
                  or matched_to_id = any(v_pr_ids) or matched_to_id in (v_199, v_167))
     or exists (select 1 from public.bank_transaction_match_audit where matched_to_id = any(v_exp_ids) or matched_to_id in (v_e199, v_e167)
                  or matched_to_id = any(v_pr_ids) or matched_to_id in (v_199, v_167))
     or exists (select 1 from public.daily_roster where payment_request_id = any(v_pr_ids) or payment_request_id in (v_199, v_167))
     or exists (select 1 from public.material_receipts where payment_request_id = any(v_pr_ids) or payment_request_id in (v_199, v_167))
     or exists (select 1 from public.vehicle_maintenance where payment_request_id = any(v_pr_ids) or payment_request_id in (v_199, v_167))
     or exists (select 1 from public.vehicle_fuel_log where payment_request_id = any(v_pr_ids) or payment_request_id in (v_199, v_167))
     or exists (select 1 from public.external_haulage_log where payment_request_id = any(v_pr_ids) or payment_request_id in (v_199, v_167))
     or exists (select 1 from public.stock_movements where payment_request_id = any(v_pr_ids) or payment_request_id in (v_199, v_167))
     or exists (select 1 from public.pr_evidence_reminders where payment_request_id = any(v_pr_ids) or payment_request_id in (v_199, v_167)) then
    raise exception 'b33 undo abort: a receipt, supplier, bank match, roster, stock, vehicle, haulage or evidence record is now linked';
  end if;

  if exists (select 1 from public.ndc_periods where site_id in (c_lc, c_kado)
              and period_month between '2026-11-01' and '2026-12-01' and status <> 'voided') then
    raise exception 'b33 undo abort: an SPV month (Nov or Dec 2026) now exists at Life Camp or Kado';
  end if;

  if (select count(*) from public.payment_requests where id = v_199 and site_id = c_kado and status = 'disbursed' and amount = 88000
        and transaction_date = '2026-12-14' and client_fund is null and expense_category_id = c_mm) <> 1
     or (select count(*) from public.expenses where payment_request_id = v_199) <> 1
     or (select count(*) from public.expenses where id = v_e199 and payment_request_id = v_199 and site_id = c_kado and amount = 88000
           and expense_date = '2026-12-14' and category_id = c_mm and status = 'approved') <> 1 then
    raise exception 'b33 undo abort: APC-PR-00199 or its expense is not as b33 left it';
  end if;
  if (select count(*) from public.payment_requests where id = v_167 and site_id = c_lc and status = 'disbursed' and amount = 57900
        and transaction_date = '2026-11-16' and client_fund is null and expense_category_id is null) <> 1
     or (select count(*) from public.expenses e join ops.change_pins p on p.change_id = 'b33' and p.kind = 'expense' and p.pinned_id = e.id
          where e.id = v_e167 and e.payment_request_id = v_167 and e.site_id = c_lc and e.amount = (p.detail->>'amount')::numeric
            and e.expense_date = (p.detail->>'expense_date')::date and e.category_id is not distinct from (p.detail->>'category_id')::uuid
            and e.status = p.detail->>'status') <> 1 then
    raise exception 'b33 undo abort: APC-PR-00167 is not as b33 left it';
  end if;

  select count(*) into v_acct from public.user_profiles where role = 'accountant' and is_active;

  -- 1. Remove the 12 expenses b33 created, by their pinned ids (MD-specific DELETE approval required).
  delete from public.expenses where id = any(v_exp_ids);
  get diagnostics v_n = row_count;
  if v_n <> 12 then raise exception 'b33 undo abort: deleted % expenses', v_n; end if;

  -- 2. Back to md_approved with the original fields (literal category ids). Guard on for the status write only.
  perform set_config('app.payment_request_guard', 'on', true);
  update public.payment_requests pr
     set status = 'md_approved', bank_account_id = null, transaction_date = null,
         expense_category_id = t.cat_before, client_fund = t.fund_before
    from pg_temp.b33_und t
   where t.ref = pr.reference and pr.id = any(v_pr_ids) and pr.status = 'disbursed';
  get diagnostics v_n = row_count;
  perform set_config('app.payment_request_guard', 'off', true);
  if v_n <> 12 then raise exception 'b33 undo abort: restored % requests', v_n; end if;

  for r in select id from public.payment_requests where id = any(v_pr_ids) order by reference loop
    insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
    values (r.id, null, c_undo, null, 'b33_undo', 'disbursed', 'md_approved', 'b33 reversed on the MD''s instruction');
  end loop;

  -- 3. Notices: those this undo creates, and b33's "paid out" notices (no longer true), are read at once.
  --    The reminders b33 marked read stay read, so nothing reaches the daily summary or an email.
  update public.notifications n set read_at = v_u
   where n.related_id = any(v_pr_ids) and n.related_table = 'payment_requests' and n.created_at = v_u and n.read_at is null
     and n.title in ('Payment request ready to fund', 'Your payment request was approved');
  get diagnostics v_n = row_count;
  if v_n <> 12 * v_acct + 12 then raise exception 'b33 undo abort: % undo notices, expected %', v_n, 12 * v_acct + 12; end if;

  update public.notifications n set read_at = v_u
   where n.related_id = any(v_pr_ids) and n.related_table = 'payment_requests' and n.created_at = v_t
     and n.title = 'Your payment request was disbursed' and n.read_at is null;

  -- 4. APC-PR-00199 back to Life Camp; APC-PR-00167 back on the diesel fund.
  update public.payment_requests set site_id = c_lc where id = v_199;
  insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
  values (v_199, null, c_undo, null, 'site_correction', 'disbursed', 'disbursed', 'b33 reversed: back to Life Camp');
  update public.payment_requests set client_fund = 'diesel' where id = v_167;
  insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
  values (v_167, null, c_undo, null, 'fund_correction', 'disbursed', 'disbursed', 'b33 reversed: back on the diesel fund');

  -- 5. Postconditions: the before-state b33 checked for (notices aside).
  select count(*) into v_n
    from public.payment_requests pr join pg_temp.b33_und t on t.ref = pr.reference
   where pr.id = any(v_pr_ids) and pr.site_id = c_lc and pr.status = 'md_approved' and pr.amount = t.amount
     and pr.bank_account_id is null and pr.transaction_date is null and pr.evidence_due_on is null
     and pr.expense_category_id is not distinct from t.cat_before and pr.client_fund is not distinct from t.fund_before;
  if v_n <> 12 then raise exception 'b33 undo abort: % of 12 restored', v_n; end if;
  if exists (select 1 from public.expenses where payment_request_id = any(v_pr_ids)) then
    raise exception 'b33 undo abort: an expense remains';
  end if;
  if (select count(*) from public.expenses where id = v_e199 and site_id = c_lc and amount = 88000 and expense_date = '2026-12-14'
        and category_id = c_mm and status = 'approved') <> 1
     or (select count(*) from public.payment_requests where id = v_199 and site_id = c_lc) <> 1 then
    raise exception 'b33 undo abort: APC-PR-00199 is not back at Life Camp';
  end if;
  if (select client_fund from public.payment_requests where id = v_167) is distinct from 'diesel' then
    raise exception 'b33 undo abort: APC-PR-00167 is not back on the diesel fund';
  end if;
  if (select count(*) from public.payment_request_audit where actor_name = c_undo and created_at = v_u) <> 14 then
    raise exception 'b33 undo abort: expected 14 reversal audit rows';
  end if;
  if exists (select 1 from public.notifications n where n.created_at = v_u and n.read_at is null) then
    raise exception 'b33 undo abort: an unread notice was created';
  end if;
  if exists (select 1 from public.email_outbox where created_at = v_u) then
    raise exception 'b33 undo abort: an email was queued';
  end if;
end
$b33u$;
