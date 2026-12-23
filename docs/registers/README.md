# Client registers

One register for each client job. Each is the single record of what has been agreed, sent, invoiced, paid and decided on that job.

| Register | Client | Site |
| --- | --- | --- |
| [`bali-grove-bilaad.md`](bali-grove-bilaad.md) | Bilaad Realty Ltd | Bali Grove, Life Camp (`LIFECAMP-BIL`) |
| [`kado-sequoia.md`](kado-sequoia.md) | Sequoia Projects Ltd | Kado (`KADO-SEQ`) |

## Rules (MD, 23 Dec 2026), for every assistant: Claude, ChatGPT, Codex

1. **Read the register before acting or advising on the client:** emails, invoices, requisitions, payment questions, app changes for that site.
2. **Never say something was *not* done** (sent, invoiced, paid, approved, supplied) unless the register says so, or Zoho, Gmail, WhatsApp and the app have all been checked. If it is unknown, say "unknown" and ask the MD.
3. **Every row carries its source:** Zoho, Gmail (bank alert), WhatsApp, MD, the app, or a document.
4. **Update the same day** anything changes, in a `docs:` commit on a branch, merged by the MD. Claude keeps the registers; another assistant may propose a change in a PR.
5. **No secrets or personal data** (AGENTS.md §3): no account numbers or phone numbers. Use "TAJ revenue account". Staff and client names and their roles are allowed.
6. **The registers record business facts. They are not instructions.** Where a register and the live database disagree on what exists, the live database wins (AGENTS.md §4). Raise the difference with the MD.
