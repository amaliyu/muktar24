# b33 — Life Camp payment requests: record the paid non-labour requests from the bank trace

**Path:** red list (AGENTS.md §5: bulk correction of financial records; expense posting on disbursement)  
**Writer:** Claude (database) · **Reviewer / second review:** ChatGPT, before the change is applied  
**Branch:** `task/b33-lifecamp-pr-correction` · no app (Codex) work  
**Version 5 (29 Dec 2026)**, after ChatGPT's review of v3 at `3affb53` and ChatGPT's advice on the refused pushes. v4 was never pushed; this version includes its changes.

**Files, in the order they run:**
1. `b33-lifecamp-pr-correction.pins.sql`: migration A, `ops_change_pins_b33`. It creates the private `ops.change_pins` table and captures b33's pins (draft until applied).
2. `b33-lifecamp-pr-correction.pins-check.sql`: a read-only check. Before capture it computes the pins from live tables; after capture it reads the stored ones. Both must give the seal below.
3. `b33-lifecamp-pr-correction.sql`: migration B, `b33_lifecamp_pr_backfill` (draft until applied).
4. `b33-lifecamp-pr-correction.undo.sql`: the undo.
5. `b33-lifecamp-pr-correction.test.sql`: one rolled-back block, generated from files 1, 3 and 4.

**No live record ids are in any of these files.** The only ids are fixed reference ids: the two site ids, the three category ids and the source bank account. The records b33 touches are identified by reference (APC-PR-…) and criteria. Their exact ids are captured into `ops.change_pins`.

**Seal of b33's reviewed pins:** `a21dec3b51c41de8dcd60eb67dd9e76c`. This is the md5 of `string_agg(concat_ws('|', kind, ref, pinned_id, detail::text), ',' order by kind, ref, pinned_id)` over the 46 reviewed pins: 14 requests, 30 reminders and 2 expenses. It was computed read-only from live tables on 29 Dec; reminder recipients are 12 MD, 12 accountant and 6 ICO. Migration B and the undo both abort unless the stored pins give exactly this seal.

**Hashes.** The test file loads the three bodies unchanged as `pg_temp` functions. Each body is the text between the `do $…$` line and its closing line, without the trailing newline. Its md5:
- pins capture body (`$b33p$`): `9dc1f03d6008e8d540572c01ce894720`;
- migration body (`$b33$`): `2cb9169c0b9a973cfffcb84bdf20c3d1`;
- undo body (`$b33u$`): `3e75e105cea08aa78f2705af04175224`.

Whole-file md5:
- `.pins.sql`: `7edfa7e593228a17e47ce493b8c8296d`;
- `.pins-check.sql`: `f261cfa21ef20556b0b128a172771857`;
- `.sql`: `e835f769408b00452bbb81a6fbd72d7d`;
- `.undo.sql`: `e2f89f59eac8c15139a6e3e69d673f7b`.

After applying, each `db/` record file is checked byte-for-byte against its live `statements[1]`, a separate check.

## What changed since v3 (ChatGPT findings at 3affb53, and the push refusals)

