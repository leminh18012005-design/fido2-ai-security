-- Additive FidoGuard device trust history. Existing data and tables are untouched.
BEGIN;

CREATE TABLE device_trust_scores (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id UUID NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
    score SMALLINT NOT NULL CHECK (score BETWEEN 0 AND 100),
    level VARCHAR(24) NOT NULL CHECK (level IN ('high', 'moderate', 'low', 'critical')),
    confidence NUMERIC(4,3) NOT NULL CHECK (confidence BETWEEN 0 AND 1),
    factors JSONB NOT NULL,
    calculated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX ix_device_trust_scores_owner_device_time
    ON device_trust_scores (user_id, device_id, calculated_at DESC);

CREATE TABLE device_security_events (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id UUID NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
    event_type VARCHAR(40) NOT NULL,
    details JSONB NOT NULL DEFAULT '{}'::jsonb,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX ix_device_security_events_owner_device_time
    ON device_security_events (user_id, device_id, occurred_at DESC);

COMMIT;
