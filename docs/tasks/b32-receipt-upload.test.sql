-- b32-receipt-upload.test.sql — rolled-back tests for docs/tasks/b32-receipt-upload.md
--
-- Run each DO block on its own, as postgres, through the Supabase connector. Every block:
--   * stops with PRECHECK_FAILED unless every rule the proof depends on matches the reviewed
--     baseline (the storage INSERT rule with its command, mode and role; the storage and receipt
--     SELECT rules; the receipt INSERT rule; the payment-request SELECT and site-lock rules; the
--     own-profile SELECT rule; the has_any_role and my_assigned_site bodies; one INSERT rule only
--     for this bucket) and every test identity exists;
--   * applies the migration text verbatim inside its own transaction;
--   * runs each case as the real role (SET LOCAL ROLE authenticated / anon) with JWT claims;
--   * ends with RAISE EXCEPTION ('TEST_RESULTS …' or 'TEST_FAILED …') on every path, so it all
--     rolls back. A case that gets anything other than its expected result is a failure.
-- Nothing outside the transaction is touched: storage.objects rows are inserted only inside it
-- (no file is stored; its only triggers fire on update and delete); user_role_grants rows used for
-- temporary roles (and the ICO's grants, suspended per case and restored) and payment_request_attachments rows
-- have gen_random_uuid() ids and no triggers;
-- no notification or pg_net call is made. Output: role labels, allowed/denied, counts and hashes.

-- =====================================================================
-- Block 1 of 2: who can put a file in a request's receipt folder, before vs after
-- =====================================================================
do $$
declare
  v_pr uuid; v_apm uuid; v_lm uuid; v_lm_pr uuid; v_lm_pr_wrong uuid; v_ico uuid; v_ico_pr uuid;
  v_acct uuid; v_md uuid; v_inact uuid; v_inact_pr uuid; v_gid uuid;
  fails text[] := '{}';
  r jsonb := '{}';
  cases jsonb; c jsonb; pass int; res text; n bigint; suspended uuid[];
  tag text := 'b32 test ' || gen_random_uuid()::text;
begin
  -- identities and requests (ids stay inside the block; only labels are reported)
  select q.id, q.requested_by into v_pr, v_apm from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where q.reference = 'APC-PR-00189' and p.role = 'assistant_production_manager' and p.is_active
     and p.assigned_site_id is not null and q.site_id = p.assigned_site_id;
  select q.requested_by, q.id into v_lm, v_lm_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.role = 'logistics_manager' and p.is_active and q.site_id = p.assigned_site_id
   order by q.created_at desc limit 1;
  select q.id into v_lm_pr_wrong from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.id = v_lm and q.site_id is distinct from p.assigned_site_id
   order by q.created_at desc limit 1;
  select q.requested_by, q.id into v_ico, v_ico_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.role = 'ico' and p.is_active order by q.created_at desc limit 1;
  select id into v_acct from public.user_profiles where role = 'accountant' and is_active order by created_at limit 1;
  select id into v_md from public.user_profiles where role = 'md' and is_active order by created_at limit 1;
  select q.requested_by, q.id into v_inact, v_inact_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where not p.is_active order by q.created_at desc limit 1;
  -- PRECHECK: stop unless every rule this proof depends on matches the reviewed baseline (23 Dec 2026)
  if (select md5(pg_get_expr(polwithcheck, polrelid)) || polcmd::text || polpermissive::text
        || array_to_string(array(select x::regrole::text from unnest(polroles) x), ',')
        from pg_policy where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_insert')
       is distinct from '5f5433d14f598915eb58b0f325d0decf' || 'a' || 'true' || 'authenticated'
     or (select md5(pg_get_expr(polqual, polrelid)) from pg_policy
        where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_select')
       is distinct from 'febc446cc9879acb1d326ba9c57e7fe7'
     or (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
        where polrelid = 'public.payment_request_attachments'::regclass and polname = 'payment_request_attachments_insert')
       is distinct from 'cb85971431eabe09a05a85810a9f9904'
     or (select md5(pg_get_expr(polqual, polrelid)) from pg_policy
        where polrelid = 'public.payment_request_attachments'::regclass and polname = 'payment_request_attachments_select')
       is distinct from '202270a8c6138faaba646817f0f84eaf'
     or (select md5(pg_get_expr(polqual, polrelid)) || polpermissive::text from pg_policy
        where polrelid = 'public.payment_requests'::regclass and polname = 'payment_requests_select')
       is distinct from '7d9a64ac655ac1cd74bc8dd435a45877' || 'true'
     or (select md5(pg_get_expr(polqual, polrelid)) || polpermissive::text from pg_policy
        where polrelid = 'public.payment_requests'::regclass and polname = 'payment_requests_assigned_site')
       is distinct from 'c3fb15c27353a286853ab7ce6c942f13' || 'false'
     or (select md5(pg_get_expr(polqual, polrelid)) from pg_policy
        where polrelid = 'public.user_profiles'::regclass and polname = 'user_profiles_select')
       is distinct from '99bc497bcfadb7b8321fc2b7d15b36f6'
     or (select md5(prosrc) from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure)
       is distinct from '9e495c2cadc05ada2af9a8019c9ae591'
     or (select md5(prosrc) from pg_proc where oid = 'public.my_assigned_site()'::regprocedure)
       is distinct from '88770777aede502df90daaabf99c4089'
     or (select count(*) from pg_policy where polrelid = 'storage.objects'::regclass and polcmd in ('a', '*')
          and coalesce(pg_get_expr(polwithcheck, polrelid), '') like '%payment-request-attachments%') <> 1
     or v_apm is null or v_lm is null or v_lm_pr is null or v_lm_pr_wrong is null or v_ico is null
     or v_acct is null or v_md is null or v_inact is null
  then
    raise exception 'PRECHECK_FAILED: live rules or test identities differ from the reviewed baseline; nothing tested';
  end if;

  -- label, who (null = anon), folder (request id), expected before, expected after,
  -- temporary extra role (granted for the case only), 'without_grants' (the user's active grants suspended for the case only)
  cases := jsonb_build_array(
    -- newly eligible: a requester holding no role in the old list
    jsonb_build_array('apm_own_request',                  v_apm,   v_pr,          'denied',  'allowed', null, null),
    jsonb_build_array('ico_own_request_without_grants',   v_ico,   v_ico_pr,      'denied',  'allowed', null, 'without_grants'),
    -- must stay refused
    jsonb_build_array('apm_on_logistics_request',         v_apm,   v_lm_pr,       'denied',  'denied',  null, null),
    jsonb_build_array('apm_unknown_folder',               v_apm,   gen_random_uuid(), 'denied', 'denied', null, null),
    jsonb_build_array('ico_on_apm_request_without_grants', v_ico,  v_pr,          'denied',  'denied',  null, 'without_grants'),
    jsonb_build_array('logistics_on_apm_request',         v_lm,    v_pr,          'denied',  'denied',  null, null),
    jsonb_build_array('logistics_own_other_site',         v_lm,    v_lm_pr_wrong, 'denied',  'denied',  null, null),
    jsonb_build_array('inactive_owner_own_request',       v_inact, v_inact_pr,    'denied',  'denied',  null, null),
    jsonb_build_array('anon_on_apm_request',              null,    v_pr,          'denied',  'denied',  null, null),
    -- unchanged: the roles in the old list, and the ICO as live today (active accountant and hr_officer grants)
    jsonb_build_array('md_on_apm_request',                v_md,    v_pr,          'allowed', 'allowed', null, null),
    jsonb_build_array('accountant_on_apm_request',        v_acct,  v_pr,          'allowed', 'allowed', null, null),
    jsonb_build_array('logistics_own_request',            v_lm,    v_lm_pr,       'allowed', 'allowed', null, null),
    jsonb_build_array('ico_own_request_with_grants',      v_ico,   v_ico_pr,      'allowed', 'allowed', null, null),
    jsonb_build_array('ico_on_apm_request_with_grants',   v_ico,   v_pr,          'allowed', 'allowed', null, null),
    -- no active user holds these as a primary role, so each is tested as a temporary grant on the APM
    jsonb_build_array('production_manager_own_request',   v_apm,   v_pr,          'allowed', 'allowed', 'production_manager', null),
    jsonb_build_array('bdm_own_request',                  v_apm,   v_pr,          'allowed', 'allowed', 'bdm', null),
    jsonb_build_array('hr_officer_own_request',           v_apm,   v_pr,          'allowed', 'allowed', 'hr_officer', null));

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
              join public.user_profiles up on up.id = pr.requested_by
              where pr.id::text = (storage.foldername(objects.name))[1]
                and pr.requested_by = auth.uid()
                and up.is_active
            )
          )
        );
    end if;
    foreach c in array array(select jsonb_array_elements(cases)) loop
      suspended := '{}';
      if c->>6 = 'without_grants' then
        with s as (update public.user_role_grants set revoked_at = now()
                    where user_id = (c->>1)::uuid and revoked_at is null returning id)
        select coalesce(array_agg(id), '{}') into suspended from s;
      end if;
      if c->>5 is not null then
        insert into public.user_role_grants (user_id, role, reason)
          values ((c->>1)::uuid, c->>5, 'b32 test, rolled back') returning id into v_gid;
      end if;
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
      if c->>5 is not null then
        delete from public.user_role_grants where id = v_gid;
      end if;
      if cardinality(suspended) > 0 then
        update public.user_role_grants set revoked_at = null where id = any(suspended);
      end if;
      r := jsonb_set(r, array[c->>0], coalesce(r->(c->>0), '{}'::jsonb) || jsonb_build_object(case when pass = 1 then 'before' else 'after' end, res));
      if res is distinct from (c->>(2 + pass)) then
        fails := array_append(fails, format('%s %s: got %s, expected %s', c->>0, case when pass = 1 then 'before' else 'after' end, res, c->>(2 + pass)));
      end if;
    end loop;
  end loop;

  -- After the change, the APM's whole upload works end to end, and the APM can see both parts
  perform set_config('request.jwt.claims', json_build_object('sub', v_apm, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from storage.objects
   where bucket_id = 'payment-request-attachments' and name = v_pr::text || '/b32-test-2-apm_own_request.jpg';
  r := r || jsonb_build_object('apm_sees_own_file_after', n);
  if n is distinct from 1 then fails := array_append(fails, 'APM cannot see exactly one own uploaded file after the change'::text); end if;
  begin
    insert into public.payment_request_attachments (payment_request_id, file_path, uploaded_by, note)
      values (v_pr, v_pr::text || '/b32-test-2-apm_own_request.jpg', v_apm, tag);
    res := 'allowed';
  exception
    when insufficient_privilege then res := 'denied';
    when others then res := 'ERR:' || sqlstate;
  end;
  select count(*) into n from public.payment_request_attachments where payment_request_id = v_pr and note = tag;
  reset role;
  r := r || jsonb_build_object('apm_receipt_row_after', res, 'apm_sees_own_receipt_row_after', n);
  if res is distinct from 'allowed' then fails := array_append(fails, 'APM could not add the receipt row after the change'::text); end if;
  if n is distinct from 1 then fails := array_append(fails, 'APM cannot see exactly one own receipt row after the change'::text); end if;

  -- The stored rule must be exactly the reviewed one
  r := r || jsonb_build_object('policy_md5_after', (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
      where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_insert'));
  if r->>'policy_md5_after' is distinct from '6598120234b0856308b8ce90ccf0a3bb' then
    fails := array_append(fails, 'stored rule after the change differs from the reviewed expression'::text);
  end if;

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
  v_pr uuid; v_apm uuid; v_lm uuid; v_lm_pr uuid; v_lm_pr_wrong uuid; v_ico uuid; v_ico_pr uuid;
  v_acct uuid; v_md uuid; v_inact uuid; v_inact_pr uuid; v_gid uuid;
  fails text[] := '{}';
  r jsonb := '{}';
begin
  -- identities and requests (ids stay inside the block; only labels are reported)
  select q.id, q.requested_by into v_pr, v_apm from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where q.reference = 'APC-PR-00189' and p.role = 'assistant_production_manager' and p.is_active
     and p.assigned_site_id is not null and q.site_id = p.assigned_site_id;
  select q.requested_by, q.id into v_lm, v_lm_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.role = 'logistics_manager' and p.is_active and q.site_id = p.assigned_site_id
   order by q.created_at desc limit 1;
  select q.id into v_lm_pr_wrong from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.id = v_lm and q.site_id is distinct from p.assigned_site_id
   order by q.created_at desc limit 1;
  select q.requested_by, q.id into v_ico, v_ico_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where p.role = 'ico' and p.is_active order by q.created_at desc limit 1;
  select id into v_acct from public.user_profiles where role = 'accountant' and is_active order by created_at limit 1;
  select id into v_md from public.user_profiles where role = 'md' and is_active order by created_at limit 1;
  select q.requested_by, q.id into v_inact, v_inact_pr from public.payment_requests q
    join public.user_profiles p on p.id = q.requested_by
   where not p.is_active order by q.created_at desc limit 1;
  -- PRECHECK: stop unless every rule this proof depends on matches the reviewed baseline (23 Dec 2026)
  if (select md5(pg_get_expr(polwithcheck, polrelid)) || polcmd::text || polpermissive::text
        || array_to_string(array(select x::regrole::text from unnest(polroles) x), ',')
        from pg_policy where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_insert')
       is distinct from '5f5433d14f598915eb58b0f325d0decf' || 'a' || 'true' || 'authenticated'
     or (select md5(pg_get_expr(polqual, polrelid)) from pg_policy
        where polrelid = 'storage.objects'::regclass and polname = 'payment_request_attachments_storage_select')
       is distinct from 'febc446cc9879acb1d326ba9c57e7fe7'
     or (select md5(pg_get_expr(polwithcheck, polrelid)) from pg_policy
        where polrelid = 'public.payment_request_attachments'::regclass and polname = 'payment_request_attachments_insert')
       is distinct from 'cb85971431eabe09a05a85810a9f9904'
     or (select md5(pg_get_expr(polqual, polrelid)) from pg_policy
        where polrelid = 'public.payment_request_attachments'::regclass and polname = 'payment_request_attachments_select')
       is distinct from '202270a8c6138faaba646817f0f84eaf'
     or (select md5(pg_get_expr(polqual, polrelid)) || polpermissive::text from pg_policy
        where polrelid = 'public.payment_requests'::regclass and polname = 'payment_requests_select')
       is distinct from '7d9a64ac655ac1cd74bc8dd435a45877' || 'true'
     or (select md5(pg_get_expr(polqual, polrelid)) || polpermissive::text from pg_policy
        where polrelid = 'public.payment_requests'::regclass and polname = 'payment_requests_assigned_site')
       is distinct from 'c3fb15c27353a286853ab7ce6c942f13' || 'false'
     or (select md5(pg_get_expr(polqual, polrelid)) from pg_policy
        where polrelid = 'public.user_profiles'::regclass and polname = 'user_profiles_select')
       is distinct from '99bc497bcfadb7b8321fc2b7d15b36f6'
     or (select md5(prosrc) from pg_proc where oid = 'public.has_any_role(text[])'::regprocedure)
       is distinct from '9e495c2cadc05ada2af9a8019c9ae591'
     or (select md5(prosrc) from pg_proc where oid = 'public.my_assigned_site()'::regprocedure)
       is distinct from '88770777aede502df90daaabf99c4089'
     or (select count(*) from pg_policy where polrelid = 'storage.objects'::regclass and polcmd in ('a', '*')
          and coalesce(pg_get_expr(polwithcheck, polrelid), '') like '%payment-request-attachments%') <> 1
     or v_apm is null or v_lm is null or v_lm_pr is null or v_lm_pr_wrong is null or v_ico is null
     or v_acct is null or v_md is null or v_inact is null
  then
    raise exception 'PRECHECK_FAILED: live rules or test identities differ from the reviewed baseline; nothing tested';
  end if;

  alter policy payment_request_attachments_storage_insert on storage.objects
    with check (
      bucket_id = 'payment-request-attachments'
      and (
        public.has_any_role(array['md', 'accountant'])
        or exists (
          select 1
          from public.payment_requests pr
          join public.user_profiles up on up.id = pr.requested_by
          where pr.id::text = (storage.foldername(objects.name))[1]
            and pr.requested_by = auth.uid()
            and up.is_active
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
  if r->>'policy_md5_after_undo' is distinct from '5f5433d14f598915eb58b0f325d0decf' then
    fails := array_append(fails, 'undo did not restore the original rule exactly'::text);
  end if;

  -- Always end in an exception, so the whole block rolls back
  if cardinality(fails) > 0 then
    raise exception 'TEST_FAILED %', jsonb_build_object('failures', to_jsonb(fails), 'results', r);
  end if;
  raise exception 'TEST_RESULTS %', r;
end $$;
