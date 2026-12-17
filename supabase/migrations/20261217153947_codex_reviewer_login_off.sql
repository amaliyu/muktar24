-- Switch off the unused reviewer login (MD, 17 Dec 2026).
-- codex_reviewer is not read-only: through PUBLIC grants it can reach pg_net
-- (outbound HTTP, queue tables) and, with TEMP, could attach PUBLIC-executable
-- SECURITY DEFINER trigger functions to its own tables and fire them with owner
-- rights (docs/coordination/README.md §11A.1, §11C, §11E). Nothing uses it.
-- The role and its grants are kept; only login is disabled. Undo:
--   alter role codex_reviewer login;
-- Re-enable only after the hardening and re-certification in §11B.8 step 4.
alter role codex_reviewer nologin;