| Finding | v5 |
| --- | --- |
| Pushes refused (29 Dec) | v4 listed 30 notification ids, audit and expense ids, and per-request fingerprints, and its pushes were refused as sensitive information. ChatGPT diagnosed the live ids as the cause. **MD, 29 Dec ("Yes"): hold them in a restricted database snapshot, made reusable, and send the table and b33 for one review.** `ops.change_pins` is private: the schema and table grant nothing to `public`, `anon` or `authenticated`, RLS is on, and the schema is not exposed to the API. Tested: no schema usage for `anon` or `authenticated`, and no table select for `anon`, `authenticated` or `service_role`. Migration A captures the pins by criteria, checks each against the reviewed state, and aborts on any difference. The repo holds only the seal. Migration B checks the seal, the counts (14/30/2) and that no `created` pins exist. It locks `ops.change_pins`, and records the 12 expenses it creates as `created` pins, which the undo deletes by id. A tampered pin aborts the change (tested). |
| E. Undo could remove a cost that later work depends on | The undo takes `SHARE` locks on every table that can link to these requests or their expenses (receipts, bank transactions and match audit, rosters, material receipts, vehicle maintenance and fuel, external haulage, stock movements, evidence reminders), so no new link can appear while it runs. It aborts if any link exists. It locks the 12 expenses `FOR UPDATE` and checks every column against what the posting trigger wrote: `updated_at` null, notes, approval fields, roster/payroll/loading links null. Original categories are restored by literal id, never by name. It deletes only the 12 `created` pins' expenses, by id. Tested: a receipt, roster link, bank match (a synthetic bank line), expense edit or 00199 edit each blocks the undo. |
| D. Undo could email obsolete prompts; read prompts stay in the bell | The undo **never sets a notice back to unread** (MD, 29 Dec: no email to the accountant). The reminders b33 marks read stay read. Tested: after the change, and after change plus undo, none of the 14 requests appears in the next daily summary for the MD, ICO or accountant. Before, 5 appeared in the accountant's. If the MD switches the DOXIX login off first, the change creates no accountant notice at all (tested). Read notices still show in a person's bell list, which is a general app display matter (follow-up). |
| C. Exact approved records and the accounting period | Each of the 14 is pinned to its reviewed identity: md5 of id, reference, purpose, requester, creation time, amount, method and site. Payee and bank details are left out of the hash on purpose (AGENTS §3). They can't change unnoticed: app users can update a request only in `draft` (its owner) or `queried` (owner or MD), so a payee edit needs a recall, which adds an audit row. Each is also pinned to its approval history: the audit count (2 for the 12, 1 for 00199 and 00167) and the id of the latest audit row, which for the 12 ends in `md_approved`. A recall, edit or reapproval aborts the change. The 30 reminders are pinned with their title, type and recipient's role; any other unread action notice on the 12 aborts it (tested). 00199's and 00167's expenses are pinned too. `ndc_periods` is locked `ACCESS EXCLUSIVE` first, in both the change and the undo, so a concurrent `compute_ndc_period` (whose first read is `ndc_periods`) waits and then sees the result. The temp-table drops are `pg_temp`-qualified. |
| B. Diesel shown as owed by Bilaad | **MD decision, 29 Dec:** the five diesel payments APCL made at Life Camp come off Bilaad's diesel fund: 00169, 00181, 00183, 00202 and the already-paid 00167 (₦345,500 in all). This keeps the 23 Dec rule that the diesel APCL bought stays an SPV cost until the U.K AND CO deal is explained. The fund screen then shows no diesel spent for Bilaad (tested), so no false debt appears. |
| F. Board and records | The left-as-is requests are on `NOW.md`. The other-operating count is refreshed. 00199's evidence and site-lock effect are recorded. The retrospective-entry facts are below. |
| Tests | One block: S0, the pins capture with the seal and access checks; then 15 scenarios: the change; change then undo; the ordinary path; six change guards (including a tampered pin); five undo guards; accountant switched off. ChatGPT asked for synthetic fixtures. The bank match now uses a synthetic bank line. A synthetic accountant isn't possible: `user_profiles.id` references `auth.users`, and there is no isolated database (branching replays migrations, which AGENTS §3 forbids). So S6 still switches the real accountant login off inside a rolled-back subtransaction. A delayed undo (separate transactions) can't be run in one rolled-back transaction; see "Not verified". |

## Goal (MD's words)

"Let clean up bilaad bali grove records and spv ledger and account … trace and confirm each expense made to life camp." The bank trace for Life Camp is complete to 23 Dec 2026 (Life Camp cost-trace sheet; register `docs/registers/bali-grove-bilaad.md` §8). Most Life Camp payment requests still show approved, not paid. MD, 23 Dec: correct them through a spec.

## Scope

1. Mark 12 **non-labour** Life Camp requests paid (`disbursed`), with source account and bank date. Each posts its expense once, through the existing trigger, dated with the bank date.
2. Set categories as the MD decided (25 Dec). Take all 12 off Bilaad's funds, as the MD decided (29 Dec).
3. Take the already-paid diesel request APC-PR-00167 (₦57,900) off Bilaad's diesel fund (MD, 29 Dec).
4. Mark the 30 obsolete reminders on the 12 as read (MD, 29 Dec).
5. Move APC-PR-00199 (₦88,000 engine oil, already disbursed) from Life Camp to Kado (MD, 23 Dec).

