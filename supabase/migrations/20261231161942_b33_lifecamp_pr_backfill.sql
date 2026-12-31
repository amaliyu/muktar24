-- b33_lifecamp_pr_backfill — DRAFT for review (spec docs/tasks/b33-lifecamp-pr-correction.md v6).
-- Not applied. Runs after b33-lifecamp-pr-correction.pins.sql, the ChatGPT second review and the MD's go-ahead.
-- One transaction. Live record ids come from ops.change_pins (sealed), never from this file. Any drift aborts.
do $b33$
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
$b33$;
