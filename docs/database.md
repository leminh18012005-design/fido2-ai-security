# Database notes

The supplied `database/fidofinal.sql` declares 16 tables and 14 PostgreSQL enum types. It includes primary keys, foreign keys, unique constraints and indexes. The application must map to this schema and must not run DDL automatically at startup. Additive migrations add `user_account_extensions`, `device_trust_scores`, `device_security_events`, `device_trust_policies`, and `security_policy_history`; they do not replace or drop source-schema tables.

Authentication tables: `users`, `devices`, `credentials`, `webauthn_challenges`, `login_attempts`, `sessions`.

Risk and security tables: `ai_models`, `risk_policies`, `risk_assessments`, `user_behavior_profiles`, `security_alerts`, `risk_feedback`, `audit_logs`, `step_up_challenges`, `recovery_codes`.

Notable schema details:

- User primary keys are UUIDs; WebAuthn's stable user handle is `users.webauthn_user_id` (`BYTEA`).
- Credential public key is `credentials.public_key` (`BYTEA`); credential IDs are text; sign count is bigint.
- Challenges include `expires_at` and `used_at` for expiration and replay prevention.
- Database risk decisions are `allow`, `step_up`, `deny`; API responses map these to `ALLOW`, `STEP_UP`, `BLOCK`.
- `sessions.refresh_token_hash` and `sessions.expires_at` are required.
- `login_attempts.ip_address` is required and uses PostgreSQL `INET`.

The device-trust migration records explainable score snapshots and device lifecycle/security events. The adaptive-security migration adds a default active policy and immutable policy snapshots. Apply migrations in order with `psql -v ON_ERROR_STOP=1 -f <migration.sql>`. Matching `.down.sql` scripts remove only migration-owned tables; rollback discards records written to those added tables after migration.

The local PostgreSQL service responds, but listing databases requires a password. No schema import or data mutation has been performed.
