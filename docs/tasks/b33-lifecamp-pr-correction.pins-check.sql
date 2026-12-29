-- b33 pins check — READ-ONLY. Computes, from live tables, the pins b33-lifecamp-pr-correction.pins.sql would capture,
-- and their seal. Run it before the capture (to confirm the reviewed seal); after it, also run the commented query at the end.
-- Reminders are pinned whether read or not, so a person reading their bell before the capture does not change the seal.
-- Returns counts and one md5; no ids are printed.
with refs12 as (
  select unnest(array['APC-PR-00161','APC-PR-00169','APC-PR-00177','APC-PR-00178','APC-PR-00179','APC-PR-00181',
                      'APC-PR-00183','APC-PR-00197','APC-PR-00198','APC-PR-00201','APC-PR-00202','APC-PR-00203']) ref
), pins as (
  select 'request'::text kind, pr.reference ref, pr.id pinned_id, jsonb_build_object(
           'audit_count', (select count(*) from public.payment_request_audit a where a.payment_request_id = pr.id),
           'last_audit',  (select a.id from public.payment_request_audit a where a.payment_request_id = pr.id order by a.created_at desc, a.id desc limit 1),
           'last_status', (select a.new_status from public.payment_request_audit a where a.payment_request_id = pr.id order by a.created_at desc, a.id desc limit 1),
           'id_md5', md5(concat_ws('|', pr.id, pr.reference, pr.purpose, pr.requested_by,
                                   extract(epoch from pr.created_at), pr.amount, pr.disbursement_method, pr.site_id)),
           'attachments', (select count(*) from public.payment_request_attachments x where x.payment_request_id = pr.id)) detail
    from public.payment_requests pr
   where pr.reference in (select ref from refs12) or pr.reference in ('APC-PR-00167', 'APC-PR-00199')
  union all
  select 'reminder', pr.reference, n.id, jsonb_build_object('title', n.title, 'type', n.type, 'recipient_role', up.role)
    from public.notifications n
    join public.payment_requests pr on pr.id = n.related_id
    join public.user_profiles up on up.id = n.recipient_id
   where pr.reference in (select ref from refs12) and n.related_table = 'payment_requests'
     and n.type = 'action_required'
     and n.title in ('Payment request awaiting your approval', 'Payment request ready to fund', 'New payment request to check')
  union all
  select 'expense', pr.reference, e.id,
         jsonb_build_object('amount', e.amount, 'expense_date', e.expense_date, 'site_id', e.site_id, 'category_id', e.category_id,
                            'status', e.status)
    from public.expenses e join public.payment_requests pr on pr.id = e.payment_request_id
   where pr.reference in ('APC-PR-00167', 'APC-PR-00199')
)
select count(*) filter (where kind = 'request') requests, count(*) filter (where kind = 'reminder') reminders,
       count(*) filter (where kind = 'expense') expenses,
       md5(string_agg(concat_ws('|', kind, ref, pinned_id, detail::text), ',' order by kind, ref, pinned_id)) seal
  from pins;

-- After the capture only: the stored seal must equal the one above (and the literal in b33-lifecamp-pr-correction.sql).
-- select count(*) n, md5(string_agg(concat_ws('|', kind, ref, pinned_id, detail::text), ',' order by kind, ref, pinned_id)) seal
--   from ops.change_pins where change_id = 'b33' and stage = 'reviewed';
