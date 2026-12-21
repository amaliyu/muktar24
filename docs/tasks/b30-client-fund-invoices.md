# b30 — Invoices for client-funded costs (Bilaad requisitions)

**Path:** red list (how money is recognised or posted; AGENTS.md §5)  
**Writer:** Claude (spec, database) · **App code:** Codex on `codex/b30` · **Reviewer:** Claude · **Second review (red list):** ChatGPT, on this spec before any database change and on the `db/` and `codex/` PRs  
**Branch:** `task/b30` → implementation on `codex/b30` · **Spec commit:** stated in the review request  
**Status:** DRAFT for ChatGPT's second review. **No MD go-ahead yet. Nothing applied.**

## Goal (MD's words)

21 Dec 2026: Bilaad asked for an invoice for the delivery expenses APCL requested on 17 Dec (₦744,042.02, approved by Bilaad's Procurement Manager by email on 18 Dec). The MD: **"Generate from our app."** He also said ChatGPT must be kept in the loop on the current development roles before anything is done.

Under the Addendum No. 2 BOQ, Bilaad pays for running costs: site operating costs (labour included), production diesel, and delivery costs (delivery diesel, loading/offloading at ₦10 per block, driver at ₦150,000 a month). APCL asks for this money with a requisition, Bilaad approves it, APCL invoices it and Bilaad pays. The app records requisitions and has a client funds ledger, but it cannot issue an invoice for this money.

## Why the existing invoice screen can't be used (live, 21 Dec 2026)

- `invoices` belong to an `orders` row (customer, marketer) and `invoice_items` are `block_type × quantity × unit_price`. It is the block-sales path, with VAT and delivery-cost options. There is no Bilaad customer.
- Putting ₦744,042.02 there would make a cost reimbursement look like block-sales billing. Revenue counts at delivery (`v_delivered_revenue`, MD 29 Oct 2026), so it might not reach revenue directly. But it would sit in sales invoices, receivables and customer statements, and that is wrong.
- `client_fund_entries.fund` allows only `operating | diesel`. There is no **delivery** fund, so the ₦744,042.02 can't be recorded as asked, approved or received.
- REQ-LIFECAMP-BIL-001 is still `sent` in `client_requisitions`. The ledger holds only the two "asked" lines (₦725,909.44 operating, ₦658,000 diesel). Bilaad's approval and payment of ₦1,383,909.44 (MD, 17 Dec) are not recorded.

## Proposed design (for review; MD decisions marked)

### Database (Claude writes; a tracked migration and a `db/` PR)

1. **Delivery fund.** Add `delivery` to `client_fund_entries.fund` and to `payment_requests.client_fund`. Make `client_fund_summary` and `client_fund_statement` return it.
   - **D1 (MD):** the default-fund rule (`20261125205413`) sends diesel/fuel to `diesel`. Truck diesel for client-site deliveries and loading/offloading pay should go to `delivery` instead. Proposed rule: a payment request at a service-fee site whose category or purpose is truck/vehicle diesel, or loading/offloading → `delivery`. Claude lists the live categories in the review before writing the rule.
2. **Client fund invoices.** A new table `client_fund_invoices`:
   - columns: id, site_id, requisition_id (nullable), invoice_number (unique), issue_date, client_name, attention, status `draft | issued | paid | cancelled`, total, bank_account_id (TAJ revenue by default), note, created/issued/cancelled by and at, cancel reason;
   - lines in `client_fund_invoice_lines`: fund, description, basis text, amount.
   - **No posting of its own.** Issuing an invoice writes nothing to `income_records`, `v_delivered_revenue`, `invoices`, receivables or customer statements. It is a request for client money already tracked in the client funds ledger.
   - **Link to the ledger:** issuing requires the matching "approved" amount per fund on that requisition. **D2 (MD):** either (a) the invoice may not exceed what is recorded as approved per fund, or (b) issuing records the "approved" line itself, from the client's approval reference. Recommendation: (a). Approval stays a separate, evidenced step (`record_client_fund`, kind `approved`, with the client's email as reference).
   - **Payment:** when the money arrives, the accountant or MD records `received` through `record_client_fund` with the invoice number as reference. An invoice is `paid` when its fund lines are covered by "received" entries that cite it. Part payments stay `issued`, showing the balance.
3. **RPCs** (`p_` parameters; SECURITY DEFINER with `set search_path = public, pg_temp`; role check inside; `revoke … from public, anon`; `grant … to authenticated`):
   - `create_client_fund_invoice(p_site_id, p_requisition_id, p_lines jsonb, p_attention, p_note)`: MD or accountant, service-fee sites only, draft.
   - `issue_client_fund_invoice(p_id)`: MD or accountant. Gives the number, locks the lines, checks D2.
   - `cancel_client_fund_invoice(p_id, p_reason)`: **MD only** (`get_user_role() = 'md'`). Blocked once any "received" entry cites the invoice.
   - read: `client_fund_invoices_for_site(p_site_id)` for MD, accountant, ICO and board, plus the site's assigned users read-only (the same visibility as the client funds ledger).
   - Guard trigger: issued, paid and cancelled rows are not editable; lines lock at issue.
