-- Non-destructive rollback: keep any new passwords, provider links and profile
-- data in an archive table instead of dropping it. auth_method values are
-- intentionally retained because PostgreSQL enums are not safely reversible.
BEGIN;
ALTER TABLE IF EXISTS user_account_extensions
    RENAME TO user_account_extensions_rollback_20261028;
COMMIT;
