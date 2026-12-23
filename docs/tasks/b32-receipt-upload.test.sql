-- b32-receipt-upload.test.sql — rolled-back tests for docs/tasks/b32-receipt-upload.md
--
-- Run each DO block on its own, as postgres, through the Supabase connector.
-- Every block stops with PRECHECK_FAILED if the live rules no longer match the reviewed
-- baseline, applies the migration text verbatim inside its own transaction, switches to the
-- real execution roles (SET LOCAL ROLE authenticated / anon) with JWT claims, and always ends
-- with RAISE EXCEPTION ('TEST_RESULTS …' or 'TEST_FAILED …'), so everything rolls back.
-- Nothing outside the transaction is touched: storage.objects rows are inserted only inside it
-- (no file is stored; its only triggers fire on update and delete), ids are gen_random_uuid(),
-- payment_request_attachments has no triggers, and no notification or pg_net call is made.
-- Output: role labels and allowed/denied only.

-- =====================================================================
-- Block 1 of 2: who can put a file in a request's receipt folder, before vs after
-- =====================================================================
do $$
declare
  v_pr uuid; v_apm uuid; v_lm uuid; v_lm_pr uuid; v_acct uuid;
  cases jsonb; c jsonb; pass int; res text;
  fails text[] := '{}';
  r jsonb := '{}';
