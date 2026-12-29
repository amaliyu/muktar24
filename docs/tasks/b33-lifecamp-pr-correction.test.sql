-- b33 rolled-back tests (AGENTS.md §7). Generated from b33-lifecamp-pr-correction.sql and .undo.sql;
-- the forward and undo bodies are embedded verbatim. Each block ends with raise exception, so nothing is kept.
-- forward body md5 b29bc7055437ed87e75c388e883dc8c5 · undo body md5 3d995fc99d657c2af9383c58b8069c85

-- b33 test 1 — forward change, rolled back. Reports before/after (raise exception 'TEST_RESULTS %' keeps nothing).
do $t1$
declare
  c_lc   constant uuid := '00000000-0000-4000-8000-000000000003';
  c_kado constant uuid := '00000000-0000-4000-8000-000000000002';
  c_refs constant text[] := array['APC-PR-00161','APC-PR-00169','APC-PR-00177','APC-PR-00178','APC-PR-00179','APC-PR-00181',
                                  'APC-PR-00183','APC-PR-00197','APC-PR-00198','APC-PR-00201','APC-PR-00202','APC-PR-00203'];
  c_old_titles constant text[] := array['Payment request awaiting your approval','Payment request ready to fund','New payment request to check'];
  b jsonb; a jsonb; res jsonb := '{}'; v_199exp uuid; v_old uuid[]; v_acct int;
begin

  -- snapshot (same query before and after)
  select coalesce(array_agg(n.id order by n.id), '{}') into v_old from public.notifications n join public.payment_requests pr on pr.id = n.related_id
   where pr.reference = any(c_refs) and n.related_table = 'payment_requests' and n.read_at is null and n.type = 'action_required' and n.title = any(c_old_titles);
  select e.id into v_199exp from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00199';
  select count(*) into v_acct from public.user_profiles where role = 'accountant' and is_active;

  b := jsonb_build_object(
    'lc_pr',     (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'payment_request'),
    'lc_roster', (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'daily_roster'),
    'kado',      (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_kado),
    'exp_all',   (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses),
    'exp_old_md5', (select md5(string_agg(concat_ws('|', id, amount, expense_date, category_id, site_id, status), ',' order by id)) from public.expenses where created_at < now() and id <> v_199exp),
    'pr_other_md5', (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                       from public.payment_requests where not (reference = any(c_refs)) and reference <> 'APC-PR-00199'),
    'pr13_md5',  (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                    from public.payment_requests where reference = any(c_refs) or reference = 'APC-PR-00199'),
    'notif_old_md5', (select md5(string_agg(concat_ws('|', id, read_at), ',' order by id)) from public.notifications where created_at < now() and not (id = any(v_old))),
    'old_unread', (select count(*) from public.notifications where id = any(v_old) and read_at is null),
    'notif_new', (select jsonb_object_agg(k, c) from (select type || ' | ' || title || ' | ' || case when read_at is null then 'unread' else 'read' end k, count(*) c
                    from public.notifications where created_at = now() group by 1) z),
    'audit_n',   (select count(*) from public.payment_request_audit),
    'stock_n',   (select count(*) from public.stock_movements),
    'cost_basis',(select coalesce(sum(cost_basis),0) from public.order_items),
    'outbox_n',  (select count(*) from public.email_outbox),
    'pending_unread_new', (select count(*) from public.email_alert_pending p join public.notifications n on n.id = p.notification_id where n.created_at = now() and n.read_at is null),
    'net_queue', (select count(*) from net.http_request_queue),
    'lc_spent_by_fund', (select jsonb_object_agg(coalesce(client_fund, 'untagged'), s) from (select client_fund, sum(amount) s from public.payment_requests
                           where site_id = c_lc and status in ('disbursed','closed') group by 1) f),
    'pr199', (select concat_ws('|', pr.status, pr.site_id, (select site_id from public.expenses where id = v_199exp)) from public.payment_requests pr where pr.reference = 'APC-PR-00199')
  );
  <<fwd>>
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
  end;

  a := jsonb_build_object(
    'lc_pr',     (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'payment_request'),
    'lc_roster', (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'daily_roster'),
    'kado',      (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_kado),
    'exp_all',   (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses),
    'exp_old_md5', (select md5(string_agg(concat_ws('|', id, amount, expense_date, category_id, site_id, status), ',' order by id)) from public.expenses where created_at < now() and id <> v_199exp),
    'pr_other_md5', (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                       from public.payment_requests where not (reference = any(c_refs)) and reference <> 'APC-PR-00199'),
    'pr13_md5',  (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                    from public.payment_requests where reference = any(c_refs) or reference = 'APC-PR-00199'),
    'notif_old_md5', (select md5(string_agg(concat_ws('|', id, read_at), ',' order by id)) from public.notifications where created_at < now() and not (id = any(v_old))),
    'old_unread', (select count(*) from public.notifications where id = any(v_old) and read_at is null),
    'notif_new', (select jsonb_object_agg(k, c) from (select type || ' | ' || title || ' | ' || case when read_at is null then 'unread' else 'read' end k, count(*) c
                    from public.notifications where created_at = now() group by 1) z),
    'audit_n',   (select count(*) from public.payment_request_audit),
    'stock_n',   (select count(*) from public.stock_movements),
    'cost_basis',(select coalesce(sum(cost_basis),0) from public.order_items),
    'outbox_n',  (select count(*) from public.email_outbox),
    'pending_unread_new', (select count(*) from public.email_alert_pending p join public.notifications n on n.id = p.notification_id where n.created_at = now() and n.read_at is null),
    'net_queue', (select count(*) from net.http_request_queue),
    'lc_spent_by_fund', (select jsonb_object_agg(coalesce(client_fund, 'untagged'), s) from (select client_fund, sum(amount) s from public.payment_requests
                           where site_id = c_lc and status in ('disbursed','closed') group by 1) f),
    'pr199', (select concat_ws('|', pr.status, pr.site_id, (select site_id from public.expenses where id = v_199exp)) from public.payment_requests pr where pr.reference = 'APC-PR-00199')
  );
  res := jsonb_build_object('accountants_active', v_acct, 'old_reminders', cardinality(v_old), 'before', b, 'after', a);
  raise exception 'TEST_RESULTS %', res;
