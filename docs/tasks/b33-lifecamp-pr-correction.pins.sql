-- ops_change_pins_b33 — DRAFT for review (spec docs/tasks/b33-lifecamp-pr-correction.md v6).
-- Not applied. Applied before b33 itself, after the ChatGPT second review and the MD's go-ahead.
-- 1. A private, reusable table for the exact live-record identities a reviewed data correction pins (AGENTS §7).
--    Not app data: no app or API role (anon, authenticated, authenticator, service_role) has any privilege on it.
--    Platform roles holding pg_read_all_data (supabase_read_only_user, supabase_etl_admin) can read it, as they can read every table.
-- 2. b33's pins, captured by criteria, each checked against the reviewed state. Live ids stay in the database, never in git.
--    The set is sealed by one md5 (see b33-lifecamp-pr-correction.pins-check.sql). The capture aborts unless it gives that seal,
--    so a changed record leaves nothing committed; b33 checks the seal again before it runs.
create schema ops;
revoke all on schema ops from public, anon, authenticated, service_role;
comment on schema ops is 'Operations records for reviewed data corrections. Not exposed to the API; no app role has access.';

create table ops.change_pins (
  change_id   text        not null,                                   -- task id, e.g. 'b33'
  stage       text        not null check (stage in ('reviewed', 'created')),
  kind        text        not null,                                   -- e.g. 'request', 'reminder', 'expense', 'expense_created'
  ref         text        not null,                                   -- business reference, e.g. APC-PR-00161
  pinned_id   uuid        not null,                                   -- the live record's id
  detail      jsonb       not null default '{}'::jsonb,               -- the reviewed state of that record
  captured_at timestamptz not null default now(),
  primary key (change_id, kind, pinned_id)
);
alter table ops.change_pins enable row level security;
revoke all on table ops.change_pins from public, anon, authenticated, service_role;
comment on table ops.change_pins is 'Exact live-record identities pinned for reviewed data corrections (AGENTS §7). No app role has access.';

do $b33p$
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
$b33p$;
