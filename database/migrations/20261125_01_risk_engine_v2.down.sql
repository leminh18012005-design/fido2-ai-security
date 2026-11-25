-- Intentionally preserve risk_engine_v2 settings and audit history on rollback.
-- Removing this JSONB member could discard an administrator's edited rule values.
SELECT 1;
