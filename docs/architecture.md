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

Verified login flows use `app.services.login_risk_v2` to construct server-derived evidence and `GeminiRiskScorer` to produce the primary V4.1 score. Gemini selects rules and returns group totals within DEVICE 20, NETWORK 25, LOCATION 15, BEHAVIOR 25, and ACCOUNT 15 caps (100 total), plus its recommendation and rationale. The backend validates rule support, totals, caps, and 0–29 ALLOW, 30–64 STEP_UP, and 65–100 BLOCK bands without substituting a deterministic score. OBSERVE is the default: score bands recommend an outcome but do not deny a login. WebAuthn Security Gate failures, locked accounts, and a confirmed blacklisted IP combined with a new location remain hard blocks. Gemini scoring failure blocks login without a fallback score.

Decision bands and rule weights are fixed; missing telemetry stays unknown. The assessment JSONB stores Gemini's rule factors, score, recommendation, actual outcome, telemetry coverage, and rationale. The active configuration and audit history live in standalone `risk_engine_v2_policies` tables; older device-trust and adaptive scoring implementations are retired. `/admin/risk-engine-v2/config` keeps fixed weights/caps/thresholds and OBSERVE mode while validating and auditing operational settings. The configured velocity window also backs actual passkey options rate limiting.

## Source of truth

`database/fidofinal.sql` is the complete PostgreSQL schema source: types, tables, columns, constraints, indexes, and later account, notification, email, and risk-engine objects. SQLAlchemy models must map to this file. Schema creation and seed operations are kept separate from application startup. The schema file intentionally excludes account rows, seed data, and sequence values.
