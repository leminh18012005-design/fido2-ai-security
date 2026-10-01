# API reference

FastAPI publishes schemas and interactive examples at `/docs` and `/redoc` while the backend is running.

## Health

- `GET /health` — process status.
- `GET /health/database` — safe PostgreSQL connectivity check.

## Authentication and account

- `POST /auth/users` — create user metadata and return one plaintext recovery code once.
- `POST /auth/passkey/register/options` — create and persist a five-minute registration challenge.
- `POST /auth/passkey/register/verify` — verify WebAuthn and store credential public-key data.
- `POST /auth/passkey/add/options` — authenticated additional-passkey options.
- `POST /auth/passkey/add/verify` — authenticated additional-passkey verification.
- `POST /auth/passkey/login/options` — issue authentication options by `user_id` or username/email.
- `POST /auth/passkey/login/verify` — verify FIDO2, record attempt, evaluate risk, and apply ALLOW/STEP_UP/BLOCK.
- `POST /auth/step-up/verify` — verify OTP and create a session after successful step-up.
- `POST /auth/recovery` — consume a recovery code and return registration options; this does not create a session.
- `POST /auth/passkey/logout` — revoke the current bearer-token session.
- `GET /auth/me` — current authenticated user's profile.

Required contract paths remain exactly:

- `POST /auth/passkey/register/options`
- `POST /auth/passkey/register/verify`
- `POST /auth/passkey/login/options`
- `POST /auth/passkey/login/verify`
- `POST /auth/passkey/logout`
- `POST /risk/evaluate`

Initial admin registration uses `/auth/passkey/register/options` with `username: "admin"` and `setup_token`. Set `ADMIN_SETUP_TOKEN` in `backend/.env`. That option is accepted only until an admin passkey exists; later enrollment requires an authenticated session.

## Risk and tester

- `POST /risk/evaluate` — evaluate and persist a pending login attempt with a linked `risk_assessment`.
- `POST /tester/simulate` — record a LOW/MEDIUM/HIGH/CUSTOM mock scenario as `is_simulated=true`; it never creates a session.

Login verification calls the same `RiskEngine` interface after FIDO2 verification. Only ALLOW creates a session immediately; STEP_UP creates a hashed OTP challenge and creates the session after correct OTP verification; BLOCK creates an alert and no session. API action `BLOCK` maps to database enum `deny`.

## User security

All routes in this section require a valid bearer token and are scoped to the signed-in user.

- `GET /dashboard` — user security counts.
- `GET /auth/passkeys` — list passkeys.
- `PATCH /auth/passkeys/{credential_id}` — rename a passkey.
- `DELETE /auth/passkeys/{credential_id}` — revoke a passkey (soft revoke).
- `GET /devices` — list devices.
- `PATCH /devices/{device_id}/trust` — trust/untrust a device.
- `DELETE /devices/{device_id}` — revoke that device's active sessions.
- `GET /sessions` — list sessions.
- `DELETE /sessions/{session_id}` — revoke a session.
- `POST /sessions/logout-all` — revoke every session for the current user.
- `GET /security/login-history` — recent login attempts and risk results.
- `GET /security/alerts` — current user's alerts.
- `PATCH /security/alerts/{alert_id}/read` — mark an alert as read.

## Admin

Every route checks `role == admin` in the backend.

- `GET /admin/dashboard` — live user, passkey, session, risk and alert metrics.
- `GET /admin/users` — search/paginate users.
- `PATCH /admin/users/{user_id}/status` — change status and revoke sessions when locked/disabled.
- `GET /admin/risk-policies` — list policies.
- `PATCH /admin/risk-policies/{policy_id}` — update policy fields without changing schema.
- `GET /admin/audit-logs` — paged audit events.
- `GET /admin/risk-assessments` — recent assessments for review.
- `POST /admin/risk-feedback` — save legitimate/fraud feedback.
- `GET /admin/ai-models` — list model metadata.
- `POST /admin/ai-models` — register model metadata; this does not upload or train a model.

## Token and error behavior

Session bearer tokens are returned once after ALLOW or a valid step-up; the database stores only their HMAC-SHA-256 hashes in `sessions.refresh_token_hash`. OTP and recovery-code values are also stored as keyed hashes. A logout request must carry the current token and matching `session_id`.

Errors use `{success, message, error_code, details}`. The mock endpoint is explicitly labeled `DEMO / MOCK AI`; no real model is claimed.
