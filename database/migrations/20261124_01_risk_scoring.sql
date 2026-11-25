-- Additive scoring configuration and immutable per-assessment score snapshots.
BEGIN;
ALTER TABLE device_trust_policies ADD COLUMN IF NOT EXISTS scoring_config JSONB NOT NULL DEFAULT '{"weights":{"successful_logins":35,"active_passkeys":25,"device_age":20,"failure_history":20},"successful_login_cap":5,"device_age_cap_days":30,"ai_risk_weight":60,"device_risk_weight":40,"version":1}'::jsonb;
ALTER TABLE risk_assessments ADD COLUMN IF NOT EXISTS device_trust_score SMALLINT CHECK (device_trust_score BETWEEN 0 AND 100);
ALTER TABLE risk_assessments ADD COLUMN IF NOT EXISTS overall_risk_score NUMERIC(5,2) CHECK (overall_risk_score BETWEEN 0 AND 100);
ALTER TABLE risk_assessments ADD COLUMN IF NOT EXISTS scoring_config_version INTEGER;
ALTER TABLE device_trust_scores ADD COLUMN IF NOT EXISTS config_version INTEGER;
COMMIT;