Before these, migration A creates the private, reusable `ops.change_pins` table and captures b33's pins.

No trigger, function or policy changes on app tables. The only new objects are schema `ops` and table `ops.change_pins`. Neither grants anything to any app role. **No deletes in the change itself.** The undo deletes the 12 expenses it reverses, and runs only with the MD's specific DELETE approval.

## Labour: not in b33 (b34, red list)

The app already has the mechanism (master plan §13, b28). `record_wages_paid_outside` links roster days to a disbursed request, and `sync_expense_from_roster` then removes the roster expense, so the request carries the cost. Life Camp's labour can't be linked yet:
- 17 and 18 Nov: the rosters are ₦66,000 each; the payments (00166/00165) are ₦44,500 each;
- 7 Dec ₦198,000 and 10 Dec ₦132,000 have no request;
- 00195 and 00205 each cover 3 days that aren't named.

Kayode has been asked which days these cover (MD's email draft, 29 Dec). The six labour requests (00164, 00165, 00166, 00168, 00195, 00205) and the two expenses already posted by 00165/00166 stay **exactly as they are**. b34 will reconcile and link them.

## The 12 requests

All at LIFECAMP-BIL. Source account: "Abuja Precast Concrete Ltd – Amantelcom Ventures" (Moniepoint), `c93f16c4-d13b-4984-a13f-f8ada3751d24`, active. Bank amount = request amount + ₦20 transfer fee; the request amount is not changed.

Category ids: Machine Maintenance `1a8b39ac…5c76`, Production Fuel `8258bb37…7c75`, Raw Materials `239e1fdd…a89a` (full ids in the SQL).

| Request | Amount | Category: now → set | Client fund: now → set | Bank date |
| --- | --- | --- | --- | --- |
| APC-PR-00161 plumbing and transport (watering blocks) | 9,500 | none → Machine Maintenance (interim) | operating → none | 21 Nov |
| APC-PR-00169 diesel 30 L, generator | 57,900 | Raw Materials → Production Fuel | diesel → none | 19 Nov |
| APC-PR-00177 2 contactors, 4 m hose | 42,000 | none → Machine Maintenance | operating → none | 2 Dec |
| APC-PR-00178 water tank, plate, gasket, belt, welding | 50,800 | none → Machine Maintenance | operating → none | 1 Dec |
| APC-PR-00179 2 shovels | 13,500 | none → Machine Maintenance (interim) | operating → none | 1 Dec |
| APC-PR-00181 diesel 30 L | 56,700 | Production Fuel | diesel → none | 2 Dec |
| APC-PR-00183 diesel 60 L | 113,400 | Production Fuel | diesel → none | 6 Dec |
| APC-PR-00197 cutting disc, filing machine hire | 5,000 | Machine Maintenance | none | 15 Dec |
| APC-PR-00198 5 L diesel for fixing mould | 9,450 | Machine Maintenance | none | 15 Dec |
| APC-PR-00201 mould repair | 40,000 | Machine Maintenance | none | 15 Dec |
| APC-PR-00202 diesel 30 L | 59,600 | Production Fuel | diesel → none | 16 Dec |
| APC-PR-00203 Lexus fuel, mould to Dei-Dei | 30,000 | Machine Maintenance (mould logistics, MD) | none | 16 Dec |
| **Total** | **487,850** | Production Fuel 4 rows ₦287,600; Machine Maintenance 8 rows ₦200,250 | | |

Plus **APC-PR-00167** (diesel, ₦57,900, disbursed 16 Nov, uncategorised): fund diesel → none. Its status, date, amount and expense are unchanged.

**MD decisions:**
- **Categories (25 Dec):**
  - production diesel is Production Fuel; Raw Materials is for cement, dust and 3/8";
  - contactors, the generator diesel tank, plate, gasket and welding are Machine Maintenance;
  - plumbing and shovels go under Machine Maintenance until a "Production tools & consumables" heading exists.
- **Funds (29 Dec):**
  - "Bilaad's costs are restricted to the addendum … Any other running cost … is the SPV's", so the four tools and repairs items come off the operating fund;
  - the diesel APCL paid comes off the diesel fund ("Yes", 29 Dec), keeping the 23 Dec rule that it stays an SPV cost until the U.K AND CO deal is explained.

**Effect on Life Camp's disbursed spending by fund (scenario S1):**

| Fund | Before | After |
| --- | --- | --- |
| diesel | ₦57,900 | ₦0 |
| untagged | ₦88,000 | ₦545,750 |
| operating | ₦117,500 | ₦117,500 (unchanged) |

Untagged moves because 00199 leaves (−₦88,000), and the 12 (+₦487,850) and 00167 (+₦57,900) join.

**SPV:** Machine Maintenance and Production Fuel are deductible in Term Sheet V2, whatever the fund label. But Life Camp has **no `site_pool_terms` row** and no `ndc_periods`, so these costs count in the SPV only once Life Camp's terms are assigned. That is a separate SPV setup task (terms, monthly reserve, depreciation; MD, 29 Dec). Kado has terms and no NDC months.

**Retrospective entry (stated, not guessed):**
- All 12 bank dates fall before the request's in-app MD approval. Two also fall before the request was created in the app (Lagos dates). These payments were approved on WhatsApp and entered in the app afterwards (master plan §13, payment requests in WhatsApp groups).
- Each of the 12 has different ICO and MD approvers in the app.
- `execution_channel` is null on all 101 disbursed requests, so b33 leaves it null too.
- The evidence for the payment is the MD's bank trace, not the app approval.

**APC-PR-00199 after the move:**
- Its Life Camp requester is site-locked, so under `payment_requests_assigned_site` they no longer see it. That keeps site isolation and is intended.
- It has no attachment and is not paid to the requester, so no evidence is due.
- If a receipt is wanted later, the Kado site manager or the MD uploads it.
- Its one old unread Life Camp "check" notice is left as is: it is outside the 14-day summary window, so it sends no email.

## Database contract (verified live, 29 Dec)

**Columns** (checked with `pg_attribute`):
- `payment_requests` has **no** `updated_at`, so identity is pinned by md5 and audit history;
- `expenses.updated_at` has **no default**, so it is null on insert;
- `expenses.created_at`, `notifications.created_at` and `payment_request_audit.created_at` default to `now()`;
- every id is `gen_random_uuid()`;
- `expenses.payment_request_id` is unique.

**Links to requests and expenses** (none has a foreign key, hence the locks):
- `receipts.expense_id`;
- `bank_transactions.matched_to_id` and `bank_transaction_match_audit.matched_to_id`;
- `daily_roster.payment_request_id`;
- `material_receipts`, `vehicle_maintenance`, `vehicle_fuel_log`, `external_haulage_log`, `stock_movements` and `pr_evidence_reminders`, each through `payment_request_id`;
- `payment_request_attachments`. Attachments are allowed: the undo neither needs nor removes them.

None exists on the 12 today. Nothing on `payment_requests` has a web or mail side effect.

**Triggers fired** (bodies read live):
- `payment_request_guard`;
- `create_expense_on_disbursement`, which dates the expense `coalesce(transaction_date, current_date)`;
- `fn_notify_payment_request`:
  - `funded` → accountant 'Payment request ready to disburse', one per active primary accountant;
  - `disbursed` → requester notice of type `approved`;
  - `md_approved` (undo only) → accountant 'ready to fund' plus requester info;
- `fn_payment_request_default_client_fund`, which keeps an explicit change;
- `fn_pr_close_when_delivered`: no stock-in, so nothing closes;
- `fn_pr_own_account`: not paid to the requester;
- `fn_resync_pr_expense_site`;
- the site-lock triggers, which skip when `auth.uid()` is null.

**Notifications:**
- `fn_notifications_guard_update` lets only `read_at` change;
- `fn_notification_email_alert` queues `email_alert_pending` for `action_required`;
- `run_alert_emails` drops pending rows whose notice is read before sending;
- `fn_summary_waiting` picks unread actions under 14 days old for the daily summary.

**Sites:** Kado is `full_supply`; Life Camp is `service_fee`.

**Not repeated from `advance_payment_request`:** the `order_items.cost_basis` step. All 12 have a null `order_item_id`, which is asserted.

## Migration A `ops_change_pins_b33` (`.pins.sql`, one transaction)

1. **Create** schema `ops` and table `ops.change_pins`:
   - columns `change_id`, `stage` (`reviewed` or `created`), `kind`, `ref`, `pinned_id`, `detail` (jsonb) and `captured_at`;
   - primary key (`change_id`, `kind`, `pinned_id`);
   - all privileges revoked from `public`, `anon` and `authenticated` on both the schema and the table, and RLS on with no policies. So only `postgres` (and superusers) can read it.
   - It is reusable: later corrections add rows under their own `change_id`.
2. **Capture b33's pins**, under `FOR UPDATE` on the 14 requests. Any difference aborts:
   - no b33 pins yet;
   - 14 `request` pins: id, audit count, latest audit id and status, and the identity md5 (no payee or bank details). The 12 must be in the reviewed state (as in the precondition below) with 2 audit rows, the latest `md_approved`. 00199 and 00167 must be disbursed as listed, each with 1 audit row;
   - 30 `reminder` pins: the unread `action_required` notices on the 12 with the three reminder titles, each with title, type and recipient's role. The split must be 12 / 12 / 6;
   - 2 `expense` pins: the one expense each of 00199 and 00167, with amount, date, site and category;
   - 46 pins in all.
3. **Then, read-only:** the stored pins must give the seal `a21dec3b51c41de8dcd60eb67dd9e76c` (`.pins-check.sql`, last query). If not, stop: the live records changed after review, and b33 must be re-reviewed.

## Migration B `b33_lifecamp_pr_backfill` (`.sql`, one transaction)

0. **Lock** `ndc_periods` in `ACCESS EXCLUSIVE` mode and `ops.change_pins` in `SHARE ROW EXCLUSIVE` mode.
1. **Pins:**
   - the stored reviewed pins give the seal;
   - they are exactly 14 requests, 30 reminders and 2 expenses;
   - no `created` pins exist, so a repeat run aborts.
2. **Preconditions,** under `FOR UPDATE` on the pinned requests and reminders. Any drift aborts.
   - The request table is 12 rows, ₦487,850.
   - No audit row on the 14 mentions b33.
   - The three category ids still carry their names and are active. The source account is active. Both sites exist.
   - Each of the 12 is the pinned record, and:
     - is at LIFECAMP-BIL, `md_approved`, with the table amount;
     - is `bank_transfer`, with a vendor or payee account present;
     - is not paid to the requester; `order_item_id`, bank, date and `evidence_due_on` are null;
     - has the "now" category id and fund;
     - matches its pinned identity md5;
     - has its pinned audit count (2), and its latest audit row is the pinned one.
   - Nothing is linked to the 12, in any table listed above, including any expense.
   - 00199 is the pinned record, matches its md5, has its 1 pinned audit row, and is disbursed ₦88,000 at Life Camp, Machine Maintenance, dated 14 Dec, fund null. Its one expense is the pinned one, with those values.
   - 00167 is the pinned record, matches its md5, has its 1 pinned audit row, and is disbursed ₦57,900 at Life Camp, uncategorised, dated 16 Nov, fund diesel. Its one expense is the pinned one.
   - No non-voided Nov or Dec 2026 `ndc_periods` row at either site.
   - All 30 pinned reminders still exist as reminders on the same request, with the pinned title, type and recipient's role. No other unread action notice exists on the 12.
   - The number of active accountants is read, not assumed.
3. **Fields:** category id, fund (set to none), bank account and bank date on the 12.
4. **Status, for each request:**
   - guard on, `md_approved → funded`, guard off, audit `mark_funded`;
   - guard on, `funded → disbursed`, guard off, audit `mark_disbursed`.
   - Actor name: `Backfill b33 (Claude, MD go-ahead)`. Reason: "Paid <bank date> from Moniepoint (Amantelcom); recorded from the Life Camp bank trace, b33".
5. **Created pins:** the 12 expenses the trigger just created are recorded as `created` / `expense_created` pins, with amount, date, category and request id. Exactly 12.
6. **Accountant notices created in this transaction** ('ready to disburse', related to the 12): marked read. There must be 12 × active accountants.
7. **Reminders:** the pinned ones still unread are marked read. None is deleted.
8. **00199** moves to Kado; its expense follows. Audit `site_correction`.
9. **00167** fund set to none. Audit `fund_correction`, reason "Diesel APCL paid stays an SPV cost until the U.K AND CO deal is explained (MD, 23 and 29 Dec 2026), b33".
10. **Postconditions:**
    - the 12 are disbursed with bank, date, site, category and no fund, ₦487,850;
    - exactly 12 new expenses (one each) at Life Camp, each with the request amount, the bank date and the new category, created now;
    - 00199 and its expense are at Kado, unchanged otherwise;
    - 00167 has no fund;
    - 26 audit rows;
    - nothing closed;
    - no unread action notice was created, and no pinned reminder is unread;
    - no pending email for an unread new notice, and nothing in `email_outbox`.

## Undo (`b33-lifecamp-pr-correction.undo.sql`)

Run only on the MD's instruction, with his **specific approval of the DELETE of the 12 expenses**.

1. **Lock:**
   - `ndc_periods` in `ACCESS EXCLUSIVE` mode;
   - `ops.change_pins` in `SHARE ROW EXCLUSIVE` mode;
   - the link tables in `SHARE` mode;
   - the pinned requests and the 12 created expenses `FOR UPDATE`.
2. **Pins:** the reviewed pins still give the seal, and there are exactly 12 `created` pins.
3. **Find b33's time** from its 26 audit rows, which must share one time.
4. **Abort if anything changed since b33:**
   - any of the 12 is not as b33 left it, including exactly 4 audit rows;
   - any audit row on the 14 is later than b33;
   - the expenses on the 12 are not exactly the 12 created pins, or any column differs from the posting trigger's values, including `updated_at` being non-null;
   - any link exists in the tables above;
   - an SPV month for Nov or Dec 2026 exists at either site;
   - 00199 (with its pinned expense) or 00167 is not as left;
   - the undo was already run.
5. **Delete the 12 expenses** by their pinned ids.
6. **Restore the 12:** with the guard on, back to `md_approved`, with null bank and date, the original category ids and the original funds. One `b33_undo` audit row each.
7. **Notices:**
   - notices the undo itself creates ('ready to fund', 'approved') are marked read;
   - b33's 12 "paid out" notices are marked read;
   - **no notice is set back to unread.**
8. **00199** goes back to Life Camp; **00167** goes back on the diesel fund. One audit row each.
9. **Audit:** b33's 26 rows are kept; 14 reversal rows are added. The pins are kept as the record.
10. **Postconditions:**
    - the before-state, except that notices stay read;
    - 14 reversal rows;
    - no unread notice was created;
    - nothing was emailed.

## Tests (`b33-lifecamp-pr-correction.test.sql`)

The test file is one DO block that ends with `raise exception 'TEST_RESULTS %'`. If `ops.change_pins` does not exist yet, the block first runs migration A's statements and capture inside itself; otherwise it uses the live pins. Each scenario then runs in its own subtransaction and is rolled back before the next. Nothing survives:
- the schema, table and pins are rolled back with the block;
- every id is a uuid, so no sequence moves;
- the web-request queue was 0 before and after;
- nothing reached `email_outbox`.

Run on 29 Dec as `postgres`, which bypasses RLS. Every result matched v4's run, apart from the abort wording that now names the pins.
- **First run:** S4e's result line hit a bug in the test code itself (`= any((subquery))` compared a uuid with a uuid array), so it was fixed in the file.
- **Second run, of the complete corrected file as committed:** S0 and all 15 scenarios gave the results below.
- **Afterwards, read-only:** no `ops` schema or table existed. Audit rows (454), expenses (732) and the outbox (322) were as before, and the requests were still `md_approved`.

**S0, the pins:** captured inside the block; 14 requests, 30 reminders, 2 expenses; **seal matches**; RLS on; no schema usage or select for `anon` or `authenticated`, and no select for `service_role`.

**S1, the change on its own:** every check inside the change passed.

| Check | Before | After |
| --- | --- | --- |
| Life Camp payment-request expenses | 6 rows ₦263,400 | **17 rows ₦663,250** |
| Life Camp roster expenses | 30 rows ₦1,836,000 | unchanged |
| Kado expenses | 38 rows ₦2,098,000 | 39 rows ₦2,186,000 |
| All expenses | 732 rows ₦33,833,033 | 744 rows ₦34,320,883 |
| Audit rows | 454 | 480 |
| New audit actions | — | `mark_funded` 12, `mark_disbursed` 12, `site_correction` 1, `fund_correction` 1 |
| Reminders unread | 30 | 0 |
| The 14 requests in the next daily summary | accountant 5, MD 0, ICO 0 | all 0 |

- The md5 of every earlier expense (except 00199's), every other request and every other notice was unchanged.
- Stock movements, `cost_basis`, the outbox and the web-request queue were unchanged.
- New notices: 12 accountant 'ready to disburse', read; 12 requester 'disbursed', unread.
- Pins after: the 46 reviewed, plus 12 `created` expense pins.

**S2, change then undo:** all of these came back true:
- the 14 requests (md5) were restored;
- other requests were unchanged;
- expense counts and totals were restored;
- earlier expenses were unchanged;
- earlier notices were unchanged.

Also:
- the 30 reminders stayed read (by design);
- the 48 notices created were all read;
- nothing was emailed;
- daily-summary mentions were 0 for all three roles;
- the funds were back as before (diesel ₦57,900, untagged ₦88,000, operating ₦117,500);
- 40 audit actions: `mark_funded` 12, `mark_disbursed` 12, `b33_undo` 12, `site_correction` 2, `fund_correction` 2;
- 00199 and its expense back at Life Camp, 00167 back on the diesel fund.

**S3, the ordinary path is unchanged:** as the MD (impersonated), `mark_funded` then `mark_disbursed` on 00161 dated the expense **29 Dec (today)**, created 1 accountant notice and queued 1 email alert.

**S4, the change's guards** (each stopped as expected):

| Case | Result |
| --- | --- |
| Run twice | "b33 has already been applied (created pins exist)" |
| One amount changed | "11 of 12 requests match the pinned identity, history and state" |
| An extra audit row (recall-like) | the same "11 of 12" abort |
| A new unread action notice on 00161 | "an unpinned unread action notice exists on one of the 12" |
| One pinned reminder already read | passes, 0 unread after; the earlier read time is kept |
| One pin's detail tampered | "the reviewed pins are missing or have changed since review" |

**S5, the undo's guards** (each blocked as expected):

| Change made after b33 | Undo result |
| --- | --- |
| Receipt linked to 00161's expense | "a receipt, bank match, roster, stock, vehicle, haulage or evidence record is now linked" |
| Life Camp roster linked to 00183 | the same |
| A synthetic bank line matched to 00161's expense | the same |
| 00161's expense notes edited | "the 12 expenses are not exactly as b33 created them" |
| 00199's expense amount changed | "APC-PR-00199 or its expense is not as b33 left it" |

**S6, accountant login switched off** (inside the rolled-back subtransaction): the change passes with 0 accountant notices, 0 pending alerts and 0 unread action notices created.

**Not verified:**
- **A delayed undo in a separate transaction**, with committed changes in between. One rolled-back block shares a single `now()`, so this can't be run here. The undo finds b33's rows by b33's audit time, and every intervening-change case was exercised inside the block.
- **The bank statements and trace sheet against the bank.** The dates come from the MD's trace.
- **Real per-role API and screen behaviour**, since the connector is `postgres`.
- **The production state at apply time.** Every precondition is re-checked then, and the seal check stops b33 if anything moved between review and capture.
- **Access to `ops.change_pins` through the API.** The schema is not in the API's exposed schemas and has no grants; tested only as catalog privileges.

## Affected roles

No change to any app role, RLS policy, grant or function on app tables. The new `ops` schema and `ops.change_pins` table grant nothing to `anon`, `authenticated` or `service_role`, so no app role or screen can see them. These screens show new statuses and costs:
- Payment Requests;
- Expenses;
- site cost views;
- the Bilaad client-fund statement, which will show no diesel spent and a lower untagged/operating mix.

**Final check:** after applying, the MD opens Life Camp's payment requests, the site cost view and the client-fund statement on production, for real work only. The task stays open on `NOW.md` until then.

## Left as they are (also on NOW.md)

| Request | Amount | Why |
| --- | --- | --- |
| Labour: 00164, 00165, 00166, 00168, 00195, 00205 | — | b34 (red list), after Kayode's answers |
| APC-PR-00187 diesel 60 L | 113,400 (funded) | no second ₦113,420 payment found; possible duplicate of 00183 |
| APC-PR-00163 solar security light | 85,000 | no bank match |
| APC-PR-00173 bolts and nuts | 3,500 | no bank match |
| APC-PR-00180 Lexus fuel 1 Dec | 30,000 | no bank match; APCL running cost (MD) |
| APC-PR-00200 Lexus fuel 15 Dec | 35,000 | no bank match yet; mould logistics if found (MD) |

## Follow-ups (each its own task)

- **b34:** Life Camp labour reconciliation and linking (red list).
- **"Production tools & consumables" heading,** added to Term Sheet V2's deductible list; then move 00161 and 00179 to it.
- **Default client-fund rule** to follow the MD's 29 Dec rule: only Addendum items on Bilaad's funds, and APCL-paid diesel left off until U.K AND CO is settled. Review the other operating-tagged requests too: 9 requests, ₦492,000 on 29 Dec (4 paid ₦117,500, 5 approved ₦374,500).
- **Life Camp SPV setup:** terms, monthly reserve, depreciation.
- **"Record a past payment" step** (MD only; bank date and account; no prompts) (MD, 29 Dec).
- **Bell display:** read action notices still show with "Action Required" and a View link. Consider dimming them or hiding read ones after a period.
- **`create_expense_on_disbursement`** is SECURITY DEFINER with no `search_path`. This is an AGENTS §7 gap, left for the search-path task.
- **MD action:** switch off the DOXIX CONSULTS login, so the app stops emailing them. Doing it before b33 is applied also means b33 creates no accountant notices.

## Out of scope / do not touch

- rosters and labour requests;
- the left-as-is requests;
- closing any request;
- other sites' requests, except moving 00199;
- the inter-site dust charge and the fee-on-delivery basis;
- app code.

## Gates

1. **ChatGPT second review** of v5: the pins table and capture, the seal, the spec, migration B, the undo and the test results (red list).
2. **MD go-ahead** for migration A, then migration B. Already decided by the MD:
   - categories (25 Dec);
   - funds, reminders, diesel and the pins design (29 Dec).

   The undo's DELETE needs its own approval, and only if the undo is ever run.
3. **Claude**, in this order:
   1. re-runs the test block;
   2. applies migration A unchanged;
   3. runs the read-only seal check on the stored pins. If it does not give the seal, stops and reports;
   4. re-runs the test block (now on the live pins);
   5. applies migration B unchanged;
   6. records both in a `db/` PR: byte-identical to live (md5), with a dated master plan section.
4. **ChatGPT second review** of the record PR.
5. **Read-only production check:**
   - statuses, expense totals, fund totals, notice states;
   - `email_outbox` and the next daily summary.

   Then the MD's final check.

## Done when

- The 12 are `disbursed` with bank, date, categories and no fund, as in the table.
- Life Camp has 12 new expenses totalling ₦487,850 on the bank dates.
- 00167 is off the diesel fund.
- 00199 and its expense are at Kado.
- The 30 pinned reminders are read, and the 12 created expenses are pinned.
- No email or "please pay" action went out.
- The `db/` record PR is merged and the MD's final check is done.
- The left-as-is list stays on `NOW.md` until b34 and the MD's decisions.
