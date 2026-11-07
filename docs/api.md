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

## Risk and tester

- `POST /risk/evaluate` — evaluate and persist a pending login attempt with a linked `risk_assessment`.
- `POST /risk/chat` — answer a user's FIDO2/security question using Gemini and up to 12 prior chat messages. Risk score, level, action and explanation can optionally be included as context; account identifiers, IP address and browser data are not sent. Configure `GEMINI_API_KEY` on the backend to enable AI replies.
- `POST /tester/simulate` — retired; returns HTTP 410. Simulated assessment is not accepted in the production login flow.

Login verification calls Gemini after FIDO2 verification. Gemini returns a score and explanation; the backend policy engine chooses the action. ALLOW creates a session, STEP_UP issues a second Passkey challenge, and BLOCK creates an alert without a session. API action `BLOCK` maps to database enum `deny`.

Gemini receives minimized authentication signals (known-device flag, recent failed-attempt count, UTC login hour, and challenge duration). The backend adaptive policy also checks Device Trust Score and applies configured actions. Gemini unavailability fails closed with `503`; there is no mock fallback.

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
- `GET /security/overview` — owned devices, trust scores and lifecycle state.
- `GET /security/devices/{device_id}` — owned Device DNA, credential/session links and activity.
- `PATCH /security/devices/{device_id}` — rename an owned device.
- `GET /security/devices/{device_id}/trust-score` — explainable score and evidence factors.
- `GET /security/devices/{device_id}/trust-history` — saved score snapshots.
- `GET /security/behavioral-analysis` and `GET /security/recommendations` — account-scoped analysis and lifecycle recommendations.
- `GET /security/trust-graph` — account-scoped device nodes.
- `POST /security/lockdown` — revoke owned-device or account sessions and active Passkeys.

## Admin

Every route checks `role == admin` in the backend.

- `GET /admin/dashboard` — live user, passkey, session, risk and alert metrics.
- `GET /admin/security-dashboard` — aggregated trusted, suspicious and inactive device metrics.
- `POST /admin/security-alerts/{alert_id}/approve-device` — approve a pending Gemini MEDIUM-risk device; the user must retry Passkey login.
- `GET /admin/users` — search/paginate users.
- `PATCH /admin/users/{user_id}/status` — change status and revoke sessions when locked/disabled.
- `GET /admin/risk-policies` — list policies.
- `PATCH /admin/risk-policies/{policy_id}` — update policy fields without changing schema.
- `GET /admin/device-trust-policies` and `PATCH /admin/device-trust-policies/{policy_id}` — manage adaptive trust and risk thresholds/actions.
- `GET /admin/device-trust-policies/history` — immutable policy change snapshots.
- `GET /admin/audit-logs` — paged audit events.
- `GET /admin/risk-assessments` — recent assessments for review.
- `POST /admin/risk-feedback` — save legitimate/fraud feedback.
- `GET /admin/ai-models` — list model metadata.
- `POST /admin/ai-models` — register model metadata; this does not upload or train a model.

## Token and error behavior

Session bearer tokens are returned once after ALLOW or a valid second Passkey assertion; the database stores only their HMAC-SHA-256 hashes in `sessions.refresh_token_hash`. Recovery-code values are stored as keyed hashes. A logout request must carry the current token and matching `session_id`.

Errors use `{success, message, error_code, details}`. AI analysis uses `GEMINI AI` and does not decide access by itself.
