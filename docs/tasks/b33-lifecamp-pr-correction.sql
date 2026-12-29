-- b33_lifecamp_pr_backfill — DRAFT for review (spec docs/tasks/b33-lifecamp-pr-correction.md v3).
-- Not applied. Claude applies it with apply_migration only after the ChatGPT second review and the MD's go-ahead.
-- One transaction. Every check aborts the whole change on drift. Names are schema-qualified.
do $b33$
declare
  c_lc    constant uuid := '00000000-0000-4000-8000-000000000003';  -- LIFECAMP-BIL
  c_kado  constant uuid := '00000000-0000-4000-8000-000000000002';  -- KADO-SEQ
  c_src   constant uuid := 'c93f16c4-d13b-4984-a13f-f8ada3751d24';  -- Moniepoint (Amantelcom) source account
  c_actor constant text := 'Backfill b33 (Claude, MD go-ahead)';
  c_old_titles constant text[] := array['Payment request awaiting your approval','Payment request ready to fund','New payment request to check'];
  v_t     timestamptz := now();   -- transaction time: every row this change creates carries it
  v_n int; v_sum numeric; v_acct int; v_old_ids uuid[]; v_x text; v_y text;
  v_199 uuid; v_199_exp uuid;
  r record;
begin
  -- 0. The 12 requests: expected state before and after (spec v3 table).
  drop table if exists b33_fwd;
  create temp table b33_fwd (ref text primary key, amount numeric not null, bank_date date not null,
    cat_before text, cat_after text not null, fund_before text, fund_after text) on commit drop;
  insert into b33_fwd values
    ('APC-PR-00161',   9500, '2026-11-21', null,                  'Machine Maintenance', 'operating', null),
    ('APC-PR-00169',  57900, '2026-11-19', 'Raw Materials',       'Production Fuel',     'diesel',    'diesel'),
    ('APC-PR-00177',  42000, '2026-12-02', null,                  'Machine Maintenance', 'operating', null),
    ('APC-PR-00178',  50800, '2026-12-01', null,                  'Machine Maintenance', 'operating', null),
    ('APC-PR-00179',  13500, '2026-12-01', null,                  'Machine Maintenance', 'operating', null),
    ('APC-PR-00181',  56700, '2026-12-02', 'Production Fuel',     'Production Fuel',     'diesel',    'diesel'),
    ('APC-PR-00183', 113400, '2026-12-06', 'Production Fuel',     'Production Fuel',     'diesel',    'diesel'),
    ('APC-PR-00197',   5000, '2026-12-15', 'Machine Maintenance', 'Machine Maintenance', null,        null),
    ('APC-PR-00198',   9450, '2026-12-15', 'Machine Maintenance', 'Machine Maintenance', null,        null),
    ('APC-PR-00201',  40000, '2026-12-15', 'Machine Maintenance', 'Machine Maintenance', null,        null),
    ('APC-PR-00202',  59600, '2026-12-16', 'Production Fuel',     'Production Fuel',     'diesel',    'diesel'),
    ('APC-PR-00203',  30000, '2026-12-16', 'Machine Maintenance', 'Machine Maintenance', null,        null);
  select count(*), sum(amount) into v_n, v_sum from b33_fwd;
  if v_n <> 12 or v_sum <> 487850 then raise exception 'b33 abort: request table is % rows / %', v_n, v_sum; end if;

  -- 1. Preconditions, under row locks.
  perform 1 from public.payment_requests
   where reference in (select ref from b33_fwd) or reference = 'APC-PR-00199' for update;

  if exists (select 1 from public.payment_request_audit a join public.payment_requests pr on pr.id = a.payment_request_id
              where (pr.reference in (select ref from b33_fwd) or pr.reference = 'APC-PR-00199')
                and (a.actor_name like 'Backfill b33%' or a.reason like '%b33%')) then
    raise exception 'b33 abort: b33 has already been applied to one of these requests';
  end if;

  foreach v_x in array array['Machine Maintenance','Production Fuel','Raw Materials'] loop
    if (select count(*) from public.expense_categories where name = v_x) <> 1
       or not (select is_active from public.expense_categories where name = v_x) then
      raise exception 'b33 abort: category % is missing, duplicated or inactive', v_x;
    end if;
  end loop;

  if not coalesce((select is_active from public.bank_accounts where id = c_src), false) then
    raise exception 'b33 abort: source bank account missing or inactive';
  end if;
  if (select count(*) from public.production_sites where id in (c_lc, c_kado)) <> 2 then
    raise exception 'b33 abort: Life Camp or Kado site missing';
  end if;

  select count(*) into v_n
    from public.payment_requests pr join b33_fwd t on t.ref = pr.reference
   where pr.site_id = c_lc and pr.status = 'md_approved' and pr.amount = t.amount
     and pr.disbursement_method = 'bank_transfer'
     and (pr.supplier_id is not null or coalesce(btrim(pr.payee_account_number), '') <> '')
     and not pr.paid_to_requester and pr.order_item_id is null
     and pr.bank_account_id is null and pr.transaction_date is null and pr.evidence_due_on is null
     and pr.expense_category_id is not distinct from (select c.id from public.expense_categories c where c.name = t.cat_before)
     and pr.client_fund is not distinct from t.fund_before;
  if v_n <> 12 then raise exception 'b33 abort: % of 12 requests match the expected before-state', v_n; end if;

  if exists (select 1 from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join b33_fwd t on t.ref = pr.reference) then
    raise exception 'b33 abort: an expense already exists for one of the 12';
  end if;
  if exists (select 1 from public.stock_movements s join public.payment_requests pr on pr.id = s.payment_request_id join b33_fwd t on t.ref = pr.reference) then
    raise exception 'b33 abort: a stock movement is linked to one of the 12';
  end if;

  select pr.id into v_199 from public.payment_requests pr
   where pr.reference = 'APC-PR-00199' and pr.status = 'disbursed' and pr.amount = 88000 and pr.site_id = c_lc
     and pr.transaction_date = '2026-12-14' and pr.client_fund is null
     and pr.expense_category_id = (select id from public.expense_categories where name = 'Machine Maintenance');
  if v_199 is null then raise exception 'b33 abort: APC-PR-00199 is not in the expected state'; end if;
  select count(*), max(e.id::text) into v_n, v_x from public.expenses e
   where e.payment_request_id = v_199 and e.amount = 88000 and e.site_id = c_lc;
  if v_n <> 1 or (select count(*) from public.expenses where payment_request_id = v_199) <> 1 then
    raise exception 'b33 abort: APC-PR-00199 does not have exactly one ₦88,000 Life Camp expense';
  end if;
  v_199_exp := v_x::uuid;

  if exists (select 1 from public.ndc_periods where site_id in (c_lc, c_kado)
              and period_month between '2026-11-01' and '2026-12-01' and status <> 'voided') then
    raise exception 'b33 abort: an SPV month (Nov or Dec 2026) exists at Life Camp or Kado; correct it first';
  end if;

  -- Obsolete reminders on the 12 (MD 29 Dec: mark read, not delete). At most the 30 counted on 29 Dec.
  select coalesce(array_agg(n.id order by n.id), '{}') into v_old_ids
    from public.notifications n join public.payment_requests pr on pr.id = n.related_id join b33_fwd t on t.ref = pr.reference
   where n.related_table = 'payment_requests' and n.read_at is null and n.type = 'action_required' and n.title = any(c_old_titles);
  if cardinality(v_old_ids) > 30 then raise exception 'b33 abort: % obsolete reminders, more than the 30 counted', cardinality(v_old_ids); end if;
  perform 1 from public.notifications where id = any(v_old_ids) for update;

  -- Accountant notices are sent to each active primary accountant: derive, never assume.
  select count(*) into v_acct from public.user_profiles where role = 'accountant' and is_active;

  -- 2. Fields before status, so each expense takes the bank date. client_fund is set explicitly (MD 29 Dec:
  --    the four reclassified requests are not charged to Bilaad's operating fund), not left to the default trigger.
  update public.payment_requests pr
     set expense_category_id = (select c.id from public.expense_categories c where c.name = t.cat_after),
         client_fund = t.fund_after,
         bank_account_id = c_src,
         transaction_date = t.bank_date
    from b33_fwd t
   where t.ref = pr.reference;
  get diagnostics v_n = row_count;
  if v_n <> 12 then raise exception 'b33 abort: field update touched % rows', v_n; end if;
  if (select count(*) from public.payment_requests pr join b33_fwd t on t.ref = pr.reference
       where pr.client_fund is not distinct from t.fund_after
         and pr.expense_category_id = (select c.id from public.expense_categories c where c.name = t.cat_after)) <> 12 then
    raise exception 'b33 abort: categories or client funds are not as intended after the field update';
  end if;

  -- 3. md_approved -> funded -> disbursed, mirroring advance_payment_request (order_item_id is null for all 12).
  for r in select pr.id, t.bank_date from public.payment_requests pr join b33_fwd t on t.ref = pr.reference order by pr.reference loop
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

  -- 4. Notices this change created for the accountant ("ready to disburse"): read at once, so no email goes out.
  update public.notifications n set read_at = v_t
    from public.payment_requests pr join b33_fwd t on t.ref = pr.reference
   where n.related_id = pr.id and n.related_table = 'payment_requests' and n.created_at = v_t
     and n.type = 'action_required' and n.title = 'Payment request ready to disburse' and n.read_at is null;
  get diagnostics v_n = row_count;
  if v_n <> 12 * v_acct then raise exception 'b33 abort: % accountant notices, expected %', v_n, 12 * v_acct; end if;

  -- 5. The obsolete reminders: read, not deleted.
  update public.notifications set read_at = v_t where id = any(v_old_ids) and read_at is null;
  get diagnostics v_n = row_count;
  if v_n <> cardinality(v_old_ids) then raise exception 'b33 abort: reminder update touched % of %', v_n, cardinality(v_old_ids); end if;

  -- 6. APC-PR-00199 (engine oil) to Kado (MD 23 Dec); fn_resync_pr_expense_site moves its expense.
  update public.payment_requests set site_id = c_kado where id = v_199;
  insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
  values (v_199, null, c_actor, null, 'site_correction', 'disbursed', 'disbursed', 'Engine oil was for Kado (MD, 23 Dec 2026), b33');

  -- 7. Postconditions.
  select count(*), sum(pr.amount) into v_n, v_sum
    from public.payment_requests pr join b33_fwd t on t.ref = pr.reference
   where pr.status = 'disbursed' and pr.bank_account_id = c_src and pr.transaction_date = t.bank_date
     and pr.site_id = c_lc and pr.evidence_due_on is null and pr.client_fund is not distinct from t.fund_after
     and pr.expense_category_id = (select c.id from public.expense_categories c where c.name = t.cat_after);
  if v_n <> 12 or v_sum <> 487850 then raise exception 'b33 abort: postcondition requests % / %', v_n, v_sum; end if;

  select count(*), sum(e.amount) into v_n, v_sum
    from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join b33_fwd t on t.ref = pr.reference
   where e.amount = t.amount and e.expense_date = t.bank_date and e.site_id = c_lc and e.status = 'approved'
     and e.ingestion_source = 'payment_request' and e.created_at = v_t
     and e.category_id = (select c.id from public.expense_categories c where c.name = t.cat_after);
  if v_n <> 12 or v_sum <> 487850 then raise exception 'b33 abort: postcondition expenses % / %', v_n, v_sum; end if;
  if (select count(*) from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join b33_fwd t on t.ref = pr.reference) <> 12 then
    raise exception 'b33 abort: more than one expense for a request';
  end if;

  if (select count(*) from public.expenses where id = v_199_exp and site_id = c_kado and amount = 88000) <> 1
     or (select count(*) from public.payment_requests where id = v_199 and site_id = c_kado and status = 'disbursed'
           and amount = 88000 and transaction_date = '2026-12-14' and client_fund is null) <> 1 then
    raise exception 'b33 abort: APC-PR-00199 or its expense did not move to Kado as intended';
  end if;

  if (select count(*) from public.payment_request_audit where actor_name = c_actor and created_at = v_t) <> 25 then
    raise exception 'b33 abort: expected 25 audit rows';
  end if;
  if exists (select 1 from public.payment_requests pr join b33_fwd t on t.ref = pr.reference where pr.status = 'closed') then
    raise exception 'b33 abort: a request was closed';
  end if;
  if exists (select 1 from public.notifications n where n.created_at = v_t and n.type = 'action_required' and n.read_at is null) then
    raise exception 'b33 abort: an unread action notice was created';
  end if;
  if exists (select 1 from public.email_alert_pending p join public.notifications n on n.id = p.notification_id
              where n.created_at = v_t and n.read_at is null) then
    raise exception 'b33 abort: an email alert is pending for an unread notice';
  end if;
  if exists (select 1 from public.email_outbox where created_at = v_t) then
    raise exception 'b33 abort: an email was queued';
  end if;
end
$b33$;