begin
  -- identities and requests (ids stay inside the block; only labels are reported)
  select q.id, q.requested_by into v_pr, v_apm from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where q.reference = 'APC-PR-00189' and p.role = 'assistant_production_manager' and p.assigned_site_id is not null;
  select q.requested_by, q.id into v_lm, v_lm_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.role = 'logistics_manager' and p.is_active order by q.created_at desc limit 1;
  select id into v_acct from public.user_profiles where role = 'accountant' and is_active order by created_at limit 1;
  -- PRECHECK: stop unless the live policies and the test request match the reviewed baseline
  if (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
        where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_insert')
       is distinct from '5f5433d14f598915eb58b0f325d0decf'
     or (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
        where polrelid = 'public.payment_request_attachments'::regclass and polname = 'payment_request_attachments_insert')
       is distinct from 'cb85971431eabe09a05a85810a9f9904'
     or v_apm is null or v_lm is null or v_lm_pr is null or v_acct is null
  then
    raise exception 'PRECHECK_FAILED: live policies or test identities differ from the reviewed baseline; nothing tested';
  end if;
  -- label, who, folder (request id), expected before, expected after
  cases := jsonb_build_array(
    jsonb_build_array('apm_own_request',        v_apm,  v_pr,    'denied',  'allowed'),
    jsonb_build_array('apm_other_request',      v_apm,  v_lm_pr, 'denied',  'denied'),
    jsonb_build_array('apm_unknown_folder',     v_apm,  gen_random_uuid(), 'denied', 'denied'),
    jsonb_build_array('logistics_own_request',  v_lm,   v_lm_pr, 'allowed', 'allowed'),
    jsonb_build_array('logistics_on_apm_request', v_lm, v_pr,    'denied',  'denied'),
    jsonb_build_array('accountant_on_apm_request', v_acct, v_pr, 'allowed', 'allowed'),
    jsonb_build_array('anon_on_apm_request',    null,   v_pr,    'denied',  'denied'));

  for pass in 1..2 loop
    if pass = 2 then
      -- APPLY: the migration, verbatim
      alter policy payment_request_attachments_storage_insert on storage.objects
        with check (
          bucket_id = 'payment-request-attachments'
          and (
            public.has_any_role(array['md', 'accountant'])
            or exists (
              select 1
              from public.payment_requests pr
              where pr.id::text = (storage.foldername(objects.name))[1]
                and pr.requested_by = auth.uid()
            )
          )
        );
    end if;
    foreach c in array array(select jsonb_array_elements(cases)) loop
      if c->>1 is null then
        perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
        set local role anon;
      else
        perform set_config('request.jwt.claims', json_build_object('sub', c->>1, 'role', 'authenticated')::text, true);
        set local role authenticated;
      end if;
      begin
        insert into storage.objects (bucket_id, name)
          values ('payment-request-attachments', (c->>2) || '/b32-test-' || pass || '-' || (c->>0) || '.jpg');
        res := 'allowed';
      exception
        when insufficient_privilege then res := 'denied';
        when others then res := 'ERR:' || sqlstate;
      end;
      reset role;
      r := jsonb_set(r, array[c->>0], coalesce(r->(c->>0), '{}'::jsonb) || jsonb_build_object(case when pass = 1 then 'before' else 'after' end, res));
      if res is distinct from (c->>(2 + pass)) then
        fails := array_append(fails, format('%s %s: got %s, expected %s', c->>0, case when pass = 1 then 'before' else 'after' end, res, c->>(2 + pass)));
      end if;
    end loop;
  end loop;

  -- After the change, the requester's whole upload goes through: the receipt record too
  perform set_config('request.jwt.claims', json_build_object('sub', v_apm, 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    insert into public.payment_request_attachments (payment_request_id, file_path, uploaded_by, note)
      values (v_pr, v_pr::text || '/b32-test-2-apm_own_request.jpg', v_apm, 'b32 test, rolled back');
    res := 'allowed';
  exception
    when insufficient_privilege then res := 'denied';
    when others then res := 'ERR:' || sqlstate;
  end;
  r := r || jsonb_build_object('apm_receipt_record_after', res,
                               'apm_sees_receipt_after', (select count(*) from public.payment_request_attachments where payment_request_id = v_pr and note = 'b32 test, rolled back'));
  reset role;
  if res <> 'allowed' then fails := array_append(fails, 'requester could not add the receipt record after the change'::text); end if;

  r := r || jsonb_build_object('policy_md5_after', (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
      where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_insert'));

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;

-- =====================================================================
-- Block 2 of 2: the undo restores the original rule exactly
-- =====================================================================
do $$
declare
  v_pr uuid; v_apm uuid; v_lm uuid; v_lm_pr uuid; v_acct uuid;
  fails text[] := '{}';
  r jsonb := '{}';
begin
  -- identities and requests (ids stay inside the block; only labels are reported)
  select q.id, q.requested_by into v_pr, v_apm from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where q.reference = 'APC-PR-00189' and p.role = 'assistant_production_manager' and p.assigned_site_id is not null;
  select q.requested_by, q.id into v_lm, v_lm_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.role = 'logistics_manager' and p.is_active order by q.created_at desc limit 1;
  select id into v_acct from public.user_profiles where role = 'accountant' and is_active order by created_at limit 1;
  -- PRECHECK: stop unless the live policies and the test request match the reviewed baseline
  if (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
        where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_insert')
       is distinct from '5f5433d14f598915eb58b0f325d0decf'
     or (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
        where polrelid = 'public.payment_request_attachments'::regclass and polname = 'payment_request_attachments_insert')
       is distinct from 'cb85971431eabe09a05a85810a9f9904'
     or v_apm is null or v_lm is null or v_lm_pr is null or v_acct is null
  then
    raise exception 'PRECHECK_FAILED: live policies or test identities differ from the reviewed baseline; nothing tested';
  end if;

  alter policy payment_request_attachments_storage_insert on storage.objects
    with check (
      bucket_id = 'payment-request-attachments'
      and (
        public.has_any_role(array['md', 'accountant'])
        or exists (
          select 1
          from public.payment_requests pr
          where pr.id::text = (storage.foldername(objects.name))[1]
            and pr.requested_by = auth.uid()
        )
      )
    );

  -- UNDO, verbatim from docs/tasks/b32-receipt-upload.undo.sql
  alter policy payment_request_attachments_storage_insert on storage.objects
    with check (
      (bucket_id = 'payment-request-attachments'::text)
      and (
        has_any_role(array['md'::text, 'accountant'::text])
        or (
          has_any_role(array['production_manager'::text, 'logistics_manager'::text, 'bdm'::text, 'hr_officer'::text])
          and exists (
            select 1
            from payment_requests pr
            where ((pr.id)::text = (storage.foldername(objects.name))[1])
              and (pr.requested_by = auth.uid())
          )
        )
      )
    );

  r := jsonb_build_object('policy_md5_after_undo', (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
      where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_insert'));
  if r->>'policy_md5_after_undo' <> '5f5433d14f598915eb58b0f325d0decf' then
    fails := array_append(fails, 'undo did not restore the original rule exactly'::text);
  end if;

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;
