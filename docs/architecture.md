# Architecture

## Current implementation boundary

The application uses one React/Vite frontend and one FastAPI backend. The backend talks directly to the existing PostgreSQL schema with synchronous SQLAlchemy. WebAuthn operations belong in a dedicated service, while risk decisions go through a `RiskEngine` interface so the mock can later be replaced without changing login orchestration.

## Authentication decision order

```text
WebAuthn verification -> login_attempt -> risk evaluation -> decision
  ALLOW    -> create session
  STEP_UP  -> create OTP challenge; create session only after OTP verification
  BLOCK    -> record alert/audit event; no session
```

The API action `BLOCK` maps to database enum value `deny`. Database names and enums remain unchanged.

The login handler verifies WebAuthn first, creates a `login_attempt`, calls the configured `RiskEngine`, and persists `risk_assessments`. Only an ALLOW decision creates a session at that point. STEP_UP creates a hashed OTP challenge; its verification endpoint creates the session only after a correct, unexpired OTP. BLOCK writes an alert and audit row without a session.

## Risk Engine V4 (legacy v2 API and storage names)

Verified login flows use `app.services.login_risk_v2` to construct server-derived signals and `app.services.risk_v2` to produce deterministic, replayable rule results. The existing WebAuthn Security Gate rejects invalid signatures, expired/replayed challenges, and invalid credentials before scoring. V4 hard rules additionally block locked accounts and blacklisted IPs paired with a new location. These checks add no points. Risk V4 scores DEVICE, NETWORK, LOCATION, BEHAVIOR, and ACCOUNT with ceilings of 20, 25, 15, 25, and 10 points (95 total). Gemini is advisory-only, runs after the score is committed, and contributes zero. It receives minimized evidence, must return validated evidence IDs, and is visible only in administrator views; it cannot choose the action.

Decision thresholds are fixed: 0–29 ALLOW, 30–64 STEP_UP, and 65–95 BLOCK. The default remains OBSERVE: it records the recommended action while allowing non-hard-block cases. Security Gate failures and V4 hard rules still block and add no score points. Missing telemetry stays unknown. Category factors and AI status are persisted in assessment JSONB. The active configuration and audit history live in standalone `risk_engine_v2_policies` tables; older device-trust and adaptive scoring implementations are retired. `/admin/risk-engine-v2/config` validates and audits config changes. The configured velocity window also backs actual passkey options rate limiting.

## Source of truth

`database/fidofinal.sql` is the complete PostgreSQL schema source: types, tables, columns, constraints, indexes, and later account, notification, email, and risk-engine objects. SQLAlchemy models must map to this file. Schema creation and seed operations are kept separate from application startup. The schema file intentionally excludes account rows, seed data, and sequence values.
