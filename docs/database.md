# Database notes

The application maps to the complete schema in `database/fidofinal.sql`. It does not run DDL automatically at startup. For a new, empty database, load that file once; it is not idempotent and must not be applied over an existing schema.

Authentication tables include `users`, `devices`, `credentials`, `webauthn_challenges`, `login_attempts`, and `sessions`. Risk and security data is stored in `risk_assessments`, `risk_policies`, `security_alerts`, `risk_feedback`, and `audit_logs`.

Notable schema details:

- User primary keys are UUIDs; WebAuthn's stable user handle is `users.webauthn_user_id` (`BYTEA`).
- Credential public key is `credentials.public_key` (`BYTEA`); credential IDs are text; sign count is bigint.
- Challenges include `expires_at` and `used_at` for expiration and replay prevention.
- Database risk decisions are `allow`, `step_up`, `deny`; API responses map these to `ALLOW`, `STEP_UP`, `BLOCK`.
- `sessions.refresh_token_hash` and `sessions.expires_at` are required.
- `login_attempts.ip_address` is required and uses PostgreSQL `INET`.

## Risk Engine V2 data

`risk_assessments.features` and `risk_assessments.explanation` store each V2 score, rule factors, signal snapshot, Gemini status, decision, and config version. `risk_engine_v2_policies` stores the active standalone V2 configuration; `risk_engine_v2_policy_history` stores its immutable change history.

The consolidated schema includes the Risk Engine V2 policy tables and their indexes. Historical device-trust/adaptive-scoring tables and columns remain in the schema for compatibility with stored history; current application code no longer maps or reads their scoring values. The schema contains no account rows or seed data.
