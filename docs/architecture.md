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

## Risk Engine V2

Verified login flows use `app.services.login_risk_v2` to construct server-derived signals and `app.services.risk_v2` to produce deterministic, replayable rule results. Authentication hard failures remain in the existing WebAuthn checks and are also recorded as hard-block assessments. The rule engine caps AUTHENTICATION, DEVICE, NETWORK, LOCATION, BEHAVIOR, and SESSION at 20/20/20/15/15/5 points (95 total). Gemini is an optional anomaly analyst with a 5 point cap: it receives minimized normalized signals, must return a validated schema and only known signal names, and cannot choose the action. Failure or low confidence adds zero points while deterministic scoring continues.

Decision thresholds are configurable: default 0–19 ALLOW, 20–39 MONITOR (proceed and audit), 40–69 STEP_UP, and 70–100 BLOCK. A confirmed hard-block signal always blocks. Missing telemetry stays unknown. Category factors and AI status are persisted in assessment JSONB. The active configuration and audit history live in standalone `risk_engine_v2_policies` tables; older device-trust and adaptive scoring implementations are retired. `/admin/risk-engine-v2/config` validates and audits config changes. The configured velocity window also backs actual passkey options rate limiting.

## Source of truth

`database/fidofinal.sql` defines all 16 tables, their columns, constraints, indexes and enum types. SQLAlchemy models must map to this DDL. Schema creation and seed operations are kept separate from application startup.