4. **Numbering. D3 (MD):** invoices already went to Bilaad from outside the app (APC-BG-OPS-2026-001, signed 23 Nov; the diesel invoice number is not known to Claude). Proposed: one series per client site and year, prefix from `site_contracts.client_short_name`: `APC-BG-2026-NNN`, starting after the highest number already sent. Or per-fund prefixes (`OPS`, `DSL`, `DEL`). **The MD must give the numbers already used,** so the app never issues a duplicate.
5. **Backfill (MD go-ahead per item):**
   - REQ-001: "approved" operating ₦725,909.44 and diesel ₦658,000 (reference: the MD's statement of 17 Dec; Bilaad's written approval to be attached if it exists); "received" for whatever was actually paid, **with bank, date and amount from the statement, not from memory**;
   - delivery: "asked" ₦744,042.02 (17 Dec email) and "approved" ₦744,042.02 (Maryam Abdullahi's email, 18 Dec 2026);
   - REQ-001 status: record the client approval through `advance_client_requisition(record_client_approval)`;
   - invoices sent outside the app: entered as issued (number, date, amount) so the numbering and the ledger agree.

### Screens (Codex, after the database PR merges)

- Life Camp → Client funds: an **Invoices** card listing number, date, funds, total, status and amount still due.
- **New invoice** from a requisition: lines prefilled from the requisition's approved amounts per fund (operating, diesel, delivery), with editable description and basis text and the amounts capped by D2. Preview, then Issue.
- **PDF:** reuse `src/utils/generateInvoicePDF.js` (logo, letterhead, PAYMENT DETAILS for the TAJ revenue account it already prints, the proforma/cancelled handling). Lines show fund, description, basis and amount; the header shows the contract ref, requisition ref and client approval ref. Signature and stamp: **D4 (MD)**, a blank signature box (current practice: signed by hand) or an uploaded signature/stamp image. Recommendation: blank box for now.
- Cancelled PDFs say "CANCELLED — NOT PAYABLE" with no payment details (same as the existing test).
- 360px layout per AGENTS.md §8.

## Edge cases

- An invoice for a fund with nothing approved: refused (D2a), with the message "Record Bilaad's approval for this fund first."
- Two invoices for the same requisition and fund: allowed only up to the approved amount in total.
- Rounding: amounts are entered to the kobo and never recomputed from litres × rate in the database. The basis text explains the figure.
- Cancelling after a payment cites the invoice: refused.
- A received payment that covers several invoices: one entry per invoice, so each cites one number.
- Kado (full-supply site): the screen is hidden and the RPCs refuse. Sequoia pays for blocks through the sales path.

## Tests to add

- Rolled-back `DO` block for MD, accountant, ICO, board, site manager (Abubakar), BDM and anon: who can create, issue, cancel and read; D2 cap; numbering continues after backfilled numbers; guard trigger; nothing written to `invoices`, `income_records` or revenue views (row counts before and after).
- Vitest: PDF heading, lines and totals; cancelled PDF has no payment details; the issue button is hidden for roles that can't issue.

## Out of scope / do not touch

- APCL's ₦241 service fee certificates (cumulative accepted × ₦241 − previous gross payments − WHT). They are revenue, a separate task, and red list.
- Withholding tax on these cost reimbursements: flagged to the MD; no tax logic here.
- The sales invoice path (`invoices`, `invoice_items`, `orders`), receivables and customer statements.
- Sequoia/Kado billing.

## Gates

1. **ChatGPT second review of this spec** (red list): money posting, roles/RLS/grants, the SECURITY DEFINER pattern.
2. **MD decisions D1–D4** and the MD's go-ahead for the database change.
3. Compatibility check: the current app keeps working with the new fund value (`client_fund_summary` consumers, b20 screens, default-fund trigger).
4. Claude applies with role tests and opens the `db/` PR; ChatGPT reviews it; the MD merges.
5. Codex builds `codex/b30`; Claude reviews; ChatGPT second review; the MD merges; read-only production check.

**Interim (MD to decide, not part of the build):** Bilaad is waiting. An invoice for ₦744,042.02 made outside the app (APC-BG-DEL-2026-001) is in the MD's Zoho drafts, unsent. If it is sent before b30 ships, it is entered into the app as an issued invoice under the same number (backfill, item 5). It is not reissued.

## Done when

- Life Camp shows Bilaad's funds with delivery as its own fund, and every invoice sent to Bilaad is listed with its status and balance.
- The ₦744,042.02 delivery invoice exists in the app, is linked to REQ-001 and to Bilaad's 18 Dec approval, and is marked paid when the money is recorded as received.
- No sales, revenue or receivables figure changed.
