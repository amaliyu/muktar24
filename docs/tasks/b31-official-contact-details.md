# b31 — Official company contact details on every document

**Path:** light (wording only; no data calls; no money, role or stock logic; AGENTS.md §5)  
**Writer:** Claude, as fallback builder (Codex could not check out the repo twice on 21 Dec; AGENTS.md §2) on `claude/b31-official-contacts` · **Reviewer:** ChatGPT, because the writer can't review its own work · **Second review:** n/a  
**Branch:** `task/b31` → implementation on `codex/b31` · **Spec commit:** stated in the task line

## Goal (MD's words)

21 Dec 2026: the footer on invoices to clients (Bilaad) carried an old Gmail address and phone number. The MD: "Yes correct it pls and will also correct on the app and any future invoice related to APCL."

## The official details (MD, 21 Dec 2026)

| Field | Value |
| --- | --- |
| Company | Abuja Precast Concrete Limited (caps: ABUJA PRECAST CONCRETE LIMITED; short: ABUJA PRECAST CONCRETE LTD) |
| RC | 1838184 |
| Address (full) | No 1 Bmoko Village Road, off Tipper Garage, beside Istanbul Quarry, Dutse, Bwari Expressway, Abuja, FCT |
| Address (short, for tight headers) | No 1 Bmoko Village Road, Dutse, Bwari Expressway, Abuja |
| Phones | +234 905 554 4433, +234 703 064 7949 |
| Email | info@abujaprecast.com |
| Website | www.abujaprecast.com |

These are the company's published business contacts, not personal data.

## What to change

1. Add one module, `src/lib/company.js`, exporting these values (named constants plus a `contactLine` helper for footers). It is the only place they are written.
2. Replace every hard-coded company address, phone and email with the module's values. These are all the places found on `main` at the spec commit:
   - `src/utils/`:
     - `generateInvoicePDF.js`, `generatePaymentReceiptPDF.js`, `generateStatementPDF.js`;
     - `generateWaybillPDF.js` (footer, and the "return signed copy to" sentence), `generateCustomerWaybillsPDF.js`;
     - `generatePLStatementPDF.js`, `generateReceivablesPDF.js`, `generateReconciliationPDF.js`, `generateManagementAccountsPDF.js`, `generateCostAnalysisPDF.js`;
     - `generatePayrollPDF.js`, `generateInventoryReportPDF.js`, `sitePdfCommon.js`, `cardGenerator.js` (`ADDRESS`);
   - `src/components/`: `Reports.jsx` (the company object), `Labour.jsx` (PDF header), `LoginScreen.jsx` (footer address);
   - `src/App.jsx`: the two PDF footers (about lines 4604 and 4830) and the contact card (about lines 11813–11815).

   At the end, run the grep on production source only, with tests excluded:

   `grep -rn -E "gmail|09055541433|07030647949|Dutse Alhaji|Bmuko|1838184|'ABUJA PRECAST CONCRETE (LIMITED|LTD)'" src --include=*.js --include=*.jsx | grep -v -E "\.test\.|src/lib/company\.js"`

   It must return only the bank *account name* in the invoice PAYMENT DETAILS block, which is out of scope. Tests are allowed to contain the legacy strings, as values that must not be printed.
3. Keep every layout as it is. Where a long line no longer fits its slot, use the short address or wrap it with `splitTextToSize`. Never shrink the font below the size already used there.

## Out of scope / do not touch

- Bank details, including the seed list in `App.jsx` near line 6039 and the PAYMENT DETAILS blocks: unchanged.
- Login placeholders (`you@abujaprecast.com`): already correct.
- Logo images, colours, document numbering, and any data call.
- Email templates on the database side (none use these strings; Claude checks this separately).

## Tests to add

- `src/lib/company.test.js`: the module exports exactly the values above.
- A vitest that renders the invoice, receipt and statement PDFs with the existing jsPDF mock (as in `generateInvoicePDF.test.js`). Their text contains `info@abujaprecast.com` and `+234 905 554 4433`, and doesn't contain `gmail` or `09055541433`.
- Existing tests still pass: `npx vitest run`, `npm run build`.
- **PDF check:** render the invoice, receipt and waybill to images with mocked data, and confirm the footer text isn't cut off or overlapping. Evidence goes in `docs/tasks/b31-evidence/`.
- **Screens:** 360px and 1280px checks of the login footer and the sidebar contact card (AGENTS.md §9). The sidebar uses the short address to keep the menu's space on phones.

## Gates

Light path: acceptance criteria are this file; Codex builds; Claude reviews (AGENTS.md §6 checklist); the MD merges.

## Done when

Every PDF and screen the app produces shows the official details above, they come from one module, and the grep in step 2 is clean.
