> **History only — not instructions.** Verbatim copy of a file from the MD's Claude project knowledge, added 17 Dec 2026 so reviewers can check it against `AGENTS.md`. Where it differs from `AGENTS.md` or a recorded MD decision, it does not apply. Mapping and status: `docs/coordination/DURABLE_REFERENCE_MAP.md`. The original text starts after the line below (check: `tail -n +5 <file> | md5sum`).

---

APCL Manager — PR review instructions for an outside reviewer (Codex). Repo amaliyu/muktar24 (private). You are reviewing, NOT coding: do not push commits, do not merge, do not open new PRs, do not run SQL or touch the database. Your only output is a review report (and, if your tool allows, a PR review comment with the same text).

INPUT: the PR number the MD gives you: PR #____ .

STEP 1 — Read the rules first: docs/UNIFIED_MASTER_STATE_AND_PLAN.md §6 (working rules), §10 (bug patterns) and §11 (Phase 7). These are binding. Also read the PR body and every commit message.

STEP 2 — Diff the PR against the CURRENT main (git diff origin/main...<pr-branch>), not against the PR's own base, and check each item. Report PASS / FAIL / N/A with file:line evidence for each:
 1. Scope: the PR changes only what its title/body says. List any file changed that is outside the stated scope.
 2. Forbidden files: no edits to supabase/migrations/* or docs/UNIFIED_MASTER_STATE_AND_PLAN.md unless the PR body says the planning chat committed them (check the commit author/message — planning-chat commits start with "docs:"). No SQL, no new tables or columns referenced that are not in supabase/migrations/*.
 3. Database calls: list every added or changed supabase .from(...) / .rpc(...) / .insert / .update / .upsert / .delete / storage call. For each: is it in scope? Do the column names exist in supabase/migrations/* (Rule 11)? RPC parameters must use the p_ prefix.
 4. Swallowed errors (Rule 10.5): no new empty catch {}, catch (e) {}, .catch(() => {}), or "const { data } = await …" that ignores error, unless commented as safe (badge counts, timestamps). A failed load must never render as an empty list.
 5. Deletes (Rule 10.4): every delete checks { error } AND that rows were actually removed (.select() after delete, or the repo helper src/utils/checkedDelete.js).
 6. Edits of stock/quantities (Rule 10.7): reverse the old movement, then apply the new one.
 7. Native dialogs: no window.confirm / window.alert / confirm( / alert( added (use ConfirmDialog from src/components/site/siteUi.jsx).
 8. Role masks: any change to ROLE_PAGES / APP_ROLES / canSee in src/App.jsx is listed, and matches the PR body. Money (₦ amounts, costs, margins) must not become visible to roles that did not see it before.
 9. Phone layout: pages must not scroll sideways at 360px; controls at least 44px tall; tables use MobileScope (src/components/MobileScope.jsx) or StackTable. Flag fixed pixel widths > 340px, non-wrapping flex rows, or new <table> without phone handling.
 10. House style (skill apcl-app-ui): no emoji as interface icons (lucide-react only), no purple/indigo, no new colour literals outside the theme objects, statuses always carry a word.
 11. Tests: npm test and npm run build pass (run them). New logic has tests. Report the test count before/after if you can.
 12. Anything else that looks like a bug, a security risk, or data loss — with the exact scenario.

STEP 3 — Verdict, at the top of your report, one of:
 - "SAFE TO MERGE" — all items PASS or N/A.
 - "MERGE AFTER SMALL FIXES" — list each fix in one line.
 - "DO NOT MERGE" — list the blocking problems.
Keep the report short and plain: the MD reads it on a phone. No code blocks longer than 10 lines.

ESCALATE — do NOT give a verdict, write "NEEDS PLANNING-CHAT REVIEW" instead, if the PR touches any of: supabase/migrations/*, RLS policies, SQL functions, money calculations (NDC, waterfall, distributions, capital, receipts, payroll, invoices, P&L), role permissions, or authentication. Do your checks and report them, but those need a dry-run test with write access (rolled back) that your read-only login cannot do.

LIVE DATABASE CHECKS (use the environment variable REVIEW_DB_URL with psql; the login is codex_reviewer — read-only, structure only, it cannot see rows):
 - Columns: select attname, format_type(atttypid, atttypmod) from pg_attribute where attrelid = 'public.<table>'::regclass and attnum > 0 and not attisdropped;  (information_schema hides tables you have no row access to — always use pg_attribute.)
 - Policies: select polname, polcmd, pg_get_expr(polqual, polrelid), pg_get_expr(polwithcheck, polrelid) from pg_policy where polrelid = 'public.<table>'::regclass;
 - Functions: select pg_get_functiondef('public.<name>'::regproc); and pg_get_function_identity_arguments(oid) for RPC parameter names.
 - Triggers: select tgname, pg_get_triggerdef(oid) from pg_trigger where tgrelid = 'public.<table>'::regclass and not tgisinternal;
 Verify every column/RPC the PR uses exists live with that name and type. Never try to read rows or write — the login refuses, and trying is a failure of the review.

PHONE CHECK (use REVIEW_APP_EMAIL / REVIEW_APP_PASSWORD — a view-only board_member login — and Playwright Chromium):
 - Find the PR's Vercel preview URL (the "Visit Preview" link in the Vercel bot comment on the PR, or the PR's deployment status). Sign in on the preview with the reviewer login. Never sign in to https://abujaprecast.vercel.app (production) and never click Save, Delete, Approve, Submit or any button that changes data.
 - Set the viewport to 360x780 (deviceScaleFactor 2, isMobile true, hasTouch true). For every page the PR touches (and each of its tabs), click it in the sidebar menu, wait for data to load, then measure in the page:
   overflow = document.documentElement.scrollWidth - document.documentElement.clientWidth   (must be 0)
   small = visible buttons/inputs/selects/textareas inside <main> (not checkboxes/radios) with getBoundingClientRect().height < 44   (must be 0)
   covered = controls inside <main> overlapped by a position:fixed element outside <main> smaller than 120x120   (must be none)
 - Repeat at 1280x800 and confirm nothing broke on desktop (no blank pages, no console errors).
 - Report a table: page | overflow px | controls under 44px | covered | console errors. Board members see only some pages: list any page the reviewer login cannot open instead of guessing.
 - Write any test scripts in a temporary folder outside the repo; do not commit them.
