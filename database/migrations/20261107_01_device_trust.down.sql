-- Rollback for 20261107_01_device_trust.sql; only migration-owned objects are removed.
BEGIN;
DROP TABLE IF EXISTS device_security_events;
DROP TABLE IF EXISTS device_trust_scores;
COMMIT;
