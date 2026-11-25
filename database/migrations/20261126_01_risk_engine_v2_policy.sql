BEGIN;

CREATE TABLE IF NOT EXISTS risk_engine_v2_policies (
    id UUID PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    config JSONB NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_risk_engine_v2_one_active
    ON risk_engine_v2_policies (is_active) WHERE is_active = TRUE;

CREATE TABLE IF NOT EXISTS risk_engine_v2_policy_history (
    id UUID PRIMARY KEY,
    policy_id UUID NOT NULL REFERENCES risk_engine_v2_policies(id) ON DELETE CASCADE,
    actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
    snapshot JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS ix_risk_engine_v2_policy_history_policy_id
    ON risk_engine_v2_policy_history(policy_id);

WITH ranked_legacy_policies AS (
    SELECT *,
           row_number() OVER (
               ORDER BY is_active DESC, updated_at DESC, created_at DESC, id
           ) AS seed_order
    FROM device_trust_policies
)
INSERT INTO risk_engine_v2_policies (id, name, config, is_active, updated_by, created_at, updated_at)
SELECT id, name || ' · Risk Engine V2',
       COALESCE(NULLIF(scoring_config->'risk_engine_v2', 'null'::jsonb), '{"version":"risk-v2.0.0","enabled":true,"ai_enabled":true,"ai_max_points":5,"ai_timeout_seconds":4,"ai_min_confidence":0.35,"velocity_window_seconds":600,"network_failed_threshold":5,"category_caps":{"AUTHENTICATION":20,"DEVICE":20,"NETWORK":20,"LOCATION":15,"BEHAVIOR":15,"SESSION":5,"AI_ANOMALY":5},"thresholds":{"allow_max":19,"monitor_max":39,"step_up_max":69},"rules":{}}'::jsonb),
       (is_active AND seed_order = 1), updated_by, created_at, updated_at
FROM ranked_legacy_policies
ON CONFLICT (id) DO NOTHING;

INSERT INTO risk_engine_v2_policies (id, name, config)
SELECT '00000000-0000-0000-0000-000000000002'::uuid, 'Default Risk Engine V2',
       '{"version":"risk-v2.0.0","enabled":true,"ai_enabled":true,"ai_max_points":5,"ai_timeout_seconds":4,"ai_min_confidence":0.35,"velocity_window_seconds":600,"network_failed_threshold":5,"category_caps":{"AUTHENTICATION":20,"DEVICE":20,"NETWORK":20,"LOCATION":15,"BEHAVIOR":15,"SESSION":5,"AI_ANOMALY":5},"thresholds":{"allow_max":19,"monitor_max":39,"step_up_max":69},"rules":{}}'::jsonb
WHERE NOT EXISTS (SELECT 1 FROM risk_engine_v2_policies WHERE is_active)
ON CONFLICT (id) DO NOTHING;

INSERT INTO risk_engine_v2_policy_history (id, policy_id, actor_id, snapshot, created_at)
SELECT history.id, policy.id, history.actor_id,
       jsonb_build_object(
           'name', policy.name,
           'config', NULLIF(history.snapshot->'risk_engine_v2_config', 'null'::jsonb)
       ),
       history.created_at
FROM security_policy_history AS history
JOIN risk_engine_v2_policies AS policy ON policy.id = history.policy_id
WHERE history.snapshot ? 'risk_engine_v2_config'
ON CONFLICT (id) DO NOTHING;

COMMIT;