end
$t1$;

-- b33 test 2 — forward then undo in one rolled-back transaction; the 13 requests, expenses and earlier notices must match the before-state.
do $t2$
declare
  c_lc   constant uuid := '00000000-0000-4000-8000-000000000003';
  c_kado constant uuid := '00000000-0000-4000-8000-000000000002';
  c_refs constant text[] := array['APC-PR-00161','APC-PR-00169','APC-PR-00177','APC-PR-00178','APC-PR-00179','APC-PR-00181',
                                  'APC-PR-00183','APC-PR-00197','APC-PR-00198','APC-PR-00201','APC-PR-00202','APC-PR-00203'];
  c_old_titles constant text[] := array['Payment request awaiting your approval','Payment request ready to fund','New payment request to check'];
  b jsonb; a jsonb; res jsonb := '{}'; v_199exp uuid; v_old uuid[]; v_acct int;
begin

  -- snapshot (same query before and after)
  select coalesce(array_agg(n.id order by n.id), '{}') into v_old from public.notifications n join public.payment_requests pr on pr.id = n.related_id
   where pr.reference = any(c_refs) and n.related_table = 'payment_requests' and n.read_at is null and n.type = 'action_required' and n.title = any(c_old_titles);
  select e.id into v_199exp from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id where pr.reference = 'APC-PR-00199';
  select count(*) into v_acct from public.user_profiles where role = 'accountant' and is_active;

  b := jsonb_build_object(
    'lc_pr',     (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'payment_request'),
    'lc_roster', (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'daily_roster'),
    'kado',      (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_kado),
    'exp_all',   (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses),
    'exp_old_md5', (select md5(string_agg(concat_ws('|', id, amount, expense_date, category_id, site_id, status), ',' order by id)) from public.expenses where created_at < now() and id <> v_199exp),
    'pr_other_md5', (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                       from public.payment_requests where not (reference = any(c_refs)) and reference <> 'APC-PR-00199'),
    'pr13_md5',  (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                    from public.payment_requests where reference = any(c_refs) or reference = 'APC-PR-00199'),
    'notif_old_md5', (select md5(string_agg(concat_ws('|', id, read_at), ',' order by id)) from public.notifications where created_at < now() and not (id = any(v_old))),
    'old_unread', (select count(*) from public.notifications where id = any(v_old) and read_at is null),
    'notif_new', (select jsonb_object_agg(k, c) from (select type || ' | ' || title || ' | ' || case when read_at is null then 'unread' else 'read' end k, count(*) c
                    from public.notifications where created_at = now() group by 1) z),
    'audit_n',   (select count(*) from public.payment_request_audit),
    'stock_n',   (select count(*) from public.stock_movements),
    'cost_basis',(select coalesce(sum(cost_basis),0) from public.order_items),
    'outbox_n',  (select count(*) from public.email_outbox),
    'pending_unread_new', (select count(*) from public.email_alert_pending p join public.notifications n on n.id = p.notification_id where n.created_at = now() and n.read_at is null),
    'net_queue', (select count(*) from net.http_request_queue),
    'lc_spent_by_fund', (select jsonb_object_agg(coalesce(client_fund, 'untagged'), s) from (select client_fund, sum(amount) s from public.payment_requests
                           where site_id = c_lc and status in ('disbursed','closed') group by 1) f),
    'pr199', (select concat_ws('|', pr.status, pr.site_id, (select site_id from public.expenses where id = v_199exp)) from public.payment_requests pr where pr.reference = 'APC-PR-00199')
  );
  <<fwd>>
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
  end;
  <<und>>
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
  end;

  a := jsonb_build_object(
    'lc_pr',     (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'payment_request'),
    'lc_roster', (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_lc and ingestion_source = 'daily_roster'),
    'kado',      (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses where site_id = c_kado),
    'exp_all',   (select jsonb_build_object('n', count(*), 'amt', coalesce(sum(amount),0)) from public.expenses),
    'exp_old_md5', (select md5(string_agg(concat_ws('|', id, amount, expense_date, category_id, site_id, status), ',' order by id)) from public.expenses where created_at < now() and id <> v_199exp),
    'pr_other_md5', (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                       from public.payment_requests where not (reference = any(c_refs)) and reference <> 'APC-PR-00199'),
    'pr13_md5',  (select md5(string_agg(concat_ws('|', id, status, amount, site_id, bank_account_id, transaction_date, expense_category_id, client_fund, evidence_due_on), ',' order by id))
                    from public.payment_requests where reference = any(c_refs) or reference = 'APC-PR-00199'),
    'notif_old_md5', (select md5(string_agg(concat_ws('|', id, read_at), ',' order by id)) from public.notifications where created_at < now() and not (id = any(v_old))),
    'old_unread', (select count(*) from public.notifications where id = any(v_old) and read_at is null),
    'notif_new', (select jsonb_object_agg(k, c) from (select type || ' | ' || title || ' | ' || case when read_at is null then 'unread' else 'read' end k, count(*) c
                    from public.notifications where created_at = now() group by 1) z),
    'audit_n',   (select count(*) from public.payment_request_audit),
    'stock_n',   (select count(*) from public.stock_movements),
    'cost_basis',(select coalesce(sum(cost_basis),0) from public.order_items),
    'outbox_n',  (select count(*) from public.email_outbox),
    'pending_unread_new', (select count(*) from public.email_alert_pending p join public.notifications n on n.id = p.notification_id where n.created_at = now() and n.read_at is null),
    'net_queue', (select count(*) from net.http_request_queue),
    'lc_spent_by_fund', (select jsonb_object_agg(coalesce(client_fund, 'untagged'), s) from (select client_fund, sum(amount) s from public.payment_requests
                           where site_id = c_lc and status in ('disbursed','closed') group by 1) f),
    'pr199', (select concat_ws('|', pr.status, pr.site_id, (select site_id from public.expenses where id = v_199exp)) from public.payment_requests pr where pr.reference = 'APC-PR-00199')
  );
  res := jsonb_build_object(
    'pr13_restored', (b->>'pr13_md5') = (a->>'pr13_md5'),
    'pr_other_unchanged', (b->>'pr_other_md5') = (a->>'pr_other_md5'),
    'expenses_restored', (b->'exp_all') = (a->'exp_all') and (b->'lc_pr') = (a->'lc_pr') and (b->'kado') = (a->'kado'),
    'exp_old_unchanged', (b->>'exp_old_md5') = (a->>'exp_old_md5'),
    'notif_old_unchanged', (b->>'notif_old_md5') = (a->>'notif_old_md5'),
    'old_reminders_unread_again', (a->>'old_unread')::int = cardinality(v_old),
    'audit_added', (a->>'audit_n')::int - (b->>'audit_n')::int,
    'notif_new', a->'notif_new', 'outbox_added', (a->>'outbox_n')::int - (b->>'outbox_n')::int,
    'pending_unread_new', a->'pending_unread_new', 'pr199', a->'pr199', 'pr199_before', b->'pr199');
  raise exception 'TEST_RESULTS %', res;
