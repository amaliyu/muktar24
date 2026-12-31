-- Mark as read the ICO "New payment request to check" notices raised by the
-- 31 Dec 2026 backfills APC-PR-00227..00233 (already paid in December; nothing to check).
-- MD go-ahead 31 Dec 2026. Only read_at changes. The requesters' "paid" notices are kept.
-- Fails unless exactly 7 notices match.
do $$
declare v int;
begin
  update public.notifications n
     set read_at = now()
    from public.payment_requests pr
   where n.related_table = 'payment_requests'
     and n.related_id = pr.id
     and pr.reference in ('APC-PR-00227','APC-PR-00228','APC-PR-00229','APC-PR-00230','APC-PR-00231','APC-PR-00232','APC-PR-00233')
     and n.title = 'New payment request to check'
     and n.read_at is null;
  get diagnostics v = row_count;
  if v <> 7 then
    raise exception 'Expected 7 notices to mark read, found %', v;
  end if;
end $$;