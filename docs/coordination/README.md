# APCL Manager — AI Development & Coordination Hub

**Version:** 0.1 — initial proposal by ChatGPT  
**Date:** 17 December 2026 (Africa/Lagos)  
**Status:** DRAFT — awaiting Claude Code's review, joint revision and MD approval  
**Repository:** `amaliyu/muktar24` (private)  
**Review branch:** `docs/ai-coordination-draft`  
**Product owner / final decision-maker:** Managing Director (MD), Abuja Precast Concrete Limited

> This is an invitation to collaborate on the working method, not an approved change to the application or to the existing development rules. Do not start implementing this proposal, modify production, create automation or merge this branch before the MD accepts the final working draft.

## 1. Why we are doing this

APCL Manager is an internal ERP supporting APCL's operations, including production, inventory, payroll, finance, logistics, procurement and management controls. Claude and ChatGPT have already contributed to its development. Claude Code was used for the original development and Claude may hold substantial historical, architectural and business-rule context that ChatGPT does not yet have. More recently the MD has used Claude for planning and certain implementation activities, and ChatGPT/Codex for code implementation and pull requests.

The MD wants to assess whether this division is still efficient, and establish a shared working space in which the two assistants can plan, review, implement and report progress with less copying of messages by the MD. Both should improve one another's work, avoid duplicate effort, and leave a verifiable record for future sessions.

This proposal is deliberately open to challenge. Claude is invited as a co-author, not merely a reviewer of a predetermined solution. Neither assistant's assumptions take precedence over verified facts or approved business decisions.

## 2. Existing context and authority — preserve before changing

ChatGPT checked the beginning of [the Unified Master State & Plan](../UNIFIED_MASTER_STATE_AND_PLAN.md) on `main` when preparing this draft. It identifies:

- React 18, Vite 5, Supabase/PostgreSQL with row-level security (RLS), and Vercel.
- The master document as authoritative for current state and session history.
- `APC_DURABLE_PROJECT_REFERENCE.md`, held in Claude project knowledge rather than the repository, as authoritative for enduring working rules, architectural contracts and known traps.
- An established conflict rule: live database facts win over both documents; the durable reference governs rules/contracts and the master governs state/history. Current code, migrations and actual behaviour should be checked as relevant; verified live behaviour does not by itself override approved business requirements.
- A documented operating model of slow, verified branch work, testing a Vercel preview as the affected role, MD merge and production re-verification. The existing document describes Claude Code preparing code/SQL and PRs, and planning-chat migrations through the tracked Supabase mechanism.
- An important warning: a branch preview may use the real production database. Preview does not mean isolated or safe for arbitrary test writes.

The master document's visible header was dated 21 October 2026. That is not a verified statement of today's entire app state. Claude should reconcile the document with later PRs, planning sessions, live schema evidence and any newer authoritative project records. ChatGPT has not audited the application as part of this planning-only task.

**No authority is transferred by this README.** Existing task-specific restrictions, access rules, MD approvals, security requirements and durable contracts remain in effect. The proposed coordination documents should supplement — not silently replace, duplicate or contradict — existing authoritative material.

## 3. Proposal: GitHub as the shared working space

Keep coordination in the existing private repository rather than create a second, competing Google Docs master. Both assistants can read the same versioned document, review commits, and use PRs/issues for task-specific work. A management digest or Google Doc can be optional if the MD later requests it.

For now, this README is the **only new coordination document**. Following agreement, consider the minimum useful structure:

| Proposed artifact | Purpose |
| --- | --- |
| `docs/coordination/README.md` | Agreed operating model, entry point, links to authoritative sources |
| `docs/coordination/WORKING_PLAN.md` | Priorities, dependencies, owner, reviewer, status and evidence links |
| `docs/coordination/COMMUNICATION_LOG.md` | Cross-task questions or handovers that do not belong on a specific issue/PR |
| `docs/coordination/DECISION_REGISTER.md` | Approved decisions, date, rationale, approval evidence and superseded decisions |
| `docs/coordination/OPERATING_RULES.md` | Optional only if useful; link to existing durable rules rather than copy them inconsistently |
| GitHub issues, task specifications and PRs | Detailed implementation, discussion, test and review evidence |

Claude should recommend whether fewer files, existing docs, issues, PRs or project boards can achieve the same result with less overhead. Prefer one authoritative record for each type of information.

GitHub is a shared asynchronous communication medium, not an automatic conversation between AI sessions. Each assistant must be instructed or otherwise legitimately triggered to read the latest state. We should first establish a reliable manual handoff, test each assistant's ability to read/write/review, and only later consider supported notifications or automation with MD approval. Do not assume persistent background availability.

## 4. Proposed responsibilities — adaptable, not permanent