end
$t2$;

-- b33 test 3 — the ordinary path is unchanged: as the MD (impersonated), mark_funded then mark_disbursed on one of the 12.
-- Shows why b33 sets transaction_date first: without it the expense takes today's date, and the funded step notifies the accountant.
do $t3$
declare
  v_md uuid; v_pr uuid; v_exp record; v_notif int; v_pending int; res jsonb;
begin
  select id into v_md from public.user_profiles where role = 'md' and is_active order by created_at limit 1;
  select id into v_pr from public.payment_requests where reference = 'APC-PR-00161' and status = 'md_approved';
  if v_md is null or v_pr is null then raise exception 'TEST_SETUP md or request missing'; end if;
  perform set_config('request.jwt.claims', json_build_object('sub', v_md, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.advance_payment_request(v_pr, 'mark_funded');
  perform public.advance_payment_request(v_pr, 'mark_disbursed', null, 'c93f16c4-d13b-4984-a13f-f8ada3751d24');
  execute 'reset role';
  select e.amount, e.expense_date, e.site_id, e.ingestion_source into v_exp from public.expenses e where e.payment_request_id = v_pr;
  select count(*) into v_notif from public.notifications where related_id = v_pr and created_at = now() and title = 'Payment request ready to disburse';
  select count(*) into v_pending from public.email_alert_pending p join public.notifications n on n.id = p.notification_id where n.related_id = v_pr and n.created_at = now();
  res := jsonb_build_object('status', (select status from public.payment_requests where id = v_pr),
    'expense', to_jsonb(v_exp), 'today', current_date, 'accountant_notices', v_notif, 'email_pending', v_pending,
    'audit_actions', (select jsonb_agg(action order by created_at) from public.payment_request_audit where payment_request_id = v_pr and created_at = now()));
  raise exception 'TEST_RESULTS %', res;
end
$t3$;

-- b33 test 4 — guards: a second run aborts; a drifted request aborts. The forward body is loaded once as a
-- pg_temp function inside this rolled-back transaction and called three times.
do $t4$
declare res jsonb := '{}'; v_msg text;
begin
  execute $def$create function pg_temp.b33_fwd_t() returns void language plpgsql as $fn$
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
end;
$fn$$def$;
  begin
    perform pg_temp.b33_fwd_t();
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('repeat', 'NOT BLOCKED');
  exception when others then
    get stacked diagnostics v_msg = message_text;
    res := res || jsonb_build_object('repeat', v_msg);
  end;
  begin
    update public.payment_requests set amount = amount + 1 where reference = 'APC-PR-00161';
    perform pg_temp.b33_fwd_t();
    res := res || jsonb_build_object('drift', 'NOT BLOCKED');
  exception when others then
    get stacked diagnostics v_msg = message_text;
    res := res || jsonb_build_object('drift', v_msg);
  end;
  raise exception 'TEST_RESULTS %', res;
end
$t4$;
