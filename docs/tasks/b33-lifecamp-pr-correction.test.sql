-- b33 rolled-back tests (AGENTS.md §7), v6. One DO block; ends with raise exception, so nothing is kept.
-- If ops.change_pins does not exist yet, the pins migration (DDL and capture) is run first inside this block; otherwise
-- the live pins are used. The capture, b33 and undo bodies are loaded unchanged as pg_temp functions; each scenario runs
-- in its own subtransaction and is rolled back before the next. No live record ids appear in this file.
-- Body md5 (text between the do quotes): pins a280d304e73051b1b472105b399075ab, b33 2a355a546077341fb6f7f525315646a1, undo cb40e64d68e106d39429346b19e1ab46.
do $t$
declare res jsonb := '{}'; v_msg text; b jsonb; a jsonb; v_md uuid; v_seal text;
begin
  execute $def$create function pg_temp.b33_pins_t() returns void language plpgsql as $fn$
declare
  c_lc    constant uuid := '00000000-0000-4000-8000-000000000003';
  c_mm    constant uuid := '1a8b39ac-edfb-42e1-96dc-fb0a4c8e5c76';
  c_pf    constant uuid := '8258bb37-8c04-4663-a013-5342ddaa7c75';
  c_rm    constant uuid := '239e1fdd-3b13-479a-bc96-bb6a1de0a89a';
  c_titles constant text[] := array['Payment request awaiting your approval','Payment request ready to fund','New payment request to check'];
  c_seal  constant text := '7c032ea493272f4680254b202332a5c6';  -- the reviewed seal (pins-check.sql, 29 Dec)
  v_n int;
begin
  if exists (select 1 from ops.change_pins where change_id = 'b33') then
    raise exception 'b33 pins abort: already captured';
  end if;

  -- Expected state of the 12 (the same table as b33 itself).
  drop table if exists pg_temp.b33_pin;
  create temp table b33_pin (ref text primary key, amount numeric not null, cat uuid, fund text) on commit drop;
  insert into pg_temp.b33_pin values
    ('APC-PR-00161',   9500, null, 'operating'), ('APC-PR-00169',  57900, c_rm, 'diesel'),
    ('APC-PR-00177',  42000, null, 'operating'), ('APC-PR-00178',  50800, null, 'operating'),
    ('APC-PR-00179',  13500, null, 'operating'), ('APC-PR-00181',  56700, c_pf, 'diesel'),
    ('APC-PR-00183', 113400, c_pf, 'diesel'),    ('APC-PR-00197',   5000, c_mm, null),
    ('APC-PR-00198',   9450, c_mm, null),        ('APC-PR-00201',  40000, c_mm, null),
    ('APC-PR-00202',  59600, c_pf, 'diesel'),    ('APC-PR-00203',  30000, c_mm, null);

  perform 1 from public.payment_requests
   where reference in (select ref from pg_temp.b33_pin) or reference in ('APC-PR-00167', 'APC-PR-00199') for update;

  -- The 14 requests: id, approval history and identity fingerprint (no payee or bank details).
  insert into ops.change_pins (change_id, stage, kind, ref, pinned_id, detail)
  select 'b33', 'reviewed', 'request', pr.reference, pr.id, jsonb_build_object(
           'audit_count', (select count(*) from public.payment_request_audit a where a.payment_request_id = pr.id),
           'last_audit',  (select a.id from public.payment_request_audit a where a.payment_request_id = pr.id order by a.created_at desc, a.id desc limit 1),
           'last_status', (select a.new_status from public.payment_request_audit a where a.payment_request_id = pr.id order by a.created_at desc, a.id desc limit 1),
           'id_md5', md5(concat_ws('|', pr.id, pr.reference, pr.purpose, pr.requested_by,
                                   extract(epoch from pr.created_at), pr.amount, pr.disbursement_method, pr.site_id)),
           'attachments', (select count(*) from public.payment_request_attachments x where x.payment_request_id = pr.id))
    from public.payment_requests pr
   where pr.reference in (select ref from pg_temp.b33_pin) or pr.reference in ('APC-PR-00167', 'APC-PR-00199');
  get diagnostics v_n = row_count;
  if v_n <> 14 then raise exception 'b33 pins abort: % requests found, expected 14', v_n; end if;

  -- Each pinned request is in the reviewed state.
  select count(*) into v_n
    from public.payment_requests pr join pg_temp.b33_pin t on t.ref = pr.reference
    join ops.change_pins p on p.change_id = 'b33' and p.kind = 'request' and p.pinned_id = pr.id
   where pr.site_id = c_lc and pr.status = 'md_approved' and pr.amount = t.amount and pr.disbursement_method = 'bank_transfer'
     and not pr.paid_to_requester and pr.order_item_id is null and pr.bank_account_id is null and pr.transaction_date is null
     and pr.evidence_due_on is null and pr.expense_category_id is not distinct from t.cat and pr.client_fund is not distinct from t.fund
     and (p.detail->>'audit_count')::int = 2 and p.detail->>'last_status' = 'md_approved';
  if v_n <> 12 then raise exception 'b33 pins abort: % of 12 requests in the reviewed state', v_n; end if;
  if (select count(*) from public.payment_requests pr join ops.change_pins p on p.change_id = 'b33' and p.kind = 'request' and p.pinned_id = pr.id
       where (pr.reference = 'APC-PR-00199' and pr.status = 'disbursed' and pr.amount = 88000 and pr.site_id = c_lc and pr.client_fund is null
              and pr.transaction_date = '2026-12-14' and pr.expense_category_id = c_mm)
          or (pr.reference = 'APC-PR-00167' and pr.status = 'disbursed' and pr.amount = 57900 and pr.site_id = c_lc and pr.client_fund = 'diesel'
              and pr.transaction_date = '2026-11-16' and pr.expense_category_id is null)) <> 2
     or (select count(*) from ops.change_pins where change_id = 'b33' and kind = 'request' and ref in ('APC-PR-00167', 'APC-PR-00199')
           and (detail->>'audit_count')::int = 1 and detail->>'last_status' = 'disbursed') <> 2 then
    raise exception 'b33 pins abort: APC-PR-00199 or APC-PR-00167 is not in the reviewed state';
  end if;

  -- The obsolete reminders on the 12 (MD 29 Dec: mark read, not delete): 12 + 12 + 6 = 30. Pinned whether read or not,
  -- so someone reading their bell before the capture does not change the seal; b33 marks read those still unread.
  insert into ops.change_pins (change_id, stage, kind, ref, pinned_id, detail)
  select 'b33', 'reviewed', 'reminder', pr.reference, n.id,
         jsonb_build_object('title', n.title, 'type', n.type, 'recipient_role', up.role)
    from public.notifications n
    join public.payment_requests pr on pr.id = n.related_id
    join public.user_profiles up on up.id = n.recipient_id
   where pr.reference in (select ref from pg_temp.b33_pin) and n.related_table = 'payment_requests'
     and n.type = 'action_required' and n.title = any(c_titles);
  get diagnostics v_n = row_count;
  if v_n <> 30
     or (select count(*) from ops.change_pins where change_id = 'b33' and kind = 'reminder' and detail->>'title' = c_titles[1]) <> 12
     or (select count(*) from ops.change_pins where change_id = 'b33' and kind = 'reminder' and detail->>'title' = c_titles[2]) <> 12
     or (select count(*) from ops.change_pins where change_id = 'b33' and kind = 'reminder' and detail->>'title' = c_titles[3]) <> 6 then
    raise exception 'b33 pins abort: reminders are % (expected 30: 12 approval, 12 funding, 6 check)', v_n;
  end if;

  -- The one expense each of APC-PR-00199 and APC-PR-00167.
  insert into ops.change_pins (change_id, stage, kind, ref, pinned_id, detail)
  select 'b33', 'reviewed', 'expense', pr.reference, e.id,
         jsonb_build_object('amount', e.amount, 'expense_date', e.expense_date, 'site_id', e.site_id, 'category_id', e.category_id,
                            'status', e.status)
    from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id
   where pr.reference in ('APC-PR-00167', 'APC-PR-00199');
  get diagnostics v_n = row_count;
  if v_n <> 2 then raise exception 'b33 pins abort: % expenses for 00167/00199, expected 2', v_n; end if;

  if (select count(*) from ops.change_pins where change_id = 'b33') <> 46 then
    raise exception 'b33 pins abort: expected 46 pins';
  end if;

  -- Nothing is linked to the 14 requests or to the two existing expenses (the reviewed state).
  if exists (select 1 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'request' and (
               exists (select 1 from public.daily_roster x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.material_receipts x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.vehicle_maintenance x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.vehicle_fuel_log x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.external_haulage_log x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.stock_movements x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.pr_evidence_reminders x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.bank_transactions x where x.matched_to_id = p.pinned_id)
            or exists (select 1 from public.bank_transaction_match_audit x where x.matched_to_id = p.pinned_id)))
     or exists (select 1 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'expense' and (
               exists (select 1 from public.receipts x where x.expense_id = p.pinned_id)
            or exists (select 1 from public.supplier_transactions x where x.linked_expense_id = p.pinned_id)
            or exists (select 1 from public.vehicle_maintenance x where x.linked_expense_id = p.pinned_id)
            or exists (select 1 from public.bank_transactions x where x.matched_to_id = p.pinned_id)
            or exists (select 1 from public.bank_transaction_match_audit x where x.matched_to_id = p.pinned_id))) then
    raise exception 'b33 pins abort: a roster, stock, receipt, vehicle, haulage, evidence, supplier or bank record is linked to the pinned records';
  end if;

  -- The capture must give the reviewed seal, or nothing is kept.
  if (select md5(string_agg(concat_ws('|', kind, ref, pinned_id, detail::text), ',' order by kind, ref, pinned_id))
        from ops.change_pins where change_id = 'b33' and stage = 'reviewed') is distinct from c_seal then
    raise exception 'b33 pins abort: the captured pins do not give the reviewed seal; a record changed after review';
  end if;
