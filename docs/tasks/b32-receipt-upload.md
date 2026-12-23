# b32 — Whoever raised a payment request can upload its receipts

**Path:** red list (RLS on `storage.objects`; AGENTS.md §5, item 3) · full path, no app change  
**Writer:** Claude (database) · **Reviewer:** ChatGPT, red-list second review before applying and on the `db/` PR · **Codex:** not needed  
**Branch:** `task/b32-receipt-upload` · **Spec commit:** stated in the review request  
**Files:** this spec; the tests `docs/tasks/b32-receipt-upload.test.sql`; the undo `docs/tasks/b32-receipt-upload.undo.sql`

## Goal (MD's words)

On 23 Dec 2026 the Kado site manager tried to attach receipts to APC-PR-00188 and 00189 and got "new row violates row-level security policy". Claude offered two options: (1) a workaround, where the accountant uploads for him; (2) a fix, where whoever raised a request can upload receipts to it, whatever their role. The MD chose option 2: **"Let take option 2. Let fix it"** (23 Dec 2026).

## What is wrong (live, 23 Dec 2026, catalog and count reads only)

Uploading a receipt (`paymentRequestsService.uploadAttachment`) has two steps:

1. **The file goes into storage**, bucket `payment-request-attachments`, at `<request id>/<time>.<ext>`. The `storage.objects` INSERT policy `payment_request_attachments_storage_insert` (from migration `20260709175449 phase5b_closure_logic`) allows:
   - `md` and `accountant`;
   - a requester only if they also hold one of `production_manager`, `logistics_manager`, `bdm` or `hr_officer`.
2. **A row is inserted in `payment_request_attachments`.** Its INSERT policy allows `md`, `accountant` **or any requester** of that request.

The role list in step 1 is older than the roles that now raise requests. Since the site rollout, `payment_requests_insert_assigned_site` lets **any site-locked user** raise requests, whatever their role. The Kado site manager's role is `assistant_production_manager`. So step 1 refuses his file, and step 2 never runs.

**Evidence:**
- **APC-PR-00188 and APC-PR-00189:** both raised by a site-locked `assistant_production_manager`, category closed by receipt; 0 receipts, 0 stored files.
- **Requests by requester role:** `assistant_production_manager` 32 (22 open: md_approved, funded or disbursed); `ico` 1; the rest are roles in the list.
- **Receipts ever uploaded, by uploader role:** `logistics_manager` 5, `production_manager` 2. **None by any other role.**
- **The app already offers the upload to the requester** when the category closes by receipt (`canUploadEvidence`, `src/App.jsx` ~line 8957). The screen and the database disagree, which breaks AGENTS §8 "Locks".

**Not caused by setup step 4** (17 Dec). That migration changed no policy text. A permission problem from it would also read "permission denied for function", not an RLS violation.

## Database change

Migration `b32_receipt_upload_requester`. Only the WITH CHECK of one existing policy changes. The policy keeps its name, command (INSERT) and role (`authenticated`); no table, row, grant or function changes.

```sql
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
```

**Before → after**, for an INSERT into the bucket:

| Who | Before | After |
| --- | --- | --- |
| `md`, `accountant` (any request folder) | allowed | allowed (unchanged) |
| Requester in `production_manager` / `logistics_manager` / `bdm` / `hr_officer`, own request | allowed | allowed (unchanged) |
| **Requester in any other role, own request** (e.g. `assistant_production_manager`, `ico`, site-locked `staff`) | **refused** | **allowed** |
| Anyone else, someone else's request, or a folder that isn't a request | refused | refused |
| `anon` | refused | refused |

This now matches step 2's policy (`md`, `accountant` or the requester). The requester can read their own request (`payment_requests_select`), and the site lock (`payment_requests_assigned_site`, restrictive) still applies inside the check. So a site-locked user can only upload to their own requests at their own site.

## Compatibility

- **Nobody loses access.** The new check is a superset of the old one.
- **Who gains:** the requester of a request, whatever their role. Those are exactly the people the app already shows the upload button to (`isInitiator && closureMechanism === 'receipt'`); `md` and `accountant` see it anyway.
- **Unchanged:**
  - reading files: `payment_request_attachments_storage_select` already allows the requester;
  - the receipt row (step 2);
  - deleting: no delete policy for requesters, and storage deletes go through the Storage API;
  - bucket limits: private, no size or type limit set;
  - the app code.
