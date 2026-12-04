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
- `POST /auth/step-up/passkey/verify` — verify a second Passkey assertion and create a session after STEP_UP.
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

## Risk Engine V4 (legacy v2 API fields retained)

- `POST /risk/evaluate` — evaluate and persist a pending login attempt with a linked `risk_assessment`.
- `POST /risk/chat` — answer a user's FIDO2/security question using Gemini and up to 12 prior chat messages. Before each reply, the backend queries a bounded security snapshot scoped to the authenticated user's own account: account status, Passkey counts, device count, recent sessions, real login attempts/risk results, and security-alert summaries. Admin role does not broaden this chat scope. Passwords, credential material, recovery codes, tokens, usernames/emails, raw IP addresses, and browser/user-agent data are not sent. Risk score, level, action and explanation from the latest real assessment are also supplied when available. Configure `GEMINI_API_KEY` on the backend to enable AI replies.

Login verification evaluates Risk Engine V4 after WebAuthn verification and returns the direct sum of awarded rule points (0–95 maximum) with a `risk_v2` breakdown. The five scored groups are DEVICE 20, NETWORK 25, LOCATION 15, BEHAVIOR 25, and ACCOUNT 10. Gemini contributes 0 points and cannot choose the login action. The breakdown includes group totals, triggered Rule IDs, AI status, and config version. Scores 0–29 ALLOW, 30–64 STEP_UP, and 65–95 BLOCK; verified Security Gate failures always BLOCK. OBSERVE remains the default and records recommendations while allowing non-hard-block logins.

Gemini receives minimized server-derived evidence after the result is committed and returns an asynchronous advisory explanation for administrator views. It contributes zero points and cannot change the saved score or decision. The backend rejects evidence IDs that were not provided. Timeout, provider error, invalid output, or low confidence is recorded as AI status; deterministic rules still decide. Missing telemetry remains UNKNOWN and does not trigger a rule. `PATCH /admin/risk-engine-v2/config` validates the fixed V4 scoring weights, caps, and thresholds plus operational settings; every change is versioned and audited.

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
- `GET /security/overview` — owned devices, Risk Engine V2 results and lifecycle state.
- `GET /security/devices/{device_id}` — owned Device DNA, credential/session links and activity.
- `PATCH /security/devices/{device_id}` — rename an owned device.
- `GET /security/behavioral-analysis` and `GET /security/recommendations` — account-scoped analysis and lifecycle recommendations.
- `POST /security/lockdown` — revoke owned-device or account sessions and active Passkeys.

## Admin

Every route checks `role == admin` in the backend.

- `GET /admin/dashboard` — live user, passkey, session, risk and alert metrics.
- `GET /admin/users` — search/paginate users.
- `PATCH /admin/users/{user_id}/status` — change status and revoke sessions when locked/disabled.
- `GET /admin/risk-policies` — list policies.
- `PATCH /admin/risk-policies/{policy_id}` — update policy fields without changing schema.
- `GET /admin/risk-engine-v2/config` and `PATCH /admin/risk-engine-v2/config` — read or update the only login scoring configuration.
- `GET /admin/risk-engine-v2/history` — immutable Risk Engine V2 configuration snapshots.
- `GET /admin/risk-policies` — operational login protection settings, not scoring thresholds.
- `GET /admin/audit-logs` — paged audit events.
- `GET /admin/risk-assessments` — recent assessments for review.
- `POST /admin/risk-feedback` — save legitimate/fraud feedback.
- `GET /admin/ai-models` — list model metadata.
- `POST /admin/ai-models` — register model metadata; this does not upload or train a model.

## Token and error behavior

Session bearer tokens are returned once after ALLOW or a valid second Passkey assertion; the database stores only their HMAC-SHA-256 hashes in `sessions.refresh_token_hash`. Recovery-code values are stored as keyed hashes. A logout request must carry the current token and matching `session_id`.

Errors use `{success, message, error_code, details}`. AI analysis uses `GEMINI AI` and does not decide access by itself.
