-- b32: whoever raised a payment request can upload its receipts, whatever their role (MD, 23 Dec 2026).
-- Spec: docs/tasks/b32-receipt-upload.md (ChatGPT red-list verdict at c63a301; MD's written acceptance of the
-- listed final-check gaps on PR #221). Tests: docs/tasks/b32-receipt-upload.test.sql (both blocks passed on
-- the day). Undo: docs/tasks/b32-receipt-upload.undo.sql.
-- Only the WITH CHECK of one storage policy changes: the requester branch no longer needs a role from the old
-- list (production_manager, logistics_manager, bdm, hr_officer), but still needs an active profile. MD/accountant unchanged.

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
