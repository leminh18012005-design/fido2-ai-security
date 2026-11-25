BEGIN;
ALTER TABLE risk_assessments DROP COLUMN IF EXISTS scoring_config_version;
ALTER TABLE risk_assessments DROP COLUMN IF EXISTS overall_risk_score;
ALTER TABLE risk_assessments DROP COLUMN IF EXISTS device_trust_score;
-- Keep saved administrator scoring configuration when rolling back application code.
COMMIT;
