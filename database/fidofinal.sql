-- ============================================================
-- ERD FINAL - FIDO2 / PASSKEY + AI RISK ASSESSMENT
-- Use to IMPORT into drawDB
-- PostgreSQL-oriented DDL
-- 16 TABLES
-- ============================================================
/*
 TABLE
Identity : Manage identity and authentication info
 +-- users: Users
 +-- devices : Devices / Browsers
 +-- credentials : Database only stores public key, not private key. Stores Passkey/WebAuthn credential info.
 +-- webauthn_challenges : Stores temporary challenges created during WebAuthn registration or login.
 +-- email_verification_tokens : Email verification tokens

Authentication: Login process & sessions
 +-- login_attempts: Records every login attempt by a user or entity.
 +-- step_up_challenges: Stores challenges created when the system requires additional authentication.
 +-- sessions: Stores successfully established login sessions.
 +-- recovery_codes: Stores backup codes for account recovery when primary auth method is unavailable.

AI / Risk: Risk assessment
 +-- ai_models: Manages AI model versions used for login risk assessment.
 +-- risk_policies: Defines what the system should do based on risk level.
 +-- risk_assessments: Stores AI assessment results for a specific login attempt.
 +-- user_behavior_profiles: Stores common login behavior characteristics for each user as input for risk assessment.

Security / Monitoring: Monitoring & feedback
 +-- security_alerts: Stores alerts detected by the system.
 +-- risk_feedback: Stores actual labels/human review of risk assessment results.
 +-- audit_logs: Records important actions related to security and system administration.
*/

-- =========================
-- ENUM TYPES
-- =========================
CREATE TYPE user_role AS ENUM ('user', 'admin');
CREATE TYPE user_status AS ENUM ('pending', 'active', 'locked', 'disabled');
CREATE TYPE credential_status AS ENUM ('active', 'revoked');
CREATE TYPE authenticator_attachment AS ENUM ('platform', 'cross-platform');
CREATE TYPE challenge_type AS ENUM ('registration', 'authentication');
CREATE TYPE auth_method AS ENUM ('passkey', 'email_otp', 'recovery_code');
CREATE TYPE attempt_status AS ENUM ('pending', 'success', 'failed', 'step_up_required', 'blocked');
CREATE TYPE risk_level AS ENUM ('low', 'medium', 'high');
CREATE TYPE risk_decision AS ENUM ('allow', 'step_up', 'deny');
CREATE TYPE step_up_status AS ENUM ('pending', 'verified', 'failed', 'expired');
CREATE TYPE model_status AS ENUM ('training', 'active', 'archived');
CREATE TYPE alert_severity AS ENUM ('info', 'warning', 'critical');
CREATE TYPE alert_type AS ENUM (
    'new_device',
    'impossible_travel',
    'high_risk_login',
    'brute_force',
    'passkey_added',
    'passkey_revoked',
    'recovery_used',
    'account_locked'
);
CREATE TYPE feedback_label AS ENUM ('legitimate', 'fraud');