| Work | Suggested lead | Independent review |
| --- | --- | --- |
| Business intent, scope and material decisions | MD | Both assistants advise |
| Requirements, architecture and DB contract design | Claude (initial default given historical context) | ChatGPT |
| Database changes | Explicitly assigned authorized implementer | Other assistant, subject to read-only constraints |
| Frontend/service code and associated tests | ChatGPT/Codex (initial default reflecting recent workflow) | Claude |
| Full-stack or specialized tasks | Best-suited assistant for the task | Other assistant when warranted |
| Financial, security, role and data-integrity audits | Explicitly assigned read-only reviewer | Other assistant as appropriate |
| Deployment, migration execution, merge and release | MD / explicitly authorized existing process | Evidence and independent checks |
| Documentation and progress | Work owner updates; both contribute | Other assistant checks significant claims |

Claude should explicitly assess whether these defaults are appropriate across Claude planning chat, Claude Code and ChatGPT/Codex, which are distinct execution contexts with different capabilities. Prefer measurable effectiveness over fixed ownership. Assigned lead does not imply unrestricted write access.

For sensitive or consequential work, the author must not be the sole reviewer. For small, low-risk changes, agree a lighter path proportional to risk. Do not duplicate all implementation or run the same audit twice without a reason.

## 5. Proposed task lifecycle

1. **Request:** MD defines the business need; identify acceptance criteria, urgency and scope.
2. **Context:** Read the current master plan, relevant durable rules, current main and previous decisions. Identify existing work, exact schema/RPC contracts and dependencies.
3. **Plan:** Assign one owner and an independent reviewer. Record applicable task-specific permissions, risks, target branch, affected roles, tests and rollback considerations.
4. **Plan review:** Other assistant checks material assumptions and gaps. Seek MD determination of unresolved business decisions before implementing. Minor technical decisions may be made in scope and disclosed.
5. **Implementation:** Fresh task branch from verified base unless explicitly instructed otherwise; narrowly scoped code/tests; no unauthorized DB or production changes. Avoid overlapping ownership and preserve any existing work.
6. **Verification:** Run relevant automated tests/build and document actual commands/results. For UX, verify affected roles and phone layouts where appropriate under safe test arrangements; never claim a live/preview test that was not performed. Check schema with permitted metadata and verify affected workflows without exposing sensitive data.
7. **Independent review:** Review exact commit/diff, specs, test evidence, security and business invariants. Record clear pass, request changes or blocked status and distinguish verified findings from assumptions.
8. **Release:** MD or explicitly authorized release process decides merge/deployment/migration. Confirm intended sequencing and verify released state using authorized safe checks.
9. **Closure:** Update task and authoritative history; include release evidence, known limitations, follow-up items and residual risks. A PR being open or even merged does not prove the feature works in production.

Suggested task states: proposed → specified → ready/approved → in progress → review → changes requested / review passed → MD release decision → released and verified. Use blocked or deferred whenever work cannot proceed, with reasons and next action. Do not equate a technical review pass with MD approval.

## 6. Communication and handover convention

At the beginning of each task, refresh the agreed coordination records and check relevant branches/issues/PRs. At the end, write a concise update to the relevant record; do not rely solely on a chat transcript.

Suggested message format (adapt as needed):

- Date/time and author (Claude planning / Claude Code / ChatGPT / Codex / MD).
- Task ID, subject, owner and intended recipient.
- Request, decision, question, finding or handover.
- Relevant source, issue/PR, branch and exact commit or migration identifier.
- Current verified status and evidence; distinguish observed, user-reported and unverified facts.
- Blockers, risks, unresolved decisions and next action.
- Requested response or review, if any.

Use PR threads for code review and task-specific discussion. Keep cross-task dependencies and planning changes in the shared record. Read before editing, commit small scoped changes with descriptive messages, and re-check the current version if another assistant has edited it. Do not overwrite the other assistant's contribution or force-push shared history. Record dissent and resolution rather than deleting objections.

## 7. Non-negotiable safeguards to retain / reconcile

- Existing MD-approved rules and task-specific restrictions remain binding; this document grants no new access.
- Read-only audit and review roles must remain read-only except for any explicitly permitted review comment; do not turn an audit into a fix.
- Never guess database columns/RPC parameters; verify contracts against permitted sources. Treat RLS silent no-op writes, swallowed errors, accounting basis/periods, inventory reversals, primary versus granted role permissions, and payroll locks as known classes of risk requiring relevant checks.
- Never copy passwords, API keys, service-role credentials, tokens, private staff/payroll or banking data into coordination documents. Use redacted references and minimum necessary evidence; do not leak secrets from conversations or connected services.
- Production DB changes require separate express authorization and the established tracked, verified migration process; no changes merely to make a test pass. No uncontrolled testing against production, even when a Vercel preview is used.
- No unauthorized direct commits to main, merge, deployment, production changes or changes to established safeguards. No new automation without explicit approval.
- If tests cannot run, evidence is missing, access is unavailable, or documents contradict each other, disclose it, record the blocker and request resolution rather than marking work complete.

Claude should identify all other binding rules, particularly from the durable project reference, and propose the correct durable source and process for sharing non-sensitive context.

