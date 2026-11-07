-- Rollback for 20261108_01_adaptive_security.sql; removes only migration-owned objects.
BEGIN;
DROP TABLE IF EXISTS security_policy_history;
DROP TABLE IF EXISTS device_trust_policies;
COMMIT;