end
$fn$$def$;
  execute $def$create function pg_temp.b33_fwd_t() returns void language plpgsql as $fn$
declare
  c_lc    constant uuid := '00000000-0000-4000-8000-000000000003';  -- LIFECAMP-BIL
  c_kado  constant uuid := '00000000-0000-4000-8000-000000000002';  -- KADO-SEQ
  c_src   constant uuid := 'c93f16c4-d13b-4984-a13f-f8ada3751d24';  -- Moniepoint (Amantelcom) source account
  c_mm    constant uuid := '1a8b39ac-edfb-42e1-96dc-fb0a4c8e5c76';  -- Machine Maintenance
  c_pf    constant uuid := '8258bb37-8c04-4663-a013-5342ddaa7c75';  -- Production Fuel
  c_rm    constant uuid := '239e1fdd-3b13-479a-bc96-bb6a1de0a89a';  -- Raw Materials
  c_seal  constant text := '7c032ea493272f4680254b202332a5c6';      -- md5 of b33's reviewed pins (pins-check.sql)
  c_actor constant text := 'Backfill b33 (Claude, MD go-ahead)';
  v_t     timestamptz := now();   -- transaction time: every row this change creates carries it
  v_n int; v_sum numeric; v_acct int; v_unread uuid[];
  v_167 uuid; v_199 uuid; v_e167 uuid; v_e199 uuid;
  r record;
