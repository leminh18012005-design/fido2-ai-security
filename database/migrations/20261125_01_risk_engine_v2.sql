-- Hybrid deterministic-rule + optional AI risk configuration.
-- Additive JSONB change: assessment history remains in risk_assessments.features/explanation.
BEGIN;
UPDATE device_trust_policies
SET scoring_config = jsonb_set(
    COALESCE(scoring_config, '{}'::jsonb),
    '{risk_engine_v2}',
    '{"version":"risk-v2.0.0","enabled":true,"ai_enabled":true,"ai_max_points":5,"ai_timeout_seconds":4,"ai_min_confidence":0.35,"velocity_window_seconds":600,"network_failed_threshold":5,"category_caps":{"AUTHENTICATION":20,"DEVICE":20,"NETWORK":20,"LOCATION":15,"BEHAVIOR":15,"SESSION":5,"AI_ANOMALY":5},"thresholds":{"allow_max":19,"monitor_max":39,"step_up_max":69},"rules":{"AUTH_001":{"enabled":true,"points":0},"AUTH_002":{"enabled":true,"points":0},"AUTH_003":{"enabled":true,"points":0},"AUTH_004":{"enabled":true,"points":0},"AUTH_005":{"enabled":true,"points":0},"AUTH_006":{"enabled":true,"points":0},"AUTH_007":{"enabled":true,"points":0},"DEVICE_001":{"enabled":true,"points":0},"DEVICE_002":{"enabled":true,"points":10},"DEVICE_003":{"enabled":true,"points":3},"DEVICE_004":{"enabled":true,"points":10},"DEVICE_005":{"enabled":true,"points":20},"DEVICE_006":{"enabled":true,"points":0},"NETWORK_001":{"enabled":true,"points":0},"NETWORK_002":{"enabled":true,"points":5},"NETWORK_003":{"enabled":true,"points":5},"NETWORK_004":{"enabled":true,"points":15},"NETWORK_005":{"enabled":true,"points":20},"NETWORK_006":{"enabled":true,"points":10},"LOCATION_001":{"enabled":true,"points":0},"LOCATION_002":{"enabled":true,"points":5},"LOCATION_003":{"enabled":true,"points":10},"LOCATION_004":{"enabled":true,"points":15},"BEHAVIOR_001":{"enabled":true,"points":0},"BEHAVIOR_002":{"enabled":true,"points":5},"BEHAVIOR_003":{"enabled":true,"points":8},"BEHAVIOR_004":{"enabled":true,"points":12},"BEHAVIOR_005":{"enabled":true,"points":15},"SESSION_001":{"enabled":true,"points":0},"SESSION_002":{"enabled":true,"points":2},"SESSION_003":{"enabled":true,"points":5},"SESSION_004":{"enabled":true,"points":0},"AI_ANOMALY":{"enabled":true,"points":0}}}'::jsonb,
    true
)
WHERE NOT (COALESCE(scoring_config, '{}'::jsonb) ? 'risk_engine_v2');
COMMIT;