-- =========================
-- 1. USERS
-- =========================
CREATE TABLE users (
    id UUID PRIMARY KEY,
    username VARCHAR(50) NOT NULL UNIQUE,
    email VARCHAR(255) NOT NULL UNIQUE,
    display_name VARCHAR(100) NOT NULL,
    webauthn_user_id BYTEA NOT NULL UNIQUE,
    role user_role NOT NULL DEFAULT 'user',
    status user_status NOT NULL DEFAULT 'pending',
    email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    failed_attempts INT NOT NULL DEFAULT 0,
    locked_until TIMESTAMPTZ,
    last_login_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- =========================
-- 2. DEVICES
-- =========================
CREATE TABLE devices (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL,
    fingerprint_hash CHAR(64) NOT NULL,
    device_name VARCHAR(100),
    device_type VARCHAR(20),
    os VARCHAR(50),
    browser VARCHAR(50),
    is_trusted BOOLEAN NOT NULL DEFAULT FALSE,
    login_count INT NOT NULL DEFAULT 0,
    last_ip INET,
    last_country CHAR(2),
    first_seen_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_devices_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE,

    CONSTRAINT uq_device_per_user
        UNIQUE (user_id, fingerprint_hash)
);

-- =========================
-- 3. CREDENTIALS / PASSKEYS
-- =========================
CREATE TABLE credentials (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL,
    registered_device_id UUID,
    credential_id TEXT NOT NULL UNIQUE,
    public_key BYTEA NOT NULL,
    sign_count BIGINT NOT NULL DEFAULT 0,
    transports TEXT[] NOT NULL DEFAULT '{}',
    aaguid UUID,
    attachment authenticator_attachment,
    credential_device_type VARCHAR(20) NOT NULL,
    backup_eligible BOOLEAN NOT NULL DEFAULT FALSE,
    backup_state BOOLEAN NOT NULL DEFAULT FALSE,
    attestation_format VARCHAR(30),
    nickname VARCHAR(100),
    status credential_status NOT NULL DEFAULT 'active',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_used_at TIMESTAMPTZ,
    revoked_at TIMESTAMPTZ,

    CONSTRAINT fk_credentials_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE,

    CONSTRAINT fk_credentials_device
        FOREIGN KEY (registered_device_id) REFERENCES devices(id)
        ON DELETE SET NULL
);

-- =========================
-- 4. WEBAUTHN CHALLENGES
-- =========================
CREATE TABLE webauthn_challenges (
    id UUID PRIMARY KEY,
    user_id UUID,
    challenge TEXT NOT NULL UNIQUE,
    type challenge_type NOT NULL,
    ip_address INET,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ,

    CONSTRAINT fk_challenges_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE
);

-- =========================
-- 5. EMAIL VERIFICATION TOKENS
-- =========================
CREATE TABLE email_verification_tokens (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL,
    token_hash CHAR(64) NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_email_tokens_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE
);

-- =========================
-- 6. AI MODELS
-- =========================
CREATE TABLE ai_models (
    id UUID PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    version VARCHAR(30) NOT NULL,
    algorithm VARCHAR(50) NOT NULL,
    artifact_path TEXT NOT NULL,
    feature_schema JSONB NOT NULL,
    metrics JSONB,
    training_samples INT,
    status model_status NOT NULL DEFAULT 'training',
    trained_at TIMESTAMPTZ,
    activated_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT uq_model_version UNIQUE (name, version)
);

-- =========================
-- 7. RISK POLICIES
-- =========================
CREATE TABLE risk_policies (
    id UUID PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    allow_threshold NUMERIC(4,3) NOT NULL DEFAULT 0.300,
    deny_threshold NUMERIC(4,3) NOT NULL DEFAULT 0.700,
    max_failed_attempts INT NOT NULL DEFAULT 5,
    lockout_minutes INT NOT NULL DEFAULT 15,
    step_up_methods auth_method[] NOT NULL DEFAULT '{}',
    otp_ttl_seconds INT NOT NULL DEFAULT 300,
    session_ttl_minutes INT NOT NULL DEFAULT 480,
    blocked_countries CHAR(2)[] NOT NULL DEFAULT '{}',
    is_active BOOLEAN NOT NULL DEFAULT FALSE,
    updated_by UUID,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_risk_policies_updated_by
        FOREIGN KEY (updated_by) REFERENCES users(id)
        ON DELETE SET NULL
);

-- =========================
-- 8. LOGIN ATTEMPTS
-- =========================
CREATE TABLE login_attempts (
    id UUID PRIMARY KEY,
    user_id UUID,
    username_input VARCHAR(255),
    method auth_method NOT NULL DEFAULT 'passkey',
    status attempt_status NOT NULL DEFAULT 'pending',
    credential_id UUID,
    device_id UUID,
    ip_address INET NOT NULL,
    user_agent TEXT,
    country_code CHAR(2),
    city VARCHAR(100),
    latitude NUMERIC(8,5),
    longitude NUMERIC(8,5),
    failure_reason VARCHAR(100),
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at TIMESTAMPTZ,

    CONSTRAINT fk_attempts_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE SET NULL,

    CONSTRAINT fk_attempts_credential
        FOREIGN KEY (credential_id) REFERENCES credentials(id)
        ON DELETE SET NULL,

    CONSTRAINT fk_attempts_device
        FOREIGN KEY (device_id) REFERENCES devices(id)
        ON DELETE SET NULL
);

-- =========================
-- 9. RISK ASSESSMENTS
-- =========================
CREATE TABLE risk_assessments (
    id UUID PRIMARY KEY,
    login_attempt_id UUID NOT NULL UNIQUE,
    model_id UUID,
    policy_id UUID,
    risk_score NUMERIC(5,4) NOT NULL,
    risk_level risk_level NOT NULL,
    decision risk_decision NOT NULL,
    features JSONB NOT NULL,
    explanation JSONB,
    latency_ms INT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_assessments_login_attempt
        FOREIGN KEY (login_attempt_id) REFERENCES login_attempts(id)
        ON DELETE CASCADE,

    CONSTRAINT fk_assessments_model
        FOREIGN KEY (model_id) REFERENCES ai_models(id)
        ON DELETE SET NULL,

    CONSTRAINT fk_assessments_policy
        FOREIGN KEY (policy_id) REFERENCES risk_policies(id)
        ON DELETE SET NULL
);

-- =========================
-- 10. STEP-UP CHALLENGES
-- =========================
CREATE TABLE step_up_challenges (
    id UUID PRIMARY KEY,
    login_attempt_id UUID NOT NULL,
    user_id UUID NOT NULL,
    method auth_method NOT NULL,
    code_hash CHAR(64) NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    max_attempts INT NOT NULL DEFAULT 3,
    status step_up_status NOT NULL DEFAULT 'pending',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMPTZ NOT NULL,
    verified_at TIMESTAMPTZ,

    CONSTRAINT fk_stepup_login_attempt
        FOREIGN KEY (login_attempt_id) REFERENCES login_attempts(id)
        ON DELETE CASCADE,

    CONSTRAINT fk_stepup_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE
);

-- =========================
-- 11. SESSIONS
-- =========================
CREATE TABLE sessions (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL,
    login_attempt_id UUID,
    device_id UUID,
    credential_id UUID,
    refresh_token_hash CHAR(64) NOT NULL UNIQUE,
    ip_address INET,
    user_agent TEXT,
    risk_level risk_level,
    step_up_completed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_active_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    revoked_reason VARCHAR(100),

    CONSTRAINT fk_sessions_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE,

    CONSTRAINT fk_sessions_login_attempt
        FOREIGN KEY (login_attempt_id) REFERENCES login_attempts(id)
        ON DELETE SET NULL,

    CONSTRAINT fk_sessions_device
        FOREIGN KEY (device_id) REFERENCES devices(id)
        ON DELETE SET NULL,

    CONSTRAINT fk_sessions_credential
        FOREIGN KEY (credential_id) REFERENCES credentials(id)
        ON DELETE SET NULL
);

-- =========================
-- 12. RECOVERY CODES
-- =========================
CREATE TABLE recovery_codes (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL,
    code_hash CHAR(64) NOT NULL,
    used_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_recovery_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE,

    CONSTRAINT uq_recovery_code
        UNIQUE (user_id, code_hash)
);

-- =========================
-- 13. USER BEHAVIOR PROFILES
-- =========================
CREATE TABLE user_behavior_profiles (
    user_id UUID PRIMARY KEY,
    usual_countries CHAR(2)[] NOT NULL DEFAULT '{}',
    usual_login_hours SMALLINT[] NOT NULL DEFAULT '{}',
    total_success INT NOT NULL DEFAULT 0,
    total_failed INT NOT NULL DEFAULT 0,
    avg_logins_per_day NUMERIC(6,2) NOT NULL DEFAULT 0,
    last_login_country CHAR(2),
    last_login_lat NUMERIC(8,5),
    last_login_lon NUMERIC(8,5),
    last_login_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_behavior_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE
);

-- =========================
-- 14. SECURITY ALERTS
-- =========================
CREATE TABLE security_alerts (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL,
    risk_assessment_id UUID,
    type alert_type NOT NULL,
    severity alert_severity NOT NULL,
    message TEXT NOT NULL,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    resolved_at TIMESTAMPTZ,

    CONSTRAINT fk_alerts_user
        FOREIGN KEY (user_id) REFERENCES users(id)
        ON DELETE CASCADE,

    CONSTRAINT fk_alerts_assessment
        FOREIGN KEY (risk_assessment_id) REFERENCES risk_assessments(id)
        ON DELETE SET NULL
);

-- =========================
-- 15. RISK FEEDBACK
-- =========================
CREATE TABLE risk_feedback (
    id UUID PRIMARY KEY,
    risk_assessment_id UUID NOT NULL,
    labeled_by UUID,
    label feedback_label NOT NULL,
    note TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_feedback_assessment
        FOREIGN KEY (risk_assessment_id) REFERENCES risk_assessments(id)
        ON DELETE CASCADE,

    CONSTRAINT fk_feedback_reviewer
        FOREIGN KEY (labeled_by) REFERENCES users(id)
        ON DELETE SET NULL,

    CONSTRAINT uq_feedback_per_reviewer
        UNIQUE (risk_assessment_id, labeled_by)
);

-- =========================
-- 16. AUDIT LOGS
-- =========================
CREATE TABLE audit_logs (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    actor_id UUID,
    action VARCHAR(60) NOT NULL,
    entity_type VARCHAR(40),
    entity_id TEXT,
    ip_address INET,
    details JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_audit_actor
        FOREIGN KEY (actor_id) REFERENCES users(id)
        ON DELETE SET NULL
);

-- ============================================================
-- INDEXES: Not required for ERD but kept to show design
-- ============================================================
CREATE INDEX idx_devices_user ON devices(user_id);
CREATE INDEX idx_credentials_user ON credentials(user_id);
CREATE INDEX idx_challenges_user ON webauthn_challenges(user_id);
CREATE INDEX idx_attempts_user_time ON login_attempts(user_id, created_at);
CREATE INDEX idx_attempts_ip_time ON login_attempts(ip_address, created_at);
CREATE INDEX idx_assessments_login ON risk_assessments(login_attempt_id);
CREATE INDEX idx_assessments_model ON risk_assessments(model_id);
CREATE INDEX idx_assessments_policy ON risk_assessments(policy_id);
CREATE INDEX idx_stepup_login ON step_up_challenges(login_attempt_id);
CREATE INDEX idx_sessions_user ON sessions(user_id);
CREATE INDEX idx_recovery_user ON recovery_codes(user_id);
CREATE INDEX idx_alerts_user ON security_alerts(user_id);
CREATE INDEX idx_feedback_assessment ON risk_feedback(risk_assessment_id);
CREATE INDEX idx_audit_actor ON audit_logs(actor_id);