begin
  -- Serialise against SPV month computation (compute_ndc_period reads ndc_periods first), hold the pins still,
  -- and block new links to these records while the change runs (b33's own triggers are not blocked by its own locks).
  lock table public.ndc_periods in access exclusive mode;
  lock table ops.change_pins in share row exclusive mode;
  lock table public.receipts, public.bank_transactions, public.bank_transaction_match_audit, public.daily_roster,
             public.material_receipts, public.vehicle_maintenance, public.vehicle_fuel_log, public.external_haulage_log,
             public.stock_movements, public.pr_evidence_reminders, public.supplier_transactions,
             public.payment_request_attachments in share mode;

  -- 0. The pins: sealed, complete, and not used before.
  if (select md5(string_agg(concat_ws('|', kind, ref, pinned_id, detail::text), ',' order by kind, ref, pinned_id))
        from ops.change_pins where change_id = 'b33' and stage = 'reviewed') is distinct from c_seal then
    raise exception 'b33 abort: the reviewed pins are missing or have changed since review';
  end if;
  if (select count(*) from ops.change_pins where change_id = 'b33' and stage = 'reviewed' and kind = 'request') <> 14
     or (select count(*) from ops.change_pins where change_id = 'b33' and stage = 'reviewed' and kind = 'reminder') <> 30
     or (select count(*) from ops.change_pins where change_id = 'b33' and stage = 'reviewed' and kind = 'expense') <> 2 then
    raise exception 'b33 abort: pin counts are not 14 requests, 30 reminders, 2 expenses';
  end if;
  if exists (select 1 from ops.change_pins where change_id = 'b33' and stage = 'created') then
    raise exception 'b33 abort: b33 has already been applied (created pins exist)';
  end if;

  -- The 12 requests: the state before and after (spec v6 table). Business values only; ids come from the pins.
  drop table if exists pg_temp.b33_fwd;
  create temp table b33_fwd (ref text primary key, amount numeric not null, bank_date date not null,
    cat_before uuid, cat_after uuid not null, fund_before text, fund_after text) on commit drop;
  insert into pg_temp.b33_fwd values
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
  select count(*), sum(amount) into v_n, v_sum from pg_temp.b33_fwd;
  if v_n <> 12 or v_sum <> 487850 then raise exception 'b33 abort: request table is % rows / %', v_n, v_sum; end if;

  -- 1. Preconditions, under row locks on the pinned requests and the two existing expenses.
  perform 1 from public.payment_requests pr join ops.change_pins p on p.pinned_id = pr.id
   where p.change_id = 'b33' and p.kind = 'request' for update of pr;
  perform 1 from public.expenses e join ops.change_pins p on p.pinned_id = e.id
   where p.change_id = 'b33' and p.kind = 'expense' for update of e;

  if exists (select 1 from public.payment_request_audit a join ops.change_pins p on p.pinned_id = a.payment_request_id
              where p.change_id = 'b33' and p.kind = 'request' and (a.actor_name like 'Backfill b33%' or a.reason like '%b33%')) then
    raise exception 'b33 abort: b33 has already been applied to one of these requests';
  end if;

  if (select count(*) from public.expense_categories
       where (id, name) in ((c_mm, 'Machine Maintenance'), (c_pf, 'Production Fuel'), (c_rm, 'Raw Materials')) and is_active) <> 3 then
    raise exception 'b33 abort: a category id no longer has its name or is inactive';
  end if;
  if not coalesce((select is_active from public.bank_accounts where id = c_src), false) then
    raise exception 'b33 abort: source bank account missing or inactive';
  end if;
  if (select count(*) from public.production_sites where id in (c_lc, c_kado)) <> 2 then
    raise exception 'b33 abort: Life Camp or Kado site missing';
  end if;

  -- The 12: the pinned record, with its pinned identity and approval history, in the expected state.
  select count(*) into v_n
    from public.payment_requests pr
    join pg_temp.b33_fwd t on t.ref = pr.reference
    join ops.change_pins p on p.change_id = 'b33' and p.kind = 'request' and p.ref = pr.reference and p.pinned_id = pr.id
   where pr.site_id = c_lc and pr.status = 'md_approved' and pr.amount = t.amount
     and pr.disbursement_method = 'bank_transfer'
     and (pr.supplier_id is not null or coalesce(btrim(pr.payee_account_number), '') <> '')
     and not pr.paid_to_requester and pr.order_item_id is null
     and pr.bank_account_id is null and pr.transaction_date is null and pr.evidence_due_on is null
     and pr.expense_category_id is not distinct from t.cat_before
     and pr.client_fund is not distinct from t.fund_before
     and md5(concat_ws('|', pr.id, pr.reference, pr.purpose, pr.requested_by,
                       extract(epoch from pr.created_at), pr.amount, pr.disbursement_method, pr.site_id)) = p.detail->>'id_md5'
     and (select count(*) from public.payment_request_audit a where a.payment_request_id = pr.id) = (p.detail->>'audit_count')::int
     and (p.detail->>'audit_count')::int = 2
     and (select a.id from public.payment_request_audit a where a.payment_request_id = pr.id
           order by a.created_at desc, a.id desc limit 1) = (p.detail->>'last_audit')::uuid
     and p.detail->>'last_status' = 'md_approved'
     and (select a.new_status from public.payment_request_audit a where a.payment_request_id = pr.id
           order by a.created_at desc, a.id desc limit 1) = 'md_approved'
     and (select count(*) from public.payment_request_attachments x where x.payment_request_id = pr.id) = (p.detail->>'attachments')::int;
  if v_n <> 12 then raise exception 'b33 abort: % of 12 requests match the pinned identity, history and state', v_n; end if;

  -- Nothing is linked to the 14 requests (beyond 00199's and 00167's own expense) or to the two existing expenses.
  if exists (select 1 from public.expenses x join public.payment_requests pr on pr.id = x.payment_request_id join pg_temp.b33_fwd t on t.ref = pr.reference)
     or exists (select 1 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'request' and (
               exists (select 1 from public.daily_roster x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.material_receipts x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.vehicle_maintenance x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.vehicle_fuel_log x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.external_haulage_log x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.stock_movements x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.pr_evidence_reminders x where x.payment_request_id = p.pinned_id)
            or exists (select 1 from public.bank_transactions x where x.matched_to_id = p.pinned_id)
            or exists (select 1 from public.bank_transaction_match_audit x where x.matched_to_id = p.pinned_id)))
     or exists (select 1 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'expense' and (
               exists (select 1 from public.receipts x where x.expense_id = p.pinned_id)
            or exists (select 1 from public.supplier_transactions x where x.linked_expense_id = p.pinned_id)
            or exists (select 1 from public.vehicle_maintenance x where x.linked_expense_id = p.pinned_id)
            or exists (select 1 from public.bank_transactions x where x.matched_to_id = p.pinned_id)
            or exists (select 1 from public.bank_transaction_match_audit x where x.matched_to_id = p.pinned_id))) then
    raise exception 'b33 abort: a roster, stock, receipt, vehicle, haulage, evidence, supplier or bank record is linked to the 14 requests or the two existing expenses';
  end if;

  -- APC-PR-00199 (to Kado) and APC-PR-00167 (diesel off Bilaad's fund): the pinned request and expense, as reviewed.
  select pr.id into v_199 from public.payment_requests pr
    join ops.change_pins p on p.change_id = 'b33' and p.kind = 'request' and p.ref = pr.reference and p.pinned_id = pr.id
   where pr.reference = 'APC-PR-00199' and pr.status = 'disbursed' and pr.amount = 88000 and pr.site_id = c_lc
     and pr.transaction_date = '2026-12-14' and pr.client_fund is null and pr.expense_category_id = c_mm
     and md5(concat_ws('|', pr.id, pr.reference, pr.purpose, pr.requested_by,
                       extract(epoch from pr.created_at), pr.amount, pr.disbursement_method, pr.site_id)) = p.detail->>'id_md5'
     and (select count(*) from public.payment_request_audit a where a.payment_request_id = pr.id) = 1
     and (select a.id from public.payment_request_audit a where a.payment_request_id = pr.id
           order by a.created_at desc, a.id desc limit 1) = (p.detail->>'last_audit')::uuid
     and (select a.new_status from public.payment_request_audit a where a.payment_request_id = pr.id
           order by a.created_at desc, a.id desc limit 1) = 'disbursed'
     and (select count(*) from public.payment_request_attachments x where x.payment_request_id = pr.id) = (p.detail->>'attachments')::int;
  select e.id into v_e199 from public.expenses e
    join ops.change_pins p on p.change_id = 'b33' and p.kind = 'expense' and p.ref = 'APC-PR-00199' and p.pinned_id = e.id
   where e.payment_request_id = v_199 and e.amount = 88000 and e.expense_date = '2026-12-14' and e.site_id = c_lc
     and e.category_id = c_mm and e.status = 'approved'
     and e.amount = (p.detail->>'amount')::numeric and e.expense_date = (p.detail->>'expense_date')::date
     and e.site_id = (p.detail->>'site_id')::uuid and e.category_id is not distinct from (p.detail->>'category_id')::uuid
     and e.status = p.detail->>'status';
  if v_199 is null or v_e199 is null or (select count(*) from public.expenses where payment_request_id = v_199) <> 1 then
    raise exception 'b33 abort: APC-PR-00199 or its expense is not as pinned';
  end if;

  select pr.id into v_167 from public.payment_requests pr
    join ops.change_pins p on p.change_id = 'b33' and p.kind = 'request' and p.ref = pr.reference and p.pinned_id = pr.id
   where pr.reference = 'APC-PR-00167' and pr.status = 'disbursed' and pr.amount = 57900 and pr.site_id = c_lc
     and pr.transaction_date = '2026-11-16' and pr.client_fund = 'diesel' and pr.expense_category_id is null
     and md5(concat_ws('|', pr.id, pr.reference, pr.purpose, pr.requested_by,
                       extract(epoch from pr.created_at), pr.amount, pr.disbursement_method, pr.site_id)) = p.detail->>'id_md5'
     and (select count(*) from public.payment_request_audit a where a.payment_request_id = pr.id) = 1
     and (select a.id from public.payment_request_audit a where a.payment_request_id = pr.id
           order by a.created_at desc, a.id desc limit 1) = (p.detail->>'last_audit')::uuid
     and (select a.new_status from public.payment_request_audit a where a.payment_request_id = pr.id
           order by a.created_at desc, a.id desc limit 1) = 'disbursed'
     and (select count(*) from public.payment_request_attachments x where x.payment_request_id = pr.id) = (p.detail->>'attachments')::int;
  select e.id into v_e167 from public.expenses e
    join ops.change_pins p on p.change_id = 'b33' and p.kind = 'expense' and p.ref = 'APC-PR-00167' and p.pinned_id = e.id
   where e.payment_request_id = v_167
     and e.amount = (p.detail->>'amount')::numeric and e.expense_date = (p.detail->>'expense_date')::date
     and e.site_id = (p.detail->>'site_id')::uuid and e.category_id is not distinct from (p.detail->>'category_id')::uuid
     and e.status = p.detail->>'status';
  if v_167 is null or v_e167 is null or (select count(*) from public.expenses where payment_request_id = v_167) <> 1 then
    raise exception 'b33 abort: APC-PR-00167 or its expense is not as pinned';
  end if;
  if (select count(*) from public.expenses e join ops.change_pins p on p.change_id = 'b33' and p.kind = 'expense' and p.pinned_id = e.id
       where e.status = 'approved') <> 2 then
    raise exception 'b33 abort: an existing expense is not approved';
  end if;

  if exists (select 1 from public.ndc_periods where site_id in (c_lc, c_kado)
              and period_month between '2026-11-01' and '2026-12-01' and status <> 'voided') then
    raise exception 'b33 abort: an SPV month (Nov or Dec 2026) exists at Life Camp or Kado; correct it first';
  end if;

  -- Reminders: every pinned reminder (read or not) is still that reminder (request, title, recipient's role), and no
  -- other unread action notice exists on the 12.
  perform 1 from public.notifications n join ops.change_pins p on p.pinned_id = n.id
   where p.change_id = 'b33' and p.kind = 'reminder' for update of n;
  if (select count(*) from public.notifications n
        join ops.change_pins p on p.change_id = 'b33' and p.kind = 'reminder' and p.pinned_id = n.id
        join public.payment_requests pr on pr.id = n.related_id and pr.reference = p.ref
        join public.user_profiles up on up.id = n.recipient_id
       where n.related_table = 'payment_requests' and n.type = 'action_required' and n.type = p.detail->>'type'
         and n.title = p.detail->>'title' and up.role = p.detail->>'recipient_role') <> 30 then
    raise exception 'b33 abort: the 30 pinned reminders are not all present as reviewed';
  end if;
  if exists (select 1 from public.notifications n join public.payment_requests pr on pr.id = n.related_id join pg_temp.b33_fwd t on t.ref = pr.reference
              where n.related_table = 'payment_requests' and n.read_at is null and n.type = 'action_required'
                and not exists (select 1 from ops.change_pins p where p.change_id = 'b33' and p.kind = 'reminder' and p.pinned_id = n.id)) then
    raise exception 'b33 abort: an unpinned unread action notice exists on one of the 12';
  end if;
  select coalesce(array_agg(n.id order by n.id), '{}') into v_unread
    from public.notifications n join ops.change_pins p on p.change_id = 'b33' and p.kind = 'reminder' and p.pinned_id = n.id
   where n.read_at is null;

  -- Accountant notices go to each active primary accountant: derive, never assume.
  select count(*) into v_acct from public.user_profiles where role = 'accountant' and is_active;

  -- 2. Fields before status, so each expense takes the bank date. Funds set explicitly (MD 29 Dec).
  update public.payment_requests pr
     set expense_category_id = t.cat_after, client_fund = t.fund_after,
         bank_account_id = c_src, transaction_date = t.bank_date
    from pg_temp.b33_fwd t
   where t.ref = pr.reference;
  get diagnostics v_n = row_count;
  if v_n <> 12 then raise exception 'b33 abort: field update touched % rows', v_n; end if;
  if (select count(*) from public.payment_requests pr join pg_temp.b33_fwd t on t.ref = pr.reference
       where pr.client_fund is not distinct from t.fund_after and pr.expense_category_id = t.cat_after) <> 12 then
    raise exception 'b33 abort: categories or client funds are not as intended after the field update';
  end if;

  -- 3. md_approved -> funded -> disbursed, mirroring advance_payment_request (order_item_id is null for all 12).
  for r in select pr.id, t.bank_date from public.payment_requests pr join pg_temp.b33_fwd t on t.ref = pr.reference order by pr.reference loop
    perform set_config('app.payment_request_guard', 'on', true);
    update public.payment_requests set status = 'funded' where id = r.id and status = 'md_approved';
    get diagnostics v_n = row_count;
    perform set_config('app.payment_request_guard', 'off', true);
    if v_n <> 1 then raise exception 'b33 abort: funded step failed'; end if;
    insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
    values (r.id, null, c_actor, null, 'mark_funded', 'md_approved', 'funded',
            'Paid ' || to_char(r.bank_date, 'FMDD Mon YYYY') || ' from Moniepoint (Amantelcom); recorded from the Life Camp bank trace, b33');
    perform set_config('app.payment_request_guard', 'on', true);
    update public.payment_requests set status = 'disbursed' where id = r.id and status = 'funded';
    get diagnostics v_n = row_count;
    perform set_config('app.payment_request_guard', 'off', true);
    if v_n <> 1 then raise exception 'b33 abort: disbursed step failed'; end if;
    insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
    values (r.id, null, c_actor, null, 'mark_disbursed', 'funded', 'disbursed',
            'Paid ' || to_char(r.bank_date, 'FMDD Mon YYYY') || ' from Moniepoint (Amantelcom); recorded from the Life Camp bank trace, b33');
  end loop;

  -- 4. The 12 new expenses are recorded in the pins, so the undo removes exactly these.
  insert into ops.change_pins (change_id, stage, kind, ref, pinned_id, detail)
  select 'b33', 'created', 'expense_created', pr.reference, e.id,
         jsonb_build_object('amount', e.amount, 'expense_date', e.expense_date, 'category_id', e.category_id, 'request_id', pr.id)
    from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join pg_temp.b33_fwd t on t.ref = pr.reference
   where e.created_at = v_t;
  get diagnostics v_n = row_count;
  if v_n <> 12 then raise exception 'b33 abort: % new expenses pinned, expected 12', v_n; end if;

  -- 5. Notices this change created for the accountant ("ready to disburse"): read at once, so no email goes out.
  update public.notifications n set read_at = v_t
    from public.payment_requests pr join pg_temp.b33_fwd t on t.ref = pr.reference
   where n.related_id = pr.id and n.related_table = 'payment_requests' and n.created_at = v_t
     and n.type = 'action_required' and n.title = 'Payment request ready to disburse' and n.read_at is null;
  get diagnostics v_n = row_count;
  if v_n <> 12 * v_acct then raise exception 'b33 abort: % accountant notices, expected %', v_n, 12 * v_acct; end if;

  -- 6. The pinned reminders still unread: read, not deleted.
  update public.notifications set read_at = v_t where id = any(v_unread) and read_at is null;
  get diagnostics v_n = row_count;
  if v_n <> cardinality(v_unread) then raise exception 'b33 abort: reminder update touched % of %', v_n, cardinality(v_unread); end if;

  -- 7. APC-PR-00199 (engine oil) to Kado (MD 23 Dec); fn_resync_pr_expense_site moves its expense.
  update public.payment_requests set site_id = c_kado where id = v_199;
  insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
  values (v_199, null, c_actor, null, 'site_correction', 'disbursed', 'disbursed', 'Engine oil was for Kado (MD, 23 Dec 2026), b33');

  -- 8. APC-PR-00167 (diesel APCL paid) off Bilaad's diesel fund (MD 29 Dec).
  update public.payment_requests set client_fund = null where id = v_167;
  insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
  values (v_167, null, c_actor, null, 'fund_correction', 'disbursed', 'disbursed',
          'Diesel APCL paid stays an SPV cost until the U.K AND CO deal is explained (MD, 23 and 29 Dec 2026), b33');

  -- 9. Postconditions.
  select count(*), sum(pr.amount) into v_n, v_sum
    from public.payment_requests pr join pg_temp.b33_fwd t on t.ref = pr.reference
   where pr.status = 'disbursed' and pr.bank_account_id = c_src and pr.transaction_date = t.bank_date
     and pr.site_id = c_lc and pr.evidence_due_on is null and pr.client_fund is null and pr.expense_category_id = t.cat_after;
  if v_n <> 12 or v_sum <> 487850 then raise exception 'b33 abort: postcondition requests % / %', v_n, v_sum; end if;

  select count(*), sum(e.amount) into v_n, v_sum
    from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join pg_temp.b33_fwd t on t.ref = pr.reference
   where e.amount = t.amount and e.expense_date = t.bank_date and e.site_id = c_lc and e.status = 'approved'
     and e.ingestion_source = 'payment_request' and e.created_at = v_t and e.category_id = t.cat_after;
  if v_n <> 12 or v_sum <> 487850 then raise exception 'b33 abort: postcondition expenses % / %', v_n, v_sum; end if;
  if (select count(*) from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join pg_temp.b33_fwd t on t.ref = pr.reference) <> 12 then
    raise exception 'b33 abort: more than one expense for a request';
  end if;

  if (select count(*) from public.expenses where id = v_e199 and site_id = c_kado and amount = 88000
        and expense_date = '2026-12-14' and category_id = c_mm and status = 'approved') <> 1
     or (select count(*) from public.payment_requests where id = v_199 and site_id = c_kado and status = 'disbursed'
           and amount = 88000 and transaction_date = '2026-12-14' and client_fund is null) <> 1 then
    raise exception 'b33 abort: APC-PR-00199 or its expense did not move to Kado as intended';
  end if;
  if (select count(*) from public.payment_requests where id = v_167 and client_fund is null and status = 'disbursed' and site_id = c_lc
        and transaction_date = '2026-11-16' and expense_category_id is null) <> 1
     or (select count(*) from public.expenses e join ops.change_pins p on p.change_id = 'b33' and p.kind = 'expense' and p.pinned_id = e.id
          where e.id = v_e167 and e.payment_request_id = v_167 and e.site_id = c_lc and e.amount = (p.detail->>'amount')::numeric
            and e.expense_date = (p.detail->>'expense_date')::date and e.category_id is not distinct from (p.detail->>'category_id')::uuid
            and e.status = p.detail->>'status') <> 1 then
    raise exception 'b33 abort: APC-PR-00167 fund not cleared, or it or its expense changed';
  end if;

  if (select count(*) from public.payment_request_audit where actor_name = c_actor and created_at = v_t) <> 26 then
    raise exception 'b33 abort: expected 26 audit rows';
  end if;
  if exists (select 1 from public.payment_requests pr join pg_temp.b33_fwd t on t.ref = pr.reference where pr.status = 'closed') then
    raise exception 'b33 abort: a request was closed';
  end if;
  if exists (select 1 from public.notifications n where n.created_at = v_t and n.type = 'action_required' and n.read_at is null) then
    raise exception 'b33 abort: an unread action notice was created';
  end if;
  if exists (select 1 from public.notifications n join ops.change_pins p on p.change_id = 'b33' and p.kind = 'reminder' and p.pinned_id = n.id
              where n.read_at is null) then
    raise exception 'b33 abort: a pinned reminder is still unread';
  end if;
  if exists (select 1 from public.email_alert_pending ap join public.notifications n on n.id = ap.notification_id
              where n.created_at = v_t and n.read_at is null) then
    raise exception 'b33 abort: an email alert is pending for an unread notice';
  end if;
  if exists (select 1 from public.email_outbox where created_at = v_t) then
    raise exception 'b33 abort: an email was queued';
  end if;
end
$fn$$def$;
  execute $def$create function pg_temp.b33_undo_t() returns void language plpgsql as $fn$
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
$fn$$def$;

  -- S0: the pins (captured here if not yet applied), their seal and access.
  if to_regclass('ops.change_pins') is null then
    execute $ddl$create schema ops$ddl$;
    execute $ddl$revoke all on schema ops from public, anon, authenticated, service_role$ddl$;
    execute $ddl$comment on schema ops is 'Operations records for reviewed data corrections. Not exposed to the API; no app role has access.'$ddl$;
    execute $ddl$create table ops.change_pins (
  change_id   text        not null,                                   -- task id, e.g. 'b33'
  stage       text        not null check (stage in ('reviewed', 'created')),
  kind        text        not null,                                   -- e.g. 'request', 'reminder', 'expense', 'expense_created'
  ref         text        not null,                                   -- business reference, e.g. APC-PR-00161
  pinned_id   uuid        not null,                                   -- the live record's id
  detail      jsonb       not null default '{}'::jsonb,               -- the reviewed state of that record
  captured_at timestamptz not null default now(),
  primary key (change_id, kind, pinned_id)
)$ddl$;
    execute $ddl$alter table ops.change_pins enable row level security$ddl$;
    execute $ddl$revoke all on table ops.change_pins from public, anon, authenticated, service_role$ddl$;
    execute $ddl$comment on table ops.change_pins is 'Exact live-record identities pinned for reviewed data corrections (AGENTS §7). No app role has access.'$ddl$;
    perform pg_temp.b33_pins_t();
    res := res || jsonb_build_object('S0_pins_source', 'captured in this test block');
  else
    res := res || jsonb_build_object('S0_pins_source', 'live ops.change_pins');
  end if;
  select md5(string_agg(concat_ws('|', kind, ref, pinned_id, detail::text), ',' order by kind, ref, pinned_id)) into v_seal
    from ops.change_pins where change_id = 'b33' and stage = 'reviewed';
  res := res || jsonb_build_object('S0_seal_matches', v_seal = '7c032ea493272f4680254b202332a5c6',
    'S0_pins', (select jsonb_object_agg(kind, c) from (select kind, count(*) c from ops.change_pins where change_id = 'b33' group by 1) k),
    'S0_access', jsonb_build_object(
      'anon_schema_usage', has_schema_privilege('anon', 'ops', 'USAGE'), 'authenticated_schema_usage', has_schema_privilege('authenticated', 'ops', 'USAGE'),
      'anon_select', has_table_privilege('anon', 'ops.change_pins', 'SELECT'), 'authenticated_select', has_table_privilege('authenticated', 'ops.change_pins', 'SELECT'),
      'service_role_select', has_table_privilege('service_role', 'ops.change_pins', 'SELECT'),
      'service_role_schema_usage', has_schema_privilege('service_role', 'ops', 'USAGE'),
      'authenticator_schema_usage', has_schema_privilege('authenticator', 'ops', 'USAGE'),
      'any_table_privilege', (select jsonb_object_agg(r, has_table_privilege(r, 'ops.change_pins', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
                                from unnest(array['anon','authenticated','authenticator','service_role']) r),
      'owner', (select pg_get_userbyid(relowner) from pg_class where oid = 'ops.change_pins'::regclass),
      'policies', (select count(*) from pg_policy where polrelid = 'ops.change_pins'::regclass),
      'rls_enabled', (select relrowsecurity from pg_class where oid = 'ops.change_pins'::regclass),
      'pg_read_all_data_members', (select jsonb_agg(r.rolname order by r.rolname) from pg_auth_members m join pg_roles r on r.oid = m.member
                                     where m.roleid = 'pg_read_all_data'::regrole)));
  -- S0b: a reminder read before the capture leaves the seal unchanged.
  begin
    update public.notifications set read_at = now() - interval '1 hour'
     where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'reminder' order by pinned_id limit 1);
    delete from ops.change_pins where change_id = 'b33';
    perform pg_temp.b33_pins_t();
    res := res || jsonb_build_object('S0b_capture_after_a_reminder_read', 'passed; seal unchanged');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S0b_capture_after_a_reminder_read', v_msg); end if;
  end;
  -- S0c: a record changed before the capture makes the capture itself abort (seal checked inside A).
  begin
    delete from ops.change_pins where change_id = 'b33';
    update public.payment_requests set purpose = purpose || ' (edited)' where reference = 'APC-PR-00161';
    perform pg_temp.b33_pins_t();
    res := res || jsonb_build_object('S0c_capture_after_purpose_edit', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S0c_capture_after_purpose_edit', v_msg); end if;
  end;
  execute $def$create function pg_temp.b33_snap() returns jsonb language sql as $s$
select jsonb_build_object(
  'lc_pr',     (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = '00000000-0000-4000-8000-000000000003' and ingestion_source = 'payment_request'),
  'lc_roster', (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = '00000000-0000-4000-8000-000000000003' and ingestion_source = 'daily_roster'),
  'kado',      (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = '00000000-0000-4000-8000-000000000002'),
  'exp_all',   (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses),
  'exp_old_md5', (select md5(string_agg(concat_ws('|', id, amount, expense_date, category_id, site_id, status, approval_status, notes, description, vendor, paid_to, supplier_id, receipt_url, updated_at), ',' order by id))
                    from public.expenses where created_at < now() and id is distinct from (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'expense' and ref = 'APC-PR-00199')),
  'pr_other_md5', (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                     from public.payment_requests where not (reference = any(array['APC-PR-00161','APC-PR-00169','APC-PR-00177','APC-PR-00178','APC-PR-00179','APC-PR-00181','APC-PR-00183','APC-PR-00197','APC-PR-00198','APC-PR-00201','APC-PR-00202','APC-PR-00203','APC-PR-00167','APC-PR-00199']))),
  'pr14_md5',  (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on, purpose), ',' order by id))
                  from public.payment_requests where reference = any(array['APC-PR-00161','APC-PR-00169','APC-PR-00177','APC-PR-00178','APC-PR-00179','APC-PR-00181','APC-PR-00183','APC-PR-00197','APC-PR-00198','APC-PR-00201','APC-PR-00202','APC-PR-00203','APC-PR-00167','APC-PR-00199'])),
  'notif_old_md5', (select md5(string_agg(concat_ws('|', id, read_at), ',' order by id)) from public.notifications
                      where created_at < now() and not (id = any(coalesce((select array_agg(pinned_id) from ops.change_pins where change_id = 'b33' and kind = 'reminder'), '{}')))),
  'reminders_unread', (select count(*) from public.notifications where id = any(coalesce((select array_agg(pinned_id) from ops.change_pins where change_id = 'b33' and kind = 'reminder'), '{}')) and read_at is null),
  'notif_new', (select jsonb_object_agg(k, c) from (select type || ' | ' || title || ' | ' || case when read_at is null then 'unread' else 'read' end k, count(*) c
                  from public.notifications where created_at = now() group by 1) z),
  'audit_new', (select jsonb_object_agg(action, c) from (select action, count(*) c from public.payment_request_audit where created_at = now() group by 1) y),
  'audit_n',   (select count(*) from public.payment_request_audit),
  'stock_n',   (select count(*) from public.stock_movements),
  'cost_basis',(select coalesce(sum(cost_basis),0) from public.order_items),
  'outbox_n',  (select count(*) from public.email_outbox),
  'pending_unread_new', (select count(*) from public.email_alert_pending p join public.notifications n on n.id = p.notification_id where n.created_at = now() and n.read_at is null),
  'net_queue', (select count(*) from net.http_request_queue),
  'pins', (select jsonb_object_agg(stage || ':' || kind, c) from (select stage, kind, count(*) c from ops.change_pins where change_id = 'b33' group by 1, 2) q),
  'lc_disbursed_by_fund', (select jsonb_object_agg(coalesce(client_fund, 'untagged'), s) from (select client_fund, sum(amount) s from public.payment_requests
                             where site_id = '00000000-0000-4000-8000-000000000003' and status = 'disbursed' group by 1) f),
  'summary_refs', (select jsonb_object_agg(up.role, (select count(*) from unnest(array['APC-PR-00161','APC-PR-00169','APC-PR-00177','APC-PR-00178','APC-PR-00179','APC-PR-00181','APC-PR-00183','APC-PR-00197','APC-PR-00198','APC-PR-00201','APC-PR-00202','APC-PR-00203','APC-PR-00167','APC-PR-00199']) r where strpos(coalesce(public.fn_daily_summary(up.id)->>'text', ''), r) > 0))
                     from public.user_profiles up where up.is_active and up.role in ('md', 'accountant', 'ico')),
  'summary_00187', (select jsonb_object_agg(up.role, strpos(coalesce(public.fn_daily_summary(up.id)->>'text', ''), 'APC-PR-00187') > 0)
                     from public.user_profiles up where up.is_active and up.role in ('md', 'accountant', 'ico')),
  'e199_md5', (select md5(concat_ws('|', id, amount, expense_date, category_id, site_id, status, approval_status, notes, description, vendor, paid_to, supplier_id, receipt_url))
                 from public.expenses where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'expense' and ref = 'APC-PR-00199')),
  'pr199', (select concat_ws('|', pr.site_id, (select site_id from public.expenses where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'expense' and ref = 'APC-PR-00199'))) from public.payment_requests pr where pr.reference = 'APC-PR-00199'),
  'pr167_fund', (select client_fund from public.payment_requests where reference = 'APC-PR-00167')
)
$s$$def$;

  -- S1_forward
  begin
    b := pg_temp.b33_snap();
    perform pg_temp.b33_fwd_t();
    a := pg_temp.b33_snap();
    res := res || jsonb_build_object('S1_forward', jsonb_build_object('before', b, 'after', a));
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S1_forward', v_msg); end if;
  end;
  -- S2_forward_then_undo
  begin
    b := pg_temp.b33_snap();
    perform pg_temp.b33_fwd_t();
    perform pg_temp.b33_undo_t();
    a := pg_temp.b33_snap();
    res := res || jsonb_build_object('S2_forward_then_undo', jsonb_build_object(
      'pr14_restored', b->>'pr14_md5' = a->>'pr14_md5', 'pr_other_unchanged', b->>'pr_other_md5' = a->>'pr_other_md5',
      'expenses_restored', b->'exp_all' = a->'exp_all' and b->'lc_pr' = a->'lc_pr' and b->'kado' = a->'kado',
      'exp_old_unchanged', b->>'exp_old_md5' = a->>'exp_old_md5', 'notif_old_unchanged', b->>'notif_old_md5' = a->>'notif_old_md5',
      'reminders_unread_before', b->'reminders_unread', 'reminders_unread_after', a->'reminders_unread',
      'audit_new', a->'audit_new', 'notif_new', a->'notif_new', 'outbox_added', (a->>'outbox_n')::int - (b->>'outbox_n')::int,
      'pending_unread_new', a->'pending_unread_new', 'summary_refs_before', b->'summary_refs', 'summary_refs_after', a->'summary_refs',
      'e199_restored', b->>'e199_md5' = a->>'e199_md5', 'summary_00187_after', a->'summary_00187',
      'pins_after', a->'pins', 'disbursed_by_fund_after', a->'lc_disbursed_by_fund', 'pr199', a->'pr199', 'pr167_fund', a->'pr167_fund'));
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S2_forward_then_undo', v_msg); end if;
  end;
  -- S3_ordinary_path
  begin
    select id into v_md from public.user_profiles where role = 'md' and is_active order by created_at limit 1;
    perform set_config('request.jwt.claims', json_build_object('sub', v_md, 'role', 'authenticated')::text, true);
    execute 'set local role authenticated';
    perform public.advance_payment_request((select id from public.payment_requests where reference = 'APC-PR-00161'), 'mark_funded');
    perform public.advance_payment_request((select id from public.payment_requests where reference = 'APC-PR-00161'), 'mark_disbursed', null, 'c93f16c4-d13b-4984-a13f-f8ada3751d24');
    execute 'reset role';
    res := res || jsonb_build_object('S3_ordinary_path', jsonb_build_object(
      'expense_date', (select expense_date from public.expenses where id = (select e.id from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00161')), 'today', current_date,
      'accountant_notices', (select count(*) from public.notifications where related_id = (select id from public.payment_requests where reference = 'APC-PR-00161') and created_at = now() and title = 'Payment request ready to disburse'),
      'email_pending', (select count(*) from public.email_alert_pending p join public.notifications n on n.id = p.notification_id where n.related_id = (select id from public.payment_requests where reference = 'APC-PR-00161') and n.created_at = now())));
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S3_ordinary_path', v_msg); end if;
  end;
  -- S4a_repeat
  begin
    perform pg_temp.b33_fwd_t();
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4a_repeat', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4a_repeat', v_msg); end if;
  end;
  -- S4b_amount_drift
  begin
    update public.payment_requests set amount = amount + 1 where reference = 'APC-PR-00161';
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4b_amount_drift', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4b_amount_drift', v_msg); end if;
  end;
  -- S4c_history_drift
  begin
    insert into public.payment_request_audit (payment_request_id, actor_name, action, old_status, new_status, reason)
    values ((select id from public.payment_requests where reference = 'APC-PR-00161'), 'test', 'recall', 'md_approved', 'draft', 'test');
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4c_history_drift', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4c_history_drift', v_msg); end if;
  end;
  -- S4d_reminder_substituted
  begin
    insert into public.notifications (recipient_id, type, title, body, related_table, related_id)
    values ((select id from public.user_profiles where role = 'md' and is_active order by created_at limit 1), 'action_required',
            'Payment request ready to fund', 'test', 'payment_requests', (select id from public.payment_requests where reference = 'APC-PR-00161'));
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4d_reminder_substituted', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4d_reminder_substituted', v_msg); end if;
  end;
  -- S4e_reminder_already_read
  begin
    update public.notifications set read_at = now() - interval '1 hour'
     where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'reminder' order by pinned_id limit 1);
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4e_reminder_already_read', 'passed; pinned reminders unread after: ' ||
      (select count(*) from public.notifications where id in (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'reminder') and read_at is null));
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4e_reminder_already_read', v_msg); end if;
  end;
  -- S4f_pins_tampered
  begin
    update ops.change_pins set detail = detail || '{"title": "x"}'::jsonb
     where change_id = 'b33' and kind = 'reminder' and pinned_id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'reminder' order by pinned_id limit 1);
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4f_pins_tampered', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4f_pins_tampered', v_msg); end if;
  end;
  -- S4g_roster_linked_to_00199
  begin
    update public.daily_roster set payment_request_id = (select id from public.payment_requests where reference = 'APC-PR-00199')
     where id = (select id from public.daily_roster where site_id = '00000000-0000-4000-8000-000000000003' order by id limit 1);
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4g_roster_linked_to_00199', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4g_roster_linked_to_00199', v_msg); end if;
  end;
  -- S4h_00167_expense_drift
  begin
    update public.expenses set amount = amount + 1 where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'expense' and ref = 'APC-PR-00167');
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4h_00167_expense_drift', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4h_00167_expense_drift', v_msg); end if;
  end;
  -- S4i_00199_expense_status
  begin
    update public.expenses set status = 'pending' where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'expense' and ref = 'APC-PR-00199');
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4i_00199_expense_status', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4i_00199_expense_status', v_msg); end if;
  end;
  -- S4j_new_attachment
  begin
    insert into public.payment_request_attachments (payment_request_id, file_path)
    values ((select id from public.payment_requests where reference = 'APC-PR-00161'), 'b33-test/synthetic.pdf');
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('S4j_new_attachment', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S4j_new_attachment', v_msg); end if;
  end;
  -- S5a_undo_after_receipt_link
  begin
    perform pg_temp.b33_fwd_t();
    insert into public.receipts (expense_id, amount, notes) values ((select e.id from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00161'), 9500, 'test');
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5a_undo_after_receipt_link', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5a_undo_after_receipt_link', v_msg); end if;
  end;
  -- S5b_undo_after_roster_link
  begin
    perform pg_temp.b33_fwd_t();
    update public.daily_roster set payment_request_id = (select id from public.payment_requests where reference = 'APC-PR-00183')
     where id = (select id from public.daily_roster where site_id = '00000000-0000-4000-8000-000000000003' order by id limit 1);
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5b_undo_after_roster_link', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5b_undo_after_roster_link', v_msg); end if;
  end;
  -- S5c_undo_after_expense_edit
  begin
    perform pg_temp.b33_fwd_t();
    update public.expenses set notes = notes || ' (edited)' where id = (select e.id from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00161');
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5c_undo_after_expense_edit', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5c_undo_after_expense_edit', v_msg); end if;
  end;
  -- S5d_undo_after_bank_match
  begin
    perform pg_temp.b33_fwd_t();
    insert into public.bank_transactions (transaction_date, description, debit, matched_to_type, matched_to_id, notes)
    values (current_date, 'b33 test line', 9520, 'expense', (select e.id from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00161'), 'synthetic test row');
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5d_undo_after_bank_match', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5d_undo_after_bank_match', v_msg); end if;
  end;
  -- S5e_undo_after_00199_expense_edit
  begin
    perform pg_temp.b33_fwd_t();
    update public.expenses set amount = amount + 1 where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'expense' and ref = 'APC-PR-00199');
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5e_undo_after_00199_expense_edit', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5e_undo_after_00199_expense_edit', v_msg); end if;
  end;
  -- S5f_undo_after_kado_roster_linked_to_00199
  begin
    perform pg_temp.b33_fwd_t();
    update public.daily_roster set payment_request_id = (select id from public.payment_requests where reference = 'APC-PR-00199')
     where id = (select id from public.daily_roster where site_id = '00000000-0000-4000-8000-000000000002' order by id limit 1);
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5f_undo_after_kado_roster_linked_to_00199', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5f_undo_after_kado_roster_linked_to_00199', v_msg); end if;
  end;
  -- S5g_undo_after_supplier_link
  begin
    perform pg_temp.b33_fwd_t();
    insert into public.supplier_transactions (supplier_id, transaction_date, amount, linked_expense_id)
    values ((select id from public.suppliers order by id limit 1), current_date, 9500, (select e.id from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00161'));
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5g_undo_after_supplier_link', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5g_undo_after_supplier_link', v_msg); end if;
  end;
  -- S5h_undo_after_vehicle_expense_link
  begin
    perform pg_temp.b33_fwd_t();
    insert into public.vehicle_maintenance (vehicle_id, maintenance_date, maintenance_type, linked_expense_id)
    values ((select id from public.vehicles order by id limit 1), current_date, 'b33 test', (select e.id from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00161'));
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5h_undo_after_vehicle_expense_link', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5h_undo_after_vehicle_expense_link', v_msg); end if;
  end;
  -- S5i_undo_after_created_pin_edit
  begin
    perform pg_temp.b33_fwd_t();
    update ops.change_pins set detail = detail || '{"amount": 1}'::jsonb
     where change_id = 'b33' and stage = 'created' and ref = 'APC-PR-00161';
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5i_undo_after_created_pin_edit', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5i_undo_after_created_pin_edit', v_msg); end if;
  end;
  -- S5j_undo_after_00167_expense_date_edit
  begin
    perform pg_temp.b33_fwd_t();
    update public.expenses set expense_date = expense_date + 1 where id = (select pinned_id from ops.change_pins where change_id = 'b33' and kind = 'expense' and ref = 'APC-PR-00167');
    perform pg_temp.b33_undo_t();
    res := res || jsonb_build_object('S5j_undo_after_00167_expense_date_edit', 'NOT BLOCKED');
    raise exception 'B33_SCENARIO_ROLLBACK';
  exception when others then
    get stacked diagnostics v_msg = message_text;
    if v_msg <> 'B33_SCENARIO_ROLLBACK' then res := res || jsonb_build_object('S5j_undo_after_00167_expense_date_edit', v_msg); end if;
  end;
  raise exception 'TEST_RESULTS %', res;
end
$t$;
