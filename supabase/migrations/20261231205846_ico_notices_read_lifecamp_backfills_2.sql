-- Mark as read the ICO "New payment request to check" notices raised by the
-- 31 Dec 2026 backfills APC-PR-00234..00236 (already paid on 23 and 30 Dec; nothing to check).
-- MD go-ahead 31 Dec 2026 (same approach as 20261231203625). Only read_at changes.
-- The requester's "paid" notices are kept. Fails unless exactly 3 notices match.
do $$
declare v int;
begin
  update public.notifications n
     set read_at = now()
    from public.payment_requests pr
   where n.related_table = 'payment_requests'
     and n.related_id = pr.id
     and pr.reference in ('APC-PR-00234','APC-PR-00235','APC-PR-00236')
     and n.title = 'New payment request to check'
     and n.read_at is null;
  get diagnostics v = row_count;
  if v <> 3 then
    raise exception 'Expected 3 notices to mark read, found %', v;
  end if;
end $$;