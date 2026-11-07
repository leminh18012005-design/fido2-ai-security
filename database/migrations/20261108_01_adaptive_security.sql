-- Additive policy configuration and immutable policy history.
BEGIN;

CREATE TABLE device_trust_policies (
    id UUID PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    min_device_trust_score SMALLINT NOT NULL DEFAULT 40
        CHECK (min_device_trust_score BETWEEN 0 AND 100),
    low_trust_action VARCHAR(24) NOT NULL DEFAULT 'step_up'
        CHECK (low_trust_action IN ('step_up', 'revoke_sessions')),
    high_login_risk_threshold NUMERIC(5,4) NOT NULL DEFAULT 0.7000
        CHECK (high_login_risk_threshold BETWEEN 0 AND 1),
    high_risk_action VARCHAR(24) NOT NULL DEFAULT 'block'
        CHECK (high_risk_action IN ('block', 'step_up', 'revoke_sessions')),
    inactive_after_days SMALLINT NOT NULL DEFAULT 30
        CHECK (inactive_after_days BETWEEN 1 AND 3650),
    suspicious_drop_points SMALLINT NOT NULL DEFAULT 20
        CHECK (suspicious_drop_points BETWEEN 1 AND 100),
    is_active BOOLEAN NOT NULL DEFAULT FALSE,
    updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE UNIQUE INDEX uq_device_trust_policies_one_active
    ON device_trust_policies (is_active) WHERE is_active;

CREATE TABLE security_policy_history (
    id UUID PRIMARY KEY,
    policy_id UUID NOT NULL REFERENCES device_trust_policies(id) ON DELETE CASCADE,
    actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
    snapshot JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX ix_security_policy_history_policy_time
    ON security_policy_history (policy_id, created_at DESC);

INSERT INTO device_trust_policies (
    id, name, min_device_trust_score, low_trust_action,
    high_login_risk_threshold, high_risk_action,
    inactive_after_days, suspicious_drop_points, is_active
) VALUES (
    '7baf2af0-5a6d-4c79-bf82-9eaa496663a2', 'Default adaptive trust policy',
    40, 'step_up', 0.7000, 'block', 30, 20, TRUE
);
INSERT INTO security_policy_history (id, policy_id, actor_id, snapshot)
VALUES (
    'bf2ae260-1eca-4d79-a84d-e075e491f3eb',
    '7baf2af0-5a6d-4c79-bf82-9eaa496663a2', NULL,
    '{"name":"Default adaptive trust policy","min_device_trust_score":40,"low_trust_action":"step_up","high_login_risk_threshold":0.7,"high_risk_action":"block","inactive_after_days":30,"suspicious_drop_points":20,"is_active":true}'::jsonb
);

COMMIT;