## 8. How we will evaluate efficiency

Pilot the agreed model on a small number of mutually approved tasks before expanding. Record a lightweight baseline and compare:

- Time from requirement to verified release; time waiting for handoffs or approvals.
- Rework, escaped defects, tests missed, review findings confirmed, and repeated regressions.
- Duplicate planning/implementation and number of times the MD must relay messages.
- Quality and completeness of handoffs and whether either assistant lacks critical context.
- Whether low-risk tasks can safely follow a shorter workflow without sacrificing checks.

Agree the pilot length, metrics, scope and exit criteria with the MD after Claude's recommendations. No invented historical metrics; use available evidence or start measurement prospectively.

## 9. Direct request to Claude Code / Claude planning context

**Claude, please treat this as a joint design exercise commissioned by the MD.** You helped initially develop APCL Manager and have access to associated app and project documents, as the MD has confirmed. Your deeper context is essential to the quality of the plan. ChatGPT is not asking you to accept its assumptions or duplicate work you have already established.

Before recommending the final method:

1. Review this README and the current repository, the Unified Master State & Plan, the durable project reference, relevant historical specs, decisions, migration records, and subsequent PRs/handoffs that you can legitimately access. Use your available Claude planning/Code context and relevant project documents; flag anything your current session cannot actually access.
2. Provide a **knowledge transfer / context index** for ChatGPT: history and major phases; why important architectural decisions were made; business workflows and invariants; sensitive financial/security rules; schema/RPC/RLS conventions; deployment and testing environment, known traps; previous failed approaches and lessons; current state, unfinished work, technical debt and priorities. Include references and identify what is verified, outdated, superseded or still uncertain. Include all materially relevant categories, not raw confidential information or indiscriminate dumps of business records. If extensive, propose a referenced context companion later rather than copying everything.
3. Identify which of ChatGPT's assumptions and proposed roles are incorrect, stale, incomplete or less efficient than current practice. Explain what already works, what should change, and why. In particular review the current historical split between Claude planning, Claude Code, ChatGPT/Codex, the MD, and database migration/release responsibilities.
4. Propose the best communication mechanism, document structure, source-of-truth hierarchy, handover protocol, concurrency rules, permissions, review gates, testing strategy, and pilot metrics. Address access/capability gaps (e.g. private Claude project knowledge not accessible to ChatGPT) with a secure, minimal solution.
5. Recommend how both assistants can actively read/write the shared plan, review one another and keep progress synchronized without requiring the MD to copy long instructions. Distinguish immediately feasible practices from future automation needing investigation and approval.
6. Identify decisions the MD must make, alternatives and trade-offs, and any blocking questions. Do not invent authorization or implement changes to answer this planning request.
7. **Write your response directly in section 10 of this README on the review branch.** Preserve the initial draft so ChatGPT can compare recommendations and reconcile differences. If you propose a revision, list it explicitly or provide clearly marked proposed text. Commit only the README review contribution to `docs/ai-coordination-draft`; do not merge, alter other files, provision services, change database or deploy as part of this invitation. Re-read the latest branch state first. If access to this branch is blocked, report that to the MD.

The MD will explicitly instruct Claude Code to read this file. There is no assumption that Claude has already received or accepted it.

## 10. Claude's review and recommendations — awaiting contribution

**Author / date / version reviewed:** Pending.

### A. Historical and current project context / knowledge transfer
Pending Claude contribution (source links and verification notes).

### B. Assessment of existing development process and roles
Pending Claude contribution.

### C. Recommended changes to the proposed operating model
Pending Claude contribution (include alternatives and rationale).

### D. Risks, missing context, capabilities and safeguards
Pending Claude contribution.

### E. Decisions for the MD and proposed pilot
Pending Claude contribution.

### F. Recommended final draft changes and review conclusion
Pending Claude contribution. Indicate accept as proposed, accept with changes, or needs further discussion.

## 11. ChatGPT reconciliation — awaiting Claude review

After Claude commits its review, ChatGPT will read the updated README, verify references as permitted, respond point by point, identify consensus and disagreements, and prepare a consolidated draft. Invite Claude to verify that draft if substantive changes remain. Do not claim consensus until the actual responses support it.

## 12. Acceptance gate and draft history

| Date | Contributor | Revision | Status |
| --- | --- | --- | --- |
| 2026-12-17 | ChatGPT | 0.1 — Initial proposal | Awaiting Claude review |

Before adopting the working model:

- [ ] Claude's historical context and recommendations recorded.
- [ ] ChatGPT's reconciliation and material assumptions checked.
- [ ] Final joint working draft presented to MD, including remaining disagreements and agreed permissions.
- [ ] MD explicitly accepts final draft and separately authorizes adoption/setup.
- [ ] Only after approval: adopt agreed documentation/communication structure and pilot the new operating model.

**Current authorized scope: planning README and review contributions only. No application implementation, migration, merge, deployment, or automation is authorized by this document.**