- **Accepted as it was:** step 1 doesn't check the request's status, and neither does step 2. A requester can add a receipt at any status, as before for the listed roles. Tightening that is out of scope.
- **Postgres can alter this policy:** although `storage.objects` is owned by `supabase_storage_admin`, `ALTER POLICY` as `postgres` was tried inside a rolled-back block on 23 Dec and succeeded.

## Tests (`docs/tasks/b32-receipt-upload.test.sql`)

There are two `DO` blocks, each run on its own as `postgres`:

- a **precheck** aborts unless both policies' stored expressions match the reviewed md5s (`5f5433d1…` storage, `cb859714…` table) and the test identities exist;
- the migration is applied verbatim inside the block;
- each case runs as the real role (`SET LOCAL ROLE authenticated` / `anon` with JWT claims), inserting a `storage.objects` row the way the Storage API does;
- every path ends in `raise exception` (`TEST_RESULTS` or `TEST_FAILED`), so it all rolls back.
- **Nothing outside the transaction:** no file is stored; `storage.objects` triggers fire only on update and delete; ids are `gen_random_uuid()`; `payment_request_attachments` has no triggers.

**Results, 23 Dec 2026** (run with the labels `s5…`, renamed `b32…` in the file; the logic is identical, and both blocks are re-run verbatim before applying):

| Case | Before | After | Expected |
| --- | --- | --- | --- |
| `assistant_production_manager`, own request (APC-PR-00189) | denied | **allowed** | denied → allowed |
| same user, a logistics manager's request | denied | denied | denied |
| same user, a folder that isn't a request | denied | denied | denied |
| `logistics_manager`, own request | allowed | allowed | allowed |
| `logistics_manager`, the APM's request | denied | denied | denied |
| `accountant`, the APM's request | allowed | allowed | allowed |
| `anon`, the APM's request | denied | denied | denied |
| After: the APM adds the receipt row and can see it | — | allowed; sees 1 | allowed |
| Block 2: apply, then undo; stored expression md5 | — | `5f5433d14f598915eb58b0f325d0decf` | equal to the original |

"Before: denied" for the APM's own request reproduces the reported error.

**Not tested:**
- **The Storage API itself.** The connector runs as `postgres` and inserts the row directly. The Storage API applies the same INSERT policy as the caller's role, which is what the cases do. The final check covers the real upload.

## Undo (`docs/tasks/b32-receipt-upload.undo.sql`)

- **What it is:** the exact previous WITH CHECK. Block 2 proves it restores the stored expression byte-for-byte.
- **It needs a separate MD go-ahead,** because it brings the fault back.
- **Files uploaded in between stay** where they are.

## Affected roles (AGENTS §5)

| Role | Tested before applying | Final check after applying (owner: the MD; real work only) |
| --- | --- | --- |
| `assistant_production_manager` (site-locked) | own request → allowed; others → denied | the Kado site manager uploads the receipts for APC-PR-00188 and 00189, on the same day the fix goes live |
| `accountant` | unchanged, allowed | the accountant's next upload in normal work |
| `logistics_manager` (the other roles in the old list) | unchanged | their next upload in normal work; Claude also checks, read-only, that new receipts keep arriving |
| `md` | unchanged, allowed | none needed |
| `ico` (1 request) | not separately tested; same rule as any requester | none: the ICO raises no requests in normal work; **the MD accepts this or names a check** |
| `anon` | denied | none |

After applying, Claude checks, read-only: the Postgres and API logs for 403 errors on the bucket, and that the two receipts arrive.

## Out of scope

- Blocking uploads by request status, or for categories that don't close by receipt.
- The 4-day evidence rule for payments into the requester's own account. Requests flagged while this fault blocked the upload are for the ICO to judge; Claude can list them on request.
- The Kado site manager's mobile-data access (Airtel/Vercel route, tracked on `NOW.md`).
- Any app change.

## Gates

1. ChatGPT red-list review of this spec, the test file and the undo → `VERDICT` on the spec commit.
2. The MD's go-ahead: "Let take option 2. Let fix it" (23 Dec), given after this exact fix was described to him. Claude applies after the verdict and tells the MD.
3. On the day: both test blocks re-run verbatim and pass; apply; re-read the policy (md5 `e38dab2490832cd9c43b76d87f119799`, as measured in the dry run).
4. A `db/b32-receipt-upload` PR: the migration file byte-identical to live, and a master plan section.
5. ChatGPT review → the MD merges.
6. The final checks above.

## Done when

- The live policy matches the "After" column.
- The Kado site manager has uploaded the APC-PR-00188 and 00189 receipts himself.
- The `db/` PR is merged, and `NOW.md` shows b32 done.
