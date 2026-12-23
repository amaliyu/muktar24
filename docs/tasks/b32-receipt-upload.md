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

Migration `b32_receipt_upload_requester`. Only the WITH CHECK of one existing policy changes. The policy keeps its name, command (INSERT), mode (permissive) and role (`authenticated`); no table, row, grant or function changes.

```sql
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
```

**The requester branch requires an active profile.** Both old branches went through `has_any_role`, which requires `user_profiles.is_active`. A bare ownership check would newly let an *inactive* former requester with a still-valid session upload files; there are 73 requests owned by inactive profiles (ChatGPT review at `ed3930c`). The join keeps that boundary. `user_profiles_select` lets a user read their own profile row, so the join works for the requester.

**Before → after**, for an INSERT into the bucket:

| Who | Before | After |
| --- | --- | --- |
| `md`, `accountant`, including holders of an active grant (any request folder) | allowed | allowed (unchanged) |
| **Active** requester holding `production_manager`, `logistics_manager`, `bdm` or `hr_officer`, own request at a site they can see | allowed | allowed (unchanged) |
| **Active requester in any other role, own request at a site they can see** (e.g. `assistant_production_manager`; the ICO once its grants end) | **refused** | **allowed** |
| Inactive requester, own request | refused | refused |
| Site-locked requester, own request at another site (85 live: the logistics manager's) | refused | refused (the site lock hides the request) |
| Anyone else on someone else's request, or a folder that isn't a request | refused | refused |
| `anon` | refused | refused |

## Compatibility

- **Nobody loses access.** For active users, the new check is a superset of the old one, and inactive users were refused before and still are.
- **Who gains:** an active requester of a request, whatever their role. Those are exactly the people the app already shows the upload button to (`isInitiator && closureMechanism === 'receipt'`); `md` and `accountant` see it anyway.
- **Unchanged:**
  - reading files: `payment_request_attachments_storage_select` already allows the requester;
  - the receipt row (step 2);
  - deleting: no delete policy for requesters, and storage deletes go through the Storage API;
  - bucket limits: private, no size or type limit set;
  - the app code.
- **Accepted as it was:** step 1 doesn't check the request's status, and neither does step 2. A requester can add a receipt at any status, as before for the listed roles. Tightening that is out of scope.
- **Postgres can alter this policy:** although `storage.objects` is owned by `supabase_storage_admin`, `ALTER POLICY` as `postgres` was tried inside a rolled-back block on 23 Dec and succeeded.
- **Observed, not changed by b32:** the ICO currently holds active `accountant` (to 31 Dec 2026) and `hr_officer` (to 11 Feb 2027) grants. So today the ICO can already upload to any request, and is unaffected by b32 until those grants end. `check_role_conflict` treats ICO + accountant as a separation-of-duties conflict (advisory). That is for the MD, outside this task.

## Tests (`docs/tasks/b32-receipt-upload.test.sql`)

There are two `DO` blocks, each run on its own as `postgres`.

- **A precheck aborts** unless every rule the proof depends on matches the reviewed baseline:
  - the storage INSERT rule (expression md5 `5f5433d1…`, command INSERT, permissive, role `authenticated`), and it must be the only INSERT/ALL rule for this bucket;
  - the storage SELECT rule (`febc446c…`);
  - the receipt-row INSERT (`cb859714…`) and SELECT (`202270a8…`) rules;
  - `payment_requests_select` (`7d9a64ac…`, permissive) and `payment_requests_assigned_site` (`c3fb15c2…`, restrictive);
  - `user_profiles_select` (`99bc497b…`);
  - the bodies of `has_any_role` (`9e495c2c…`) and `my_assigned_site` (`88770777…`);
  - every test identity must exist.
- **The migration is applied verbatim** inside the block.
- **Each case runs as the real role** (`SET LOCAL ROLE authenticated` / `anon` with JWT claims), inserting a `storage.objects` row as the Storage API does.
- **Roles with no active holder** (`production_manager`, `bdm`, `hr_officer`) are tested as a temporary grant on the APM. The ICO is tested **as live today** (with its grants) and **with its grants suspended** for the case, which isolates its primary role. Grants are added or suspended per case and restored.
- **A result other than the expected one is a failure.** After the change, the APM must see **exactly one** own uploaded file and **exactly one** receipt row (tagged with a unique value), and the stored rule's md5 must equal the reviewed `6598120234b0856308b8ce90ccf0a3bb`. Block 2 compares with `IS DISTINCT FROM`.
- **Every path ends in `raise exception`** (`TEST_RESULTS` or `TEST_FAILED`), so it all rolls back.
- **Nothing outside the transaction:** no file is stored; `storage.objects` triggers fire only on update and delete; `user_role_grants` and `payment_request_attachments` have `gen_random_uuid()` ids and no triggers.

**Results, 23 Dec 2026** (the file's exact text; both blocks are re-run verbatim before applying):

| Case | Before | After |
| --- | --- | --- |
| **APM, own request (APC-PR-00189)** | denied | **allowed** |
| **ICO with grants suspended, own request** | denied | **allowed** |
| APM, the logistics manager's request | denied | denied |
| APM, a folder that isn't a request | denied | denied |
| ICO with grants suspended, the APM's request | denied | denied |
| logistics manager, the APM's request | denied | denied |
| logistics manager, own request at another site | denied | denied |
| inactive requester, own request | denied | denied |
| `anon`, the APM's request | denied | denied |
| MD, the APM's request | allowed | allowed |
| accountant, the APM's request | allowed | allowed |
| logistics manager, own request at own site | allowed | allowed |
| ICO as live (accountant/HR grants), own request | allowed | allowed |
| ICO as live (accountant/HR grants), the APM's request | allowed | allowed |
| APM + temporary `production_manager` grant, own request | allowed | allowed |
| APM + temporary `bdm` grant, own request | allowed | allowed |
| APM + temporary `hr_officer` grant, own request | allowed | allowed |
| After: APM sees own file / adds receipt row / sees own row | — | 1 / allowed / 1 |
| After: stored rule md5 | — | `6598120234b0856308b8ce90ccf0a3bb` (as reviewed) |
| Block 2: apply, then undo; stored rule md5 | — | `5f5433d14f598915eb58b0f325d0decf` (the original) |

"Before: denied" for the APM's own request reproduces the reported error.

**Not tested:**
- **The Storage API itself.** The connector runs as `postgres` and inserts the row directly. The Storage API applies the same INSERT policy as the caller's role, which is what the cases do.
- **Signed-URL viewing through the API.** The final check covers both.

## Undo (`docs/tasks/b32-receipt-upload.undo.sql`)

- **What it is:** the exact previous WITH CHECK. Block 2 proves it restores the stored expression byte-for-byte.
- **It needs a separate MD go-ahead,** because it brings the fault back.
- **Files uploaded in between stay** where they are.

## Affected roles (AGENTS §5)

Each role in the old list, and each newly eligible one:

| Role | Live holders | Tested before applying | Final check after applying (owner: the MD; real work only) |
| --- | --- | --- | --- |
| `assistant_production_manager` (site-locked; newly eligible) | 1 primary, 1 grant | own request → allowed; others → denied | **the Kado site manager uploads the receipts for APC-PR-00188 and 00189 the day the fix goes live** |
| `ico` (newly eligible once its grants end) | 1 | with and without grants (above) | **none available**: the ICO raises almost no requests (1 ever), and today's grants mask the change; **needs the MD's written acceptance in the PR** |
| `accountant` | 1 primary, 1 grant | unchanged, allowed | the accountant's next upload in normal work, within 2 working days |
| `logistics_manager` | 1 | own (own site) allowed; own (other site) denied; others denied — unchanged | the logistics manager's next upload in normal work, within 2 working days |
| `md` | 1 | unchanged, allowed | **none planned**: the MD rarely uploads; **needs the MD's written acceptance in the PR** |
| `production_manager`, `bdm` | no active holder | temporary-grant cases, unchanged | none: no one holds the role. Covered by the tests; listed for the MD's written acceptance |
| `hr_officer` | 1 grant (the ICO) | temporary-grant case, unchanged | as for `ico` |
| site-locked `staff` and any other role allowed to raise requests | no active requester today | same branch as the APM (role-independent) | none until such a request exists; listed for the MD's written acceptance |
| inactive users | 11 profiles, 73 requests | denied before and after | none |
| `anon` | — | denied | none |

After applying, Claude checks, read-only, the same day and 2 working days later:
- Postgres and API logs for refused writes (403) on this bucket;
- new receipts by uploader role;
- that the two Kado receipts arrive.

## Out of scope (follow-ups, not fixed here)

- **The receipt-row INSERT and SELECT rules, and `payment_requests_select`,** check ownership without checking that the profile is active. An inactive requester with a still-valid session could add a receipt row or read their requests. This already exists; it is not widened by b32 and is recorded for a separate task.
- **A file can be uploaded but not linked** if step 2 fails. This is existing behaviour.
- **Blocking uploads by request status,** or for categories that don't close by receipt.
- **The 4-day evidence rule** for payments into the requester's own account. Requests flagged while this fault blocked the upload are for the ICO to judge; Claude can list them on request.
- **The ICO's accountant grant** (separation of duties) is the MD's decision.
- **The Kado site manager's mobile-data access** (Airtel/Vercel route, tracked on `NOW.md`).
- **Any app change.**

## Gates

1. ChatGPT red-list review of this spec, the test file and the undo → `VERDICT` on the spec commit.
2. The MD's go-ahead: "Let take option 2. Let fix it" (23 Dec), given after this exact fix was described to him. Claude applies after the verdict and tells the MD.
3. On the day: both test blocks re-run verbatim and pass; apply; re-read the policy (md5 must be `6598120234b0856308b8ce90ccf0a3bb`).
4. A `db/b32-receipt-upload` PR: the migration file byte-identical to live, and a master plan section.
5. ChatGPT review → the MD merges.
6. The final checks above, with the MD's written acceptance in the PR for the rows marked as needing it.

## Done when

- The live policy matches the "After" column.
- The Kado site manager has uploaded the APC-PR-00188 and 00189 receipts himself.
- The `db/` PR is merged, and `NOW.md` shows b32 done.
