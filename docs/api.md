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
- `POST /auth/passkey/login/failure` — record a browser authenticator failure against its one-use challenge.
- `POST /auth/passkey/login/verify` — verify FIDO2, record attempt, evaluate risk, and apply ALLOW/STEP_UP/BLOCK.
- `POST /auth/step-up/passkey/verify` — verify a second Passkey assertion and create a session after STEP_UP.
- `POST /auth/recovery` — consume a recovery code and return registration options; this does not create a session.
- `POST /auth/passkey/logout` — revoke the current bearer-token session.
- `GET /auth/me` — current authenticated user's profile.

Required contract paths remain exactly:

- `POST /auth/passkey/register/options`
- `POST /auth/passkey/register/verify`
- `POST /auth/passkey/login/options`
- `POST /auth/passkey/login/failure`
- `POST /auth/passkey/login/verify`
- `POST /auth/passkey/logout`
- `POST /risk/evaluate`

Initial admin registration uses `/auth/passkey/register/options` with `username: "admin"` and `setup_token`. Set `ADMIN_SETUP_TOKEN` in `backend/.env`. That option is accepted only until an admin passkey exists; later enrollment requires an authenticated session.

## Risk Engine V4 (legacy v2 API fields retained)

- `POST /risk/evaluate` — evaluate and persist a pending login attempt with a linked `risk_assessment`.
- `POST /risk/chat` — answer a user's FIDO2/security question using Gemini and up to 12 prior chat messages. In addition to a bounded account snapshot, Gemini may call predefined read-only tools for the authenticated user's login history/summary, devices, Passkeys, sessions, and security alerts. Tool queries are parameter-bounded, exclude simulated logins, and always filter by the authenticated user; arbitrary SQL and cross-account queries are not available. Admin role does not broaden this chat scope. Passwords, credential material, recovery codes, tokens, usernames/emails, raw IP addresses, and browser/user-agent data are not sent. Risk score, level, action and explanation from the latest real assessment are also supplied when available. Configure `GEMINI_API_KEY` on the backend to enable AI replies.

After WebAuthn verification, Gemini scores server-observed evidence using the fixed V4.1 rules and five group caps: DEVICE 20, NETWORK 25, LOCATION 15, BEHAVIOR 25, and ACCOUNT 15. Gemini returns selected rules, group scores, total score, action band, and explanation. The backend validates evidence, points, caps, and bands; it does not substitute a deterministic score. Scores 0–29 recommend ALLOW, 30–64 recommend STEP_UP, and 65–100 recommend BLOCK. OBSERVE is the default, so score-band actions are recommendations; Security Gate failures, locked accounts, and a confirmed blacklisted IP combined with a new location still block. If Gemini is unavailable or returns an invalid score, login is blocked without a fallback score. Missing telemetry is unknown, not safe.

The signed-in user can see Gemini's score, group totals, triggered rules, evidence coverage, score-band recommendation, actual outcome, and scoring rationale in Security Center and the login result. `PATCH /admin/risk-engine-v2/config` keeps scoring weights, caps, thresholds, and OBSERVE mode fixed; operational settings remain versioned and audited.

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
