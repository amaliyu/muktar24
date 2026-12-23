-- b32-receipt-upload.undo.sql — exact inverse of migration b32_receipt_upload_requester
--
-- ONLY with a separate, explicit MD go-ahead. It puts back the role list, so requesters in
-- other roles (assistant production managers, the ICO, other site-locked requesters) again
-- cannot upload receipts. Files uploaded while the change was in force stay where they are.
-- Block 2 of docs/tasks/b32-receipt-upload.test.sql proves this restores the original rule
-- exactly (md5 of the stored expression 5f5433d14f598915eb58b0f325d0decf).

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
