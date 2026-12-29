-- b33 undo — DRAFT for review. Run only with the MD's specific go-ahead, including the DELETE of the 12 expenses
-- that b33 created (AGENTS.md §7). One transaction; aborts if anything has changed since b33.
-- Restores the business data exactly; b33's 25 audit rows are kept and 13 reversal rows are added.
do $b33u$
declare
  c_lc    constant uuid := '00000000-0000-4000-8000-000000000003';
  c_kado  constant uuid := '00000000-0000-4000-8000-000000000002';
  c_src   constant uuid := 'c93f16c4-d13b-4984-a13f-f8ada3751d24';
  c_actor constant text := 'Backfill b33 (Claude, MD go-ahead)';
  c_undo  constant text := 'Undo b33 (Claude, MD go-ahead)';
  c_old_titles constant text[] := array['Payment request awaiting your approval','Payment request ready to fund','New payment request to check'];
  v_u timestamptz := now();
  v_t timestamptz; v_t2 timestamptz; v_n int; v_sum numeric; v_acct int;
  v_199 uuid; v_199_exp uuid; v_exp_ids uuid[];
  r record;
begin
  drop table if exists b33_und;
  create temp table b33_und (ref text primary key, amount numeric not null, bank_date date not null,
    cat_before text, cat_after text not null, fund_before text, fund_after text) on commit drop;
  insert into b33_und values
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

  -- b33's transaction time, from its own audit rows.
  select min(created_at), max(created_at), count(*) into v_t, v_t2, v_n from public.payment_request_audit where actor_name = c_actor;
  if v_n <> 25 or v_t <> v_t2 then raise exception 'b33 undo abort: b33 audit rows are % (expected 25, one time)', v_n; end if;
  if exists (select 1 from public.payment_request_audit where actor_name = c_undo) then
    raise exception 'b33 undo abort: already undone';
  end if;

  perform 1 from public.payment_requests where reference in (select ref from b33_und) or reference = 'APC-PR-00199' for update;

  -- Preconditions: everything exactly as b33 left it.
  select count(*) into v_n
    from public.payment_requests pr join b33_und t on t.ref = pr.reference
   where pr.site_id = c_lc and pr.status = 'disbursed' and pr.amount = t.amount
     and pr.bank_account_id = c_src and pr.transaction_date = t.bank_date
     and pr.client_fund is not distinct from t.fund_after and pr.order_item_id is null and not pr.paid_to_requester
     and pr.expense_category_id = (select c.id from public.expense_categories c where c.name = t.cat_after);
  if v_n <> 12 then raise exception 'b33 undo abort: % of 12 requests are as b33 left them', v_n; end if;

  if exists (select 1 from public.payment_request_audit a join public.payment_requests pr on pr.id = a.payment_request_id
              where (pr.reference in (select ref from b33_und) or pr.reference = 'APC-PR-00199') and a.created_at > v_t) then
    raise exception 'b33 undo abort: a request changed status or was audited after b33';
  end if;

  select array_agg(e.id), count(*), sum(e.amount) into v_exp_ids, v_n, v_sum
    from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join b33_und t on t.ref = pr.reference
   where e.created_at = v_t and e.amount = t.amount and e.expense_date = t.bank_date and e.site_id = c_lc
     and e.status = 'approved' and e.ingestion_source = 'payment_request'
     and e.category_id = (select c.id from public.expense_categories c where c.name = t.cat_after);
  if v_n <> 12 or v_sum <> 487850
     or (select count(*) from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join b33_und t on t.ref = pr.reference) <> 12 then
    raise exception 'b33 undo abort: the 12 expenses are not exactly as b33 created them';
  end if;

  if exists (select 1 from public.stock_movements s join public.payment_requests pr on pr.id = s.payment_request_id join b33_und t on t.ref = pr.reference) then
    raise exception 'b33 undo abort: a stock movement is now linked';
  end if;
  if exists (select 1 from public.ndc_periods where site_id in (c_lc, c_kado)
              and period_month between '2026-11-01' and '2026-12-01' and status <> 'voided') then
    raise exception 'b33 undo abort: an SPV month (Nov or Dec 2026) now exists at Life Camp or Kado';
  end if;

  select pr.id into v_199 from public.payment_requests pr
   where pr.reference = 'APC-PR-00199' and pr.site_id = c_kado and pr.status = 'disbursed' and pr.amount = 88000
     and pr.transaction_date = '2026-12-14' and pr.client_fund is null;
  select e.id into v_199_exp from public.expenses e where e.payment_request_id = v_199 and e.site_id = c_kado and e.amount = 88000;
  if v_199 is null or v_199_exp is null or (select count(*) from public.expenses where payment_request_id = v_199) <> 1 then
    raise exception 'b33 undo abort: APC-PR-00199 is not as b33 left it';
  end if;

  select count(*) into v_acct from public.user_profiles where role = 'accountant' and is_active;

  -- 1. Remove the 12 expenses b33 created (MD-specific DELETE approval required).
  delete from public.expenses where id = any(v_exp_ids);
  get diagnostics v_n = row_count;
  if v_n <> 12 then raise exception 'b33 undo abort: deleted % expenses', v_n; end if;

  -- 2. Back to md_approved with the original fields. Guard on for the status write only.
  perform set_config('app.payment_request_guard', 'on', true);
  update public.payment_requests pr
     set status = 'md_approved', bank_account_id = null, transaction_date = null,
         expense_category_id = (select c.id from public.expense_categories c where c.name = t.cat_before),
         client_fund = t.fund_before
    from b33_und t
   where t.ref = pr.reference and pr.status = 'disbursed';
  get diagnostics v_n = row_count;
  perform set_config('app.payment_request_guard', 'off', true);
  if v_n <> 12 then raise exception 'b33 undo abort: restored % requests', v_n; end if;

  for r in select pr.id from public.payment_requests pr join b33_und t on t.ref = pr.reference order by pr.reference loop
    insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
    values (r.id, null, c_undo, null, 'b33_undo', 'disbursed', 'md_approved', 'b33 reversed on the MD''s instruction');
  end loop;

  -- 3. Notices: the ones this undo creates are read at once; b33's "paid out" notices are now untrue, so read;
  --    the reminders b33 marked read are unread again (their state before b33).
  update public.notifications n set read_at = v_u
    from public.payment_requests pr join b33_und t on t.ref = pr.reference
   where n.related_id = pr.id and n.related_table = 'payment_requests' and n.created_at = v_u and n.read_at is null
     and n.title in ('Payment request ready to fund', 'Your payment request was approved');
  get diagnostics v_n = row_count;
  if v_n <> 12 * v_acct + 12 then raise exception 'b33 undo abort: % undo notices, expected %', v_n, 12 * v_acct + 12; end if;

  update public.notifications n set read_at = v_u
    from public.payment_requests pr join b33_und t on t.ref = pr.reference
   where n.related_id = pr.id and n.related_table = 'payment_requests' and n.created_at = v_t
     and n.title = 'Your payment request was disbursed' and n.read_at is null;

  update public.notifications n set read_at = null
    from public.payment_requests pr join b33_und t on t.ref = pr.reference
   where n.related_id = pr.id and n.related_table = 'payment_requests' and n.read_at = v_t
     and n.created_at < v_u and n.type = 'action_required' and n.title = any(c_old_titles);

  -- 4. APC-PR-00199 back to Life Camp.
  update public.payment_requests set site_id = c_lc where id = v_199;
  insert into public.payment_request_audit (payment_request_id, actor_id, actor_name, actor_role, action, old_status, new_status, reason)
  values (v_199, null, c_undo, null, 'site_correction', 'disbursed', 'disbursed', 'b33 reversed: back to Life Camp');

  -- 5. Postconditions: the before-state b33 checked for.
  select count(*) into v_n
    from public.payment_requests pr join b33_und t on t.ref = pr.reference
   where pr.site_id = c_lc and pr.status = 'md_approved' and pr.amount = t.amount
     and pr.bank_account_id is null and pr.transaction_date is null and pr.evidence_due_on is null
     and pr.expense_category_id is not distinct from (select c.id from public.expense_categories c where c.name = t.cat_before)
     and pr.client_fund is not distinct from t.fund_before;
  if v_n <> 12 then raise exception 'b33 undo abort: % of 12 restored', v_n; end if;
  if exists (select 1 from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id join b33_und t on t.ref = pr.reference) then
    raise exception 'b33 undo abort: an expense remains';
  end if;
  if (select count(*) from public.expenses where id = v_199_exp and site_id = c_lc) <> 1 then
    raise exception 'b33 undo abort: APC-PR-00199''s expense is not back at Life Camp';
  end if;
  if exists (select 1 from public.notifications n where n.created_at = v_u and n.read_at is null) then
    raise exception 'b33 undo abort: an unread notice was created';
  end if;
  if exists (select 1 from public.email_outbox where created_at = v_u) then
    raise exception 'b33 undo abort: an email was queued';
  end if;
end
$b33u$;
