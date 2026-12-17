# Durable reference → AGENTS.md map

**Status: pending reconciliation (17 Dec 2026).** The durable reference is **not retired**. It is retired only when ChatGPT has checked this map against the source copies and the MD agrees. Until then:

- where `AGENTS.md` is silent, the durable reference still applies;
- where they differ, `AGENTS.md` and recorded MD decisions win (they carry the MD's 17 Dec decisions).

**Sources** (verbatim, history only, in `docs/coordination/sources/`):

| File | Origin | md5 of the original text |
| --- | --- | --- |
| `APC_DURABLE_PROJECT_REFERENCE.md` | Claude project knowledge, newest copy (uploaded 7 Aug 2026; "last structural update 27 July 2026, through PR #110") | `9b1da866c9ab8d4d554039b5bdddcf4d` |
| `APCL_PR_REVIEW_PROTOCOL.md` | Claude project knowledge (`claude/APCL_PR_REVIEW_PROTOCOL.md`, 24 Oct 2026) | `208e1958712baa83816b013957315cd3` |

Project knowledge also holds an older copy of the durable reference, with the same name (uploaded 14 Jun 2026). It could not be opened separately, so it is not compared here. The 7 Aug copy replaced it.

Live checks (17 Dec, catalog reads only) are marked "live:".

Status key: **carried**, **carried (changed)**, **still applies** (true, not in `AGENTS.md`; the durable reference is the record until reconciled), **replaced** (a later MD decision overrides it), **state** (status, not a rule; the master plan owns it).

## Durable reference

| § | Item | Now in | Status |
| --- | --- | --- | --- |
| 1 | Repo private; planning chat reads code by git clone and the DB through the connector | AGENTS §1, §4 | carried |
| 1 | "This reference loads automatically from project knowledge" | AGENTS header (read at the start of each task) | replaced |
| 2 | Three surfaces: planning chat, Claude Code, DB authoring | AGENTS §2 | replaced (MD, 17 Dec: Codex writes app code, ChatGPT reviews, Claude Code is the fallback) |
| 3.1 | One scope, one branch off `main`; unrelated fixes kept separate; commit messages carry the workstream | AGENTS §6 Scope, Commits, Branches | carried (v1.2) |
| 3.2–3.4 | Only the planning chat applies migrations or changes RLS, buckets or DB config | AGENTS §2, §3, §7 | carried |
| 3.5 | Test on the preview before merge; MD merges | AGENTS §3, §5, §9 | carried (changed): no writes through a preview (MD, 17 Dec); mocked 360px check plus the affected-role check in AGENTS §5 |
| 3.6 | MD reviews findings first; one question at a time | AGENTS §1, §5 | carried |
| 3.7 | Never trust a "done" claim; diff against current `main`; verify DB by query | AGENTS §4, §9 | carried |
| 3.8 | Verify every column before use | AGENTS §7 | carried |
| 4 | Priority queue | master §3 | state |
| 5 | Role model: primary role, grants, `has_role`/`has_any_role`, `get_user_role` for MD-only | AGENTS §7 Role helpers, §8 Roles | carried |
| 5 | MD never delegatable by a CHECK constraint; grants expire after 90 days by default; `check_role_conflict` is advisory | — | still applies (live: `no_md_delegation` exists; `grant_user_role` takes `p_expires_at`) |
| 5 | Payroll RPC contract (`advance_weekly_payroll(p_payroll_id, p_action, p_reason)`, transitions, md_approve primary-role only, recall clears approver fields) | AGENTS §7 (status through RPCs), §10 (separation of duties) | carried in summary; detail still applies (live: signature matches) |
| 5 | Cost recognised when work is recorded; `ON CONFLICT DO UPDATE`; `expenses.ingestion_source`; three labour categories | AGENTS §10 | carried in summary; detail still applies (live: `ingestion_source` exists) |
| 5 | Edits lock at ICO payment confirmation; correction by recall; the app never offers an edit the DB will reject | AGENTS §8 Locks, §10 | carried |
| 5 | `block_type` validation trigger; `uq_roster_entry_worker` | — | still applies (live: trigger on 11 tables, the reference says 10; unique constraint exists) |
| 5 | Delete-then-reinsert on RLS tables | AGENTS §8 Replacing rows | carried |
| 5 | Ingestion engine decisions (quarantine-first, raw-byte hash, staging write-once, INSERT-only worker role) | — | still applies (parked item, master §3) |
| 5 | Private buckets use signed URLs; switch the read path before making a bucket private; storage objects can't be deleted by SQL; reuse the existing helper | AGENTS §7 Storage, §8 Files | carried (live: all 11 buckets private; `storage.protect_delete` exists) |
| 6 | Dust/chippings stored in kg; `current_stock` meaningless during backfill; ingestion timing is the MD's call | — | still applies; to be written as "MD, date" lines in the master plan |
| 7 | Project ref; role list | AGENTS §1; `APP_ROLES` in `src/App.jsx` | carried |
| 7 | Money columns differ by table; column traps; tables that do have `date` | AGENTS §7 Verify before use; master §10.1 | carried (live: `payments.amount_paid`/`payment_date`, `income_records.amount`/`record_date`, `supplier_transactions.transaction_date`) |
| 7 | Revenue from `v_delivered_revenue`; `unvalued` deliveries | AGENTS §10 Accounting basis | carried (live: view exists) |
| 8 | `RAISE NOTICE` doesn't reach the connector | AGENTS §7 (`raise exception 'TEST_RESULTS %'`) | carried |
| 8 | A multi-statement `execute_sql` returns only the last result | — | still applies (Claude's tool detail) |
| 8 | PostgREST embeds need a real FK; `.or()` with nested `and()` must be checked against live data | AGENTS §8 Queries | carried |
| 8 | The planning chat can't reach PostgREST | AGENTS §7 Say what the connector can't test | carried |
| 8 | Guard triggers block direct UPDATEs on approved rows; a backfill inserts directly instead of faking an update | AGENTS §7 | carried |

## PR review protocol (24 Oct 2026)

| Item | Now in | Status |
| --- | --- | --- |
| Codex as outside reviewer, no commits | AGENTS §2, §6 | replaced (MD, 17 Dec: Claude reviews Codex PRs; ChatGPT gives the red-list second review) |
| Step 1: read master §6, §10, §11, the PR body and every commit message | AGENTS §6 Before the verdict (1–2); §7 | carried (changed, v1.2): `AGENTS.md` replaces §6; §11 and §13 when the change touches them |
| 1 Scope; 2 forbidden files | AGENTS §2; §6 Scope | carried |
| 3 Every added or changed Supabase and storage call listed; columns exist; `p_` prefix | AGENTS §6 Before the verdict (3); §7 | carried (v1.2) |
| Each item reported PASS / FAIL / N/A with file:line evidence | AGENTS §6 Before the verdict (4) | carried (v1.2) |
| 4 Swallowed errors; 5 deletes confirm a row went; 6 stock edits reverse first; 7 no native dialogs; 8 role masks and money visibility | AGENTS §8 | carried |
| 9 Phone layout (360px, 44px, `MobileScope`/`StackTable`) | AGENTS §8, §9 | carried |
| 10 House style (no emoji, no purple/indigo, no new colour literals, statuses with a word) | AGENTS §8 | carried |
| 11 Tests and build pass | AGENTS §9 | carried |
| 12 Anything else: a bug, security risk or data loss, with the exact scenario | AGENTS §6 Before the verdict (5) | carried (v1.2) |
| Step 3 verdict words | AGENTS §6 (`VERDICT: … at <sha>`) | replaced |
| Escalate DB, RLS, money, roles, auth | AGENTS §5 (full path, red list) | carried (changed) |
| Live DB checks through the `codex_reviewer` login | AGENTS §12 | replaced: login switched off 17 Dec (#211); the `pg_attribute` tip for restricted logins is in AGENTS §7 |
| Phone check signed in on the preview with a view-only login | AGENTS §3, §9 | changed: the approved model (README §11B, MD 17 Dec) forbids signing in to production as staff and any write through a preview; it does not forbid a read-only preview sign-in. The prescribed check is now mocked data (AGENTS §9), which also carries the "covered controls" and 1280px checks |

## Left to do before the reference is retired

1. ChatGPT checks this map against the two source copies (copy hashes confirmed 17 Dec; mapping corrections made in v1.2).
2. The "still applies" rows either move into `AGENTS.md` / the master plan, or the MD drops them.
3. The MD agrees; then `AGENTS.md` §11 and master §0 change "pending reconciliation" to "superseded".
