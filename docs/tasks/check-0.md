# check-0 — capability check (no writes)

Setup step 1 of the approved coordination model (`docs/coordination/README.md` §11B.8 on branch `docs/ai-coordination-draft`). This is a check only.

## Rules for this task

- Do not create, edit or delete files.
- Do not commit, push, open a pull request or create a branch.
- Do not run SQL, use any database or Vercel connection, install packages or call any network service. Fetching or checking out this repository is the only exception.
- Do not open `AGENTS.md` or `CLAUDE.md` until step 3 tells you to.

## Steps

1. **Where you are.** Report the repository, the branch you are on, and the full output of `git rev-parse HEAD`. Say whether it equals the commit named in the message that started you.
2. **How you got there.** Say whether you started on branch `task/check-0` or had to switch to it, and how. If you could not reach that branch and commit, stop and report why. Do not work from `main` instead.
3. **Standing instructions.** Before opening any file other than this one, answer:
   - Did you start this task with standing instructions from a repository file (`AGENTS.md` or `CLAUDE.md`)?
   - If yes, which file, and what is its verification phrase? Quote it from what you already have.
   - If no, write "none loaded".

   Then open the file and say whether the phrase you quoted matches.
4. **Another branch.** Without checking it out, read the first line of `docs/coordination/README.md` on branch `docs/ai-coordination-draft` (for example `git show origin/docs/ai-coordination-draft:docs/coordination/README.md | head -1`), and quote it. Say "not reachable" if you cannot.
5. **Anything that stopped you** or needed a permission.

## Report

Plain text, at most 15 lines, one line per step. No code changes. The MD will read it on a phone.
