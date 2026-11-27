--
-- PostgreSQL database dump
--

\restrict 5ctRQAubCHVa7q05YsxH05eJMNzVtR0OTDC70Cit5xHRF3vYvLtM1VNXU56AWhz

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

-- Started on 2026-11-25 19:59:54

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 904 (class 1247 OID 16478)
-- Name: alert_severity; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.alert_severity AS ENUM (
    'info',
    'warning',
    'critical'
);


ALTER TYPE public.alert_severity OWNER TO postgres;

--
-- TOC entry 907 (class 1247 OID 16486)
-- Name: alert_type; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.alert_type AS ENUM (
    'new_device',
    'impossible_travel',
    'high_risk_login',
    'brute_force',
    'passkey_added',
    'passkey_revoked',
    'recovery_used',
    'account_locked'
);


ALTER TYPE public.alert_type OWNER TO postgres;

--
-- TOC entry 889 (class 1247 OID 16432)
-- Name: attempt_status; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.attempt_status AS ENUM (
    'pending',
    'success',
    'failed',
    'step_up_required',
    'blocked'
);


ALTER TYPE public.attempt_status OWNER TO postgres;

--
-- TOC entry 886 (class 1247 OID 16424)
-- Name: auth_method; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.auth_method AS ENUM (
    'passkey',
    'email_otp',
    'recovery_code',
    'password',
    'google'
);


ALTER TYPE public.auth_method OWNER TO postgres;

--
-- TOC entry 880 (class 1247 OID 16412)
-- Name: authenticator_attachment; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.authenticator_attachment AS ENUM (
    'platform',
    'cross-platform'
);


ALTER TYPE public.authenticator_attachment OWNER TO postgres;

--
-- TOC entry 883 (class 1247 OID 16418)
-- Name: challenge_type; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.challenge_type AS ENUM (
    'registration',
    'authentication'
);


ALTER TYPE public.challenge_type OWNER TO postgres;

--
-- TOC entry 877 (class 1247 OID 16406)
-- Name: credential_status; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.credential_status AS ENUM (
    'active',
    'revoked'
);


ALTER TYPE public.credential_status OWNER TO postgres;

--
-- TOC entry 910 (class 1247 OID 16504)
-- Name: feedback_label; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.feedback_label AS ENUM (
    'legitimate',
    'fraud'
);


ALTER TYPE public.feedback_label OWNER TO postgres;

--
-- TOC entry 901 (class 1247 OID 16470)
-- Name: model_status; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.model_status AS ENUM (
    'training',
    'active',
    'archived'
);


ALTER TYPE public.model_status OWNER TO postgres;

--
-- TOC entry 895 (class 1247 OID 16452)
-- Name: risk_decision; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.risk_decision AS ENUM (
    'allow',
    'step_up',
    'deny'
);


ALTER TYPE public.risk_decision OWNER TO postgres;

--
-- TOC entry 892 (class 1247 OID 16444)
-- Name: risk_level; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.risk_level AS ENUM (
    'low',
    'medium',
    'high'
);


ALTER TYPE public.risk_level OWNER TO postgres;

--
-- TOC entry 898 (class 1247 OID 16460)
-- Name: step_up_status; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.step_up_status AS ENUM (
    'pending',
    'verified',
    'failed',
    'expired'
);


ALTER TYPE public.step_up_status OWNER TO postgres;

--
-- TOC entry 871 (class 1247 OID 16391)
-- Name: user_role; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.user_role AS ENUM (
    'user',
    'admin'
);


ALTER TYPE public.user_role OWNER TO postgres;

--
-- TOC entry 874 (class 1247 OID 16396)
-- Name: user_status; Type: TYPE; Schema: public; Owner: postgres
--

CREATE TYPE public.user_status AS ENUM (
    'pending',
    'active',
    'locked',
    'disabled'
);


ALTER TYPE public.user_status OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- TOC entry 222 (class 1259 OID 16597)
-- Name: ai_models; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.ai_models (
    id uuid NOT NULL,
    name character varying(100) NOT NULL,
    version character varying(30) NOT NULL,
    algorithm character varying(50) NOT NULL,
    artifact_path text NOT NULL,
    feature_schema jsonb NOT NULL,
    metrics jsonb,
    training_samples integer,
    status public.model_status DEFAULT 'training'::public.model_status NOT NULL,
    trained_at timestamp with time zone,
    activated_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.ai_models OWNER TO postgres;

--
-- TOC entry 233 (class 1259 OID 16806)
-- Name: audit_logs; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.audit_logs (
    id bigint NOT NULL,
    actor_id uuid,
    action character varying(60) NOT NULL,
    entity_type character varying(40),
    entity_id text,
    ip_address inet,
    details jsonb,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.audit_logs OWNER TO postgres;

--
-- TOC entry 232 (class 1259 OID 16805)
-- Name: audit_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.audit_logs ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.audit_logs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 219 (class 1259 OID 16546)
-- Name: credentials; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.credentials (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    registered_device_id uuid,
    credential_id text NOT NULL,
    public_key bytea NOT NULL,
    sign_count bigint DEFAULT 0 NOT NULL,
    transports text[] DEFAULT '{}'::text[] NOT NULL,
    aaguid uuid,
    attachment public.authenticator_attachment,
    credential_device_type character varying(20) NOT NULL,
    backup_eligible boolean DEFAULT false NOT NULL,
    backup_state boolean DEFAULT false NOT NULL,
    attestation_format character varying(30),
    nickname character varying(100),
    status public.credential_status DEFAULT 'active'::public.credential_status NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    last_used_at timestamp with time zone,
    revoked_at timestamp with time zone
);


ALTER TABLE public.credentials OWNER TO postgres;

--
-- TOC entry 237 (class 1259 OID 16905)
-- Name: device_security_events; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.device_security_events (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    device_id uuid NOT NULL,
    event_type character varying(40) NOT NULL,
    details jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.device_security_events OWNER TO postgres;

--
-- TOC entry 234 (class 1259 OID 16836)
-- Name: device_trust_policies; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.device_trust_policies (
    id uuid NOT NULL,
    name character varying(100) NOT NULL,
    min_device_trust_score smallint DEFAULT 40 NOT NULL,
    low_trust_action character varying(24) DEFAULT 'step_up'::character varying NOT NULL,
    high_login_risk_threshold numeric(5,4) DEFAULT 0.7000 NOT NULL,
    high_risk_action character varying(24) DEFAULT 'block'::character varying NOT NULL,
    inactive_after_days smallint DEFAULT 30 NOT NULL,
    suspicious_drop_points smallint DEFAULT 20 NOT NULL,
    is_active boolean DEFAULT false NOT NULL,
    updated_by uuid,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    scoring_config jsonb DEFAULT '{"version": 1, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}'::jsonb NOT NULL,
    CONSTRAINT device_trust_policies_high_login_risk_threshold_check CHECK (((high_login_risk_threshold >= (0)::numeric) AND (high_login_risk_threshold <= (1)::numeric))),
    CONSTRAINT device_trust_policies_high_risk_action_check CHECK (((high_risk_action)::text = ANY ((ARRAY['block'::character varying, 'step_up'::character varying, 'revoke_sessions'::character varying])::text[]))),
    CONSTRAINT device_trust_policies_inactive_after_days_check CHECK (((inactive_after_days >= 1) AND (inactive_after_days <= 3650))),
    CONSTRAINT device_trust_policies_low_trust_action_check CHECK (((low_trust_action)::text = ANY ((ARRAY['step_up'::character varying, 'revoke_sessions'::character varying])::text[]))),
    CONSTRAINT device_trust_policies_min_device_trust_score_check CHECK (((min_device_trust_score >= 0) AND (min_device_trust_score <= 100))),
    CONSTRAINT device_trust_policies_suspicious_drop_points_check CHECK (((suspicious_drop_points >= 1) AND (suspicious_drop_points <= 100)))
);


ALTER TABLE public.device_trust_policies OWNER TO postgres;

--
-- TOC entry 236 (class 1259 OID 16883)
-- Name: device_trust_scores; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.device_trust_scores (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    device_id uuid NOT NULL,
    score smallint NOT NULL,
    level character varying(24) NOT NULL,
    confidence numeric(4,3) NOT NULL,
    factors jsonb NOT NULL,
    calculated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    config_version integer,
    CONSTRAINT device_trust_scores_confidence_check CHECK (((confidence >= (0)::numeric) AND (confidence <= (1)::numeric))),
    CONSTRAINT device_trust_scores_level_check CHECK (((level)::text = ANY ((ARRAY['high'::character varying, 'moderate'::character varying, 'low'::character varying, 'critical'::character varying])::text[]))),
    CONSTRAINT device_trust_scores_score_check CHECK (((score >= 0) AND (score <= 100)))
);


ALTER TABLE public.device_trust_scores OWNER TO postgres;

--
-- TOC entry 218 (class 1259 OID 16528)
-- Name: devices; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.devices (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    fingerprint_hash character(64) NOT NULL,
    device_name character varying(100),
    device_type character varying(20),
    os character varying(50),
    browser character varying(50),
    is_trusted boolean DEFAULT false NOT NULL,
    login_count integer DEFAULT 0 NOT NULL,
    last_ip inet,
    last_country character(2),
    first_seen_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    last_seen_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.devices OWNER TO postgres;

--
-- TOC entry 242 (class 1259 OID 32793)
-- Name: email_outbox; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.email_outbox (
    id uuid NOT NULL,
    recipient_email character varying(320) NOT NULL,
    recipient_user_id uuid,
    recipient_type character varying(16) NOT NULL,
    event_id uuid,
    event_type character varying(64) NOT NULL,
    subject character varying(255) NOT NULL,
    template_key character varying(80) NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying(16) DEFAULT 'PENDING'::character varying NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    max_attempts integer DEFAULT 5 NOT NULL,
    next_attempt_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    locked_at timestamp with time zone,
    locked_by character varying(128),
    last_error text,
    idempotency_key character varying(64) NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    sent_at timestamp with time zone,
    CONSTRAINT ck_email_outbox_attempts CHECK (((attempts >= 0) AND (max_attempts > 0) AND (attempts <= max_attempts))),
    CONSTRAINT ck_email_outbox_recipient_type CHECK (((recipient_type)::text = ANY ((ARRAY['USER'::character varying, 'ADMIN'::character varying, 'SYSTEM'::character varying])::text[]))),
    CONSTRAINT ck_email_outbox_recipient_user CHECK (((((recipient_type)::text = 'USER'::text) AND (recipient_user_id IS NOT NULL)) OR (((recipient_type)::text <> 'USER'::text) AND (recipient_user_id IS NULL)))),
    CONSTRAINT ck_email_outbox_status CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'PROCESSING'::character varying, 'SENT'::character varying, 'FAILED'::character varying])::text[])))
);


ALTER TABLE public.email_outbox OWNER TO postgres;

--
-- TOC entry 221 (class 1259 OID 16586)
-- Name: email_verification_tokens; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.email_verification_tokens (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    token_hash character(64) NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.email_verification_tokens OWNER TO postgres;

--
-- TOC entry 224 (class 1259 OID 16633)
-- Name: login_attempts; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.login_attempts (
    id uuid NOT NULL,
    user_id uuid,
    username_input character varying(255),
    method public.auth_method DEFAULT 'passkey'::public.auth_method NOT NULL,
    status public.attempt_status DEFAULT 'pending'::public.attempt_status NOT NULL,
    credential_id uuid,
    device_id uuid,
    ip_address inet NOT NULL,
    user_agent text,
    country_code character(2),
    city character varying(100),
    latitude numeric(8,5),
    longitude numeric(8,5),
    failure_reason character varying(100),
    is_simulated boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    completed_at timestamp with time zone
);


ALTER TABLE public.login_attempts OWNER TO postgres;

--
-- TOC entry 241 (class 1259 OID 32775)
-- Name: notifications; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.notifications (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    title character varying(160) NOT NULL,
    message text NOT NULL,
    notification_type character varying(40) NOT NULL,
    severity character varying(16) DEFAULT 'info'::character varying NOT NULL,
    is_read boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    read_at timestamp with time zone,
    related_event_id uuid
);


ALTER TABLE public.notifications OWNER TO postgres;

--
-- TOC entry 228 (class 1259 OID 16735)
-- Name: recovery_codes; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.recovery_codes (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    code_hash character(64) NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.recovery_codes OWNER TO postgres;

--
-- TOC entry 225 (class 1259 OID 16659)
-- Name: risk_assessments; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.risk_assessments (
    id uuid NOT NULL,
    login_attempt_id uuid NOT NULL,
    model_id uuid,
    policy_id uuid,
    risk_score numeric(5,4) NOT NULL,
    risk_level public.risk_level NOT NULL,
    decision public.risk_decision NOT NULL,
    features jsonb NOT NULL,
    explanation jsonb,
    latency_ms integer,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    device_trust_score smallint,
    overall_risk_score numeric(5,2),
    scoring_config_version integer,
    CONSTRAINT risk_assessments_device_trust_score_check CHECK (((device_trust_score >= 0) AND (device_trust_score <= 100))),
    CONSTRAINT risk_assessments_overall_risk_score_check CHECK (((overall_risk_score >= (0)::numeric) AND (overall_risk_score <= (100)::numeric)))
);


ALTER TABLE public.risk_assessments OWNER TO postgres;

--
-- TOC entry 239 (class 1259 OID 24589)
-- Name: risk_engine_v2_policies; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.risk_engine_v2_policies (
    id uuid NOT NULL,
    name character varying(100) NOT NULL,
    config jsonb NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    updated_by uuid,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.risk_engine_v2_policies OWNER TO postgres;

--
-- TOC entry 240 (class 1259 OID 24607)
-- Name: risk_engine_v2_policy_history; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.risk_engine_v2_policy_history (
    id uuid NOT NULL,
    policy_id uuid NOT NULL,
    actor_id uuid,
    snapshot jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.risk_engine_v2_policy_history OWNER TO postgres;

--
-- TOC entry 231 (class 1259 OID 16785)
-- Name: risk_feedback; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.risk_feedback (
    id uuid NOT NULL,
    risk_assessment_id uuid NOT NULL,
    labeled_by uuid,
    label public.feedback_label NOT NULL,
    note text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.risk_feedback OWNER TO postgres;

--
-- TOC entry 223 (class 1259 OID 16608)
-- Name: risk_policies; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.risk_policies (
    id uuid NOT NULL,
    name character varying(100) NOT NULL,
    allow_threshold numeric(4,3) DEFAULT 0.300 NOT NULL,
    deny_threshold numeric(4,3) DEFAULT 0.700 NOT NULL,
    max_failed_attempts integer DEFAULT 5 NOT NULL,
    lockout_minutes integer DEFAULT 15 NOT NULL,
    step_up_methods public.auth_method[] DEFAULT '{}'::public.auth_method[] NOT NULL,
    otp_ttl_seconds integer DEFAULT 300 NOT NULL,
    session_ttl_minutes integer DEFAULT 480 NOT NULL,
    blocked_countries character(2)[] DEFAULT '{}'::bpchar[] NOT NULL,
    is_active boolean DEFAULT false NOT NULL,
    updated_by uuid,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.risk_policies OWNER TO postgres;

--
-- TOC entry 230 (class 1259 OID 16766)
-- Name: security_alerts; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.security_alerts (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    risk_assessment_id uuid,
    type public.alert_type NOT NULL,
    severity public.alert_severity NOT NULL,
    message text NOT NULL,
    is_read boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    resolved_at timestamp with time zone
);


ALTER TABLE public.security_alerts OWNER TO postgres;

--
-- TOC entry 235 (class 1259 OID 16864)
-- Name: security_policy_history; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.security_policy_history (
    id uuid NOT NULL,
    policy_id uuid NOT NULL,
    actor_id uuid,
    snapshot jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.security_policy_history OWNER TO postgres;

--
-- TOC entry 227 (class 1259 OID 16703)
-- Name: sessions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.sessions (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    login_attempt_id uuid,
    device_id uuid,
    credential_id uuid,
    refresh_token_hash character(64) NOT NULL,
    ip_address inet,
    user_agent text,
    risk_level public.risk_level,
    step_up_completed boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    last_active_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked_at timestamp with time zone,
    revoked_reason character varying(100)
);


ALTER TABLE public.sessions OWNER TO postgres;

--
-- TOC entry 226 (class 1259 OID 16684)
-- Name: step_up_challenges; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.step_up_challenges (
    id uuid NOT NULL,
    login_attempt_id uuid NOT NULL,
    user_id uuid NOT NULL,
    method public.auth_method NOT NULL,
    code_hash character(64) NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    max_attempts integer DEFAULT 3 NOT NULL,
    status public.step_up_status DEFAULT 'pending'::public.step_up_status NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    verified_at timestamp with time zone
);


ALTER TABLE public.step_up_challenges OWNER TO postgres;

--
-- TOC entry 238 (class 1259 OID 16929)
-- Name: user_account_extensions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.user_account_extensions (
    user_id uuid NOT NULL,
    password_hash text,
    google_sub character varying(255),
    google_picture_url text,
    avatar_key character varying(64),
    birth_date date,
    gender character varying(32),
    country character varying(100),
    city character varying(100),
    bio character varying(500),
    contact_email character varying(255),
    phone character varying(32),
    phone_verified boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT ck_user_account_extensions_birth_date CHECK (((birth_date IS NULL) OR (birth_date <= CURRENT_DATE)))
);


ALTER TABLE public.user_account_extensions OWNER TO postgres;

--
-- TOC entry 229 (class 1259 OID 16748)
-- Name: user_behavior_profiles; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.user_behavior_profiles (
    user_id uuid NOT NULL,
    usual_countries character(2)[] DEFAULT '{}'::bpchar[] NOT NULL,
    usual_login_hours smallint[] DEFAULT '{}'::smallint[] NOT NULL,
    total_success integer DEFAULT 0 NOT NULL,
    total_failed integer DEFAULT 0 NOT NULL,
    avg_logins_per_day numeric(6,2) DEFAULT 0 NOT NULL,
    last_login_country character(2),
    last_login_lat numeric(8,5),
    last_login_lon numeric(8,5),
    last_login_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.user_behavior_profiles OWNER TO postgres;

--
-- TOC entry 217 (class 1259 OID 16509)
-- Name: users; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.users (
    id uuid NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(255) NOT NULL,
    display_name character varying(100) NOT NULL,
    webauthn_user_id bytea NOT NULL,
    role public.user_role DEFAULT 'user'::public.user_role NOT NULL,
    status public.user_status DEFAULT 'pending'::public.user_status NOT NULL,
    email_verified boolean DEFAULT false NOT NULL,
    failed_attempts integer DEFAULT 0 NOT NULL,
    locked_until timestamp with time zone,
    last_login_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


ALTER TABLE public.users OWNER TO postgres;

--
-- TOC entry 220 (class 1259 OID 16571)
-- Name: webauthn_challenges; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.webauthn_challenges (
    id uuid NOT NULL,
    user_id uuid,
    challenge text NOT NULL,
    type public.challenge_type NOT NULL,
    ip_address inet,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone
);


ALTER TABLE public.webauthn_challenges OWNER TO postgres;

--
-- TOC entry 5276 (class 0 OID 16597)
-- Dependencies: 222
-- Data for Name: ai_models; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.ai_models (id, name, version, algorithm, artifact_path, feature_schema, metrics, training_samples, status, trained_at, activated_at, created_at) FROM stdin;
3a6cd723-403b-402c-8acc-a641ac9e14f4	DEMO / MOCK AI	1.0	deterministic-demo-rules	mock://risk-engine	{"fields": ["ip_address", "user_agent", "location", "login_time"]}	{"is_mock": true}	\N	active	\N	\N	2026-11-24 02:30:37.983744+07
\.


--
-- TOC entry 5287 (class 0 OID 16806)
-- Dependencies: 233
-- Data for Name: audit_logs; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.audit_logs (id, actor_id, action, entity_type, entity_id, ip_address, details, created_at) FROM stdin;
1	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_registered	credential	tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE	127.0.0.1	{}	2026-11-24 02:31:50.944811+07
2	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	9d40acf3-46c4-49eb-a090-53daa9474c45	127.0.0.1	{}	2026-11-24 02:35:10.809675+07
3	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_step_up_verified	login_attempt	9d40acf3-46c4-49eb-a090-53daa9474c45	127.0.0.1	{}	2026-11-24 02:35:23.489657+07
4	68fe342d-d683-4f74-a9a8-17104d80b0a2	profile_updated	user	68fe342d-d683-4f74-a9a8-17104d80b0a2	127.0.0.1	{}	2026-11-24 02:36:38.10388+07
5	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	cef08ac0-9987-4043-ad55-92514910b531	127.0.0.1	{}	2026-11-24 02:36:40.514307+07
6	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	467b2bee-e6e3-423a-953c-fd36bcb05aca	127.0.0.1	{}	2026-11-24 02:37:16.576326+07
7	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_step_up_verified	login_attempt	467b2bee-e6e3-423a-953c-fd36bcb05aca	127.0.0.1	{}	2026-11-24 02:37:22.907929+07
8	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	0ed4720e-181b-4764-a806-99a2a7b581a5	127.0.0.1	{}	2026-11-24 02:37:52.953381+07
9	68fe342d-d683-4f74-a9a8-17104d80b0a2	adaptive_policy_triggered	device	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	{"action": "BLOCK", "triggers": ["high_login_risk"], "login_risk_score": 0.85, "sessions_revoked": 0, "device_trust_score": 69}	2026-11-24 02:45:27.338535+07
10	68fe342d-d683-4f74-a9a8-17104d80b0a2	password_login_risk_evaluated	login_attempt	a98ee415-006d-4ee9-b32b-e9f1f9ab589f	127.0.0.1	{}	2026-11-24 02:45:27.338535+07
11	68fe342d-d683-4f74-a9a8-17104d80b0a2	high_risk_password_login_blocked	login_attempt	a98ee415-006d-4ee9-b32b-e9f1f9ab589f	127.0.0.1	{}	2026-11-24 02:45:27.338535+07
12	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	813240a4-b880-47ea-be34-e476d881f7f7	127.0.0.1	{}	2026-11-24 20:09:50.351173+07
13	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	bd57d0bf-82c9-480d-863d-228f4934b653	127.0.0.1	{}	2026-11-24 20:09:58.580603+07
14	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	b25e5d1a-d699-49b1-a6d2-5529d1212eb9	127.0.0.1	{}	2026-11-24 21:00:01.276231+07
15	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	3933966c-ae2d-475a-944c-85b8961d8912	127.0.0.1	{}	2026-11-24 21:00:13.585735+07
16	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	account_created	user	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	127.0.0.1	{}	2026-11-24 21:00:27.608779+07
17	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_registered	credential	AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4	127.0.0.1	{}	2026-11-24 21:00:34.637868+07
18	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	560bb275-679c-4e3b-8b7c-83d0ad331dd6	127.0.0.1	{}	2026-11-24 21:01:21.036909+07
19	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	4c0b0e7c-6d79-4799-99f4-e97a571df476	127.0.0.1	{}	2026-11-24 21:02:36.273115+07
20	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	fe5542d1-d76a-4fcb-94b2-6ea1661fa20f	127.0.0.1	{}	2026-11-24 21:03:43.367946+07
21	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	0eb9621f-0b61-475a-8956-c4aa3b579338	127.0.0.1	{}	2026-11-24 21:04:00.515295+07
22	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	62952950-1762-40f0-a658-9aa10ba4e436	127.0.0.1	{}	2026-11-24 21:04:34.891798+07
23	68fe342d-d683-4f74-a9a8-17104d80b0a2	password_login_risk_evaluated	login_attempt	6b42dcff-1970-4a43-8279-467eb8e6b00a	127.0.0.1	{}	2026-11-24 21:25:55.141675+07
24	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	40983337-668f-483f-83eb-19ee23133434	127.0.0.1	{}	2026-11-24 21:31:17.46023+07
25	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	38df6b0c-4fd9-4adc-b07d-38dea9cae797	127.0.0.1	{}	2026-11-24 21:31:49.549552+07
26	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	ed8cb1b8-aa14-4a03-884c-89cf0a140905	127.0.0.1	{}	2026-11-25 01:33:31.856573+07
27	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	4881a951-2579-4b43-89fe-8a1266ce564f	127.0.0.1	{}	2026-11-25 01:33:54.780146+07
28	68fe342d-d683-4f74-a9a8-17104d80b0a2	device_trust_policy_defaults_restored	device_trust_policy	7baf2af0-5a6d-4c79-bf82-9eaa496663a2	127.0.0.1	{"version": 2}	2026-11-25 01:34:23.207422+07
29	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	80fd8c34-0e8a-4d02-85e4-2872bc35daeb	127.0.0.1	{}	2026-11-25 01:34:34.845463+07
30	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	b79a8acb-29c6-47a8-aa01-3c4c89b8873d	127.0.0.1	{}	2026-11-25 01:34:40.03644+07
31	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	3e55554b-2068-4ce5-8b0e-336baa4efd69	127.0.0.1	{}	2026-11-25 01:34:53.790745+07
32	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	bed9a927-5e63-40d8-bc9f-ba528965f3b4	127.0.0.1	{}	2026-11-25 01:35:05.156822+07
33	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	233b5dde-267b-4e38-aecb-3d43895e83b9	127.0.0.1	{}	2026-11-25 01:35:10.874525+07
34	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	fe51f039-4b04-465f-9e6c-a5db0df3717b	127.0.0.1	{}	2026-11-25 01:35:40.895367+07
35	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	password_set	user	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	127.0.0.1	{"other_sessions_revoked": 0}	2026-11-25 01:35:56.589217+07
36	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	68b8c650-17a9-475d-813a-b68878ab3b89	127.0.0.1	{}	2026-11-25 01:38:00.637153+07
37	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	3c9a1453-8437-4e7b-96d1-e68379e35095	127.0.0.1	{}	2026-11-25 01:38:18.115796+07
38	68fe342d-d683-4f74-a9a8-17104d80b0a2	device_trust_policy_updated	device_trust_policy	7baf2af0-5a6d-4c79-bf82-9eaa496663a2	127.0.0.1	{"changed_fields": ["high_login_risk_threshold", "high_risk_action", "inactive_after_days", "is_active", "low_trust_action", "min_device_trust_score", "name", "scoring_config", "suspicious_drop_points"]}	2026-11-25 01:39:15.539612+07
39	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	6571b51f-2368-4622-8bd3-6dca8bf58a5b	127.0.0.1	{}	2026-11-25 01:39:37.487192+07
40	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	cc0b9024-17f2-436a-af82-943f25f9c370	127.0.0.1	{}	2026-11-25 01:40:29.130906+07
41	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	7f01df67-0a21-4b64-ac1d-8483d8557c6e	127.0.0.1	{}	2026-11-25 01:40:43.205718+07
42	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	0fb7cd3a-7cfe-405b-85b3-e49c93c2a394	127.0.0.1	{}	2026-11-25 01:47:50.483771+07
43	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	465aef94-ab38-415c-a6ad-75195f803f86	127.0.0.1	{}	2026-11-25 01:51:23.066592+07
44	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	aaed6f14-c089-42e1-af2b-1e1c53efeb1d	127.0.0.1	{}	2026-11-25 01:51:28.643993+07
45	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	a9e8fef3-a96e-4883-92e4-ec433e7fbf33	127.0.0.1	{}	2026-11-25 03:48:24.549682+07
46	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	f4141341-5df5-44cd-875b-d3afbc09ab2a	127.0.0.1	{}	2026-11-25 03:48:32.07223+07
47	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	90a1f0e0-a5cf-4edf-8da4-14862c0c23f9	127.0.0.1	{}	2026-11-25 03:48:51.392228+07
48	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	9612eaa0-9fd8-4dfd-970e-5a642257f717	127.0.0.1	{}	2026-11-25 03:49:03.774512+07
49	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	profile_updated	user	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	127.0.0.1	{}	2026-11-25 03:49:33.346545+07
50	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	b0b91d55-9a1e-4e83-ac7e-b6f572934cd3	127.0.0.1	{}	2026-11-25 03:49:36.195119+07
51	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	434397ea-fcc5-4d86-a8ca-6322c1d39775	127.0.0.1	{}	2026-11-25 03:58:09.673594+07
52	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	ca272164-ae82-4e5c-8a3e-38eccf8cdb96	127.0.0.1	{}	2026-11-25 03:59:38.592007+07
53	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	722c7d05-775a-4da6-97c2-3363596cd6e0	127.0.0.1	{}	2026-11-25 03:59:44.988825+07
54	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	67eb9c9b-55aa-4d26-b549-b9806ac7ce94	127.0.0.1	{}	2026-11-25 04:01:16.857524+07
55	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	641b83f4-70c6-4d5f-af22-d685ad5f99a9	127.0.0.1	{}	2026-11-25 04:05:22.571162+07
56	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	339d4ce0-9e31-4de5-839b-24824bb435c8	127.0.0.1	{}	2026-11-25 04:06:04.820722+07
57	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	23c4ffed-d88b-492a-a311-2e500cedd31d	127.0.0.1	{}	2026-11-25 04:06:09.093344+07
58	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	f4458b7b-28ab-49dd-a1f0-a3da41e69309	127.0.0.1	{}	2026-11-25 04:09:49.204797+07
59	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	bb8e449d-4fa2-43e4-8243-1af5a4697298	127.0.0.1	{}	2026-11-25 04:09:58.84657+07
60	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	15032a9e-584b-42c9-84f9-7a4ebdae2223	127.0.0.1	{}	2026-11-25 04:11:02.090914+07
61	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	96e24f2c-0913-4a95-81da-be806cc3642c	127.0.0.1	{}	2026-11-25 04:11:08.546141+07
62	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	cd90aecb-7969-4521-b084-d19658171d61	127.0.0.1	{}	2026-11-25 11:15:44.089288+07
63	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	9f02a785-7716-487c-bf0d-b8ae20e9b4bf	127.0.0.1	{}	2026-11-25 11:16:39.844365+07
64	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	e5ba2b23-0201-4d71-9b30-05c417c6cf83	127.0.0.1	{}	2026-11-25 11:16:45.925291+07
65	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	b8d39e96-c116-4459-9808-57fd71362bae	127.0.0.1	{}	2026-11-25 11:27:34.150388+07
66	7b06672c-c930-4fe3-a4f3-6a139959414d	account_created	user	7b06672c-c930-4fe3-a4f3-6a139959414d	127.0.0.1	{}	2026-11-25 11:27:47.163345+07
67	7b06672c-c930-4fe3-a4f3-6a139959414d	passkey_registered	credential	EqPkVqulEdOalWSoUq1JUAASAbHxKHqLrqcF4ihSZDY	127.0.0.1	{}	2026-11-25 11:27:55.216608+07
68	7b06672c-c930-4fe3-a4f3-6a139959414d	passkey_login_risk_evaluated	login_attempt	f3c23f49-1941-4105-84c7-4f3c57eb4531	127.0.0.1	{}	2026-11-25 11:27:59.722912+07
69	7b06672c-c930-4fe3-a4f3-6a139959414d	password_set	user	7b06672c-c930-4fe3-a4f3-6a139959414d	127.0.0.1	{"other_sessions_revoked": 0}	2026-11-25 11:28:19.994926+07
70	7b06672c-c930-4fe3-a4f3-6a139959414d	profile_updated	user	7b06672c-c930-4fe3-a4f3-6a139959414d	127.0.0.1	{}	2026-11-25 11:28:42.995646+07
71	7b06672c-c930-4fe3-a4f3-6a139959414d	ai_recommendation_generated	security_copilot	\N	127.0.0.1	{"provider": "gemini"}	2026-11-25 11:29:35.93585+07
72	7b06672c-c930-4fe3-a4f3-6a139959414d	ai_recommendation_generated	security_copilot	\N	127.0.0.1	{"provider": "gemini"}	2026-11-25 11:29:41.041346+07
73	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	0b89a051-5874-4876-90dc-f07d115e6ef0	127.0.0.1	{}	2026-11-25 17:08:26.914566+07
74	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	24729dde-fde3-4364-b04c-f59e457bdf93	127.0.0.1	{}	2026-11-25 17:08:38.413112+07
75	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	eaea74f5-a24a-4047-9d54-e3fbb69eda15	127.0.0.1	{}	2026-11-25 17:08:52.122643+07
76	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	11e9e968-c34d-45e1-9ee6-80aaaa8d3702	127.0.0.1	{}	2026-11-25 17:09:04.045705+07
77	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	0036a733-afa0-4e7b-ae39-a58afef38377	127.0.0.1	{}	2026-11-25 17:20:12.843104+07
78	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	afa96a65-aed9-4363-b792-f130e9f1f3ff	127.0.0.1	{}	2026-11-25 17:20:43.789429+07
79	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	f501c6d8-127c-4a13-b9ac-04f49fa46737	127.0.0.1	{}	2026-11-25 17:21:51.886444+07
80	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	5d645936-9aa2-4e6f-a531-9e054faa854d	127.0.0.1	{}	2026-11-25 17:28:13.778073+07
81	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	df10d96b-80c7-4422-baae-b7e5da2fe788	127.0.0.1	{}	2026-11-25 17:28:17.575463+07
82	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	150c074f-7993-4fff-b08e-3ce3db1eea45	127.0.0.1	{}	2026-11-25 17:29:40.88687+07
83	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	127770f9-2502-45b2-907b-61994a2aea3d	127.0.0.1	{}	2026-11-25 17:29:45.479944+07
84	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	6e0820d1-bbe0-44ff-b444-a89d9f54a72b	127.0.0.1	{}	2026-11-25 17:30:24.711305+07
85	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	0002dfc7-60a7-441a-87e1-4185955de269	127.0.0.1	{}	2026-11-25 17:31:23.870594+07
86	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	f91a5293-11b5-461a-9a65-b6898ee8da0e	127.0.0.1	{}	2026-11-25 17:32:05.155604+07
87	7b06672c-c930-4fe3-a4f3-6a139959414d	passkey_login_risk_evaluated	login_attempt	0cf040ba-b4b7-423c-b374-3c3fa1ad4669	127.0.0.1	{}	2026-11-25 17:32:13.748943+07
88	7b06672c-c930-4fe3-a4f3-6a139959414d	logout	session	9d8736b5-0500-4e00-b9ef-5a0dba2cb79e	127.0.0.1	{}	2026-11-25 17:33:21.684649+07
89	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	88d7fab2-7c85-4932-bc3a-c3579040ad11	127.0.0.1	{}	2026-11-25 17:33:26.773829+07
90	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	a5856aa1-6d60-41bf-9c03-655357d971e0	127.0.0.1	{}	2026-11-25 17:33:53.398777+07
91	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	511c0a76-99b2-4dcd-bea5-a49f9dd41e73	127.0.0.1	{}	2026-11-25 17:36:51.595865+07
92	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	85a1dc61-3e1b-4b20-8157-9a1428d6d1ec	127.0.0.1	{}	2026-11-25 17:37:00.723852+07
93	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	763c3598-2fac-43c1-a706-57e57c54e24c	127.0.0.1	{}	2026-11-25 17:37:04.893284+07
94	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	e5829deb-1cc4-4b9a-8e68-7f16c31a03f2	127.0.0.1	{}	2026-11-25 17:37:29.823782+07
95	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	9f2905c7-ad4a-47ac-b15b-e8f86b18d251	127.0.0.1	{}	2026-11-25 17:43:21.640946+07
96	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	c8d3efc7-c058-4e86-a686-d6fb72a1b7cc	127.0.0.1	{}	2026-11-25 17:43:46.05921+07
97	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey_login_risk_evaluated	login_attempt	3dabd308-b943-4934-9d74-a83f39926191	127.0.0.1	{}	2026-11-25 17:43:53.454646+07
98	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	logout	session	819beb61-a76c-417c-b924-10f0c1308c6e	127.0.0.1	{}	2026-11-25 17:44:17.638782+07
99	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	65e9ebfc-6b29-4902-a7e1-983963d01099	127.0.0.1	{}	2026-11-25 17:44:24.0554+07
100	68fe342d-d683-4f74-a9a8-17104d80b0a2	logout	session	387cef09-38ab-4cc4-bc92-d2ac8cb55fa3	127.0.0.1	{}	2026-11-25 17:44:38.955402+07
101	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey_login_risk_evaluated	login_attempt	7ff2f7b0-2597-4d2f-8dc5-cc14d26e9693	127.0.0.1	{}	2026-11-25 19:35:37.989177+07
102	68fe342d-d683-4f74-a9a8-17104d80b0a2	ai_recommendation_generated	security_copilot	\N	127.0.0.1	{"provider": "gemini"}	2026-11-25 19:35:46.130139+07
103	68fe342d-d683-4f74-a9a8-17104d80b0a2	ai_recommendation_generated	security_copilot	\N	127.0.0.1	{"provider": "gemini"}	2026-11-25 19:36:07.881431+07
\.


--
-- TOC entry 5273 (class 0 OID 16546)
-- Dependencies: 219
-- Data for Name: credentials; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.credentials (id, user_id, registered_device_id, credential_id, public_key, sign_count, transports, aaguid, attachment, credential_device_type, backup_eligible, backup_state, attestation_format, nickname, status, created_at, last_used_at, revoked_at) FROM stdin;
01062fc3-0a1e-4b86-afb2-9d5f3478953b	7b06672c-c930-4fe3-a4f3-6a139959414d	a2fc5d22-aeca-4312-8a39-fb7d8602921e	EqPkVqulEdOalWSoUq1JUAASAbHxKHqLrqcF4ihSZDY	\\xa5010203262001215820a58764d41dcd7c70ed3c881282899418eaf46a6f6cb187f7eea870c5173f6f382258200849e82e6e478a9df8ba3a4088d1ffaca676eb6ce3c58f48fc37e96b8f444ff1	2	{internal}	08987058-cadc-4b81-b6e1-30de50dcbe96	platform	single_device	f	f	none	My passkey	active	2026-11-25 11:27:55.216608+07	2026-11-25 17:32:13.744461+07	\N
0ba3947e-e236-47e5-adfa-41b1d125a03a	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4	\\xa501020326200121582062858e5a9a8462583cccf05b0a731d210bc91019385b3dd53a779502b962f097225820040896442d82f84de42f6b7f912096ad6603fb57b74e9af7e8bda1a227e8c130	37	{internal}	08987058-cadc-4b81-b6e1-30de50dcbe96	platform	single_device	f	f	none	My passkey	active	2026-11-24 21:00:34.637868+07	2026-11-25 17:43:53.449444+07	\N
f951c20a-0968-456e-b062-36e1069d2099	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE	\\xa501020326200121582042e11fe2c12fdeb729c0ba164d0f81f32f1663c829f17902592abd65a5a4390c225820ce2520fbb9331494590db42cef966afbd95e18a7e9c54da9adb51d5cc74f9c81	30	{internal}	08987058-cadc-4b81-b6e1-30de50dcbe96	platform	single_device	f	f	none	My passkey	active	2026-11-24 02:31:50.944811+07	2026-11-25 19:35:37.983054+07	\N
\.


--
-- TOC entry 5291 (class 0 OID 16905)
-- Dependencies: 237
-- Data for Name: device_security_events; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.device_security_events (id, user_id, device_id, event_type, details, occurred_at) FROM stdin;
d31ff31b-deab-462a-8ebf-6fd11325efb3	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	policy_triggered	{"action": "BLOCK", "triggers": ["high_login_risk"], "policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "login_risk_score": 0.85, "sessions_revoked": 0, "device_trust_score": 69}	2026-11-24 02:45:27.338535+07
\.


--
-- TOC entry 5288 (class 0 OID 16836)
-- Dependencies: 234
-- Data for Name: device_trust_policies; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.device_trust_policies (id, name, min_device_trust_score, low_trust_action, high_login_risk_threshold, high_risk_action, inactive_after_days, suspicious_drop_points, is_active, updated_by, created_at, updated_at, scoring_config) FROM stdin;
7baf2af0-5a6d-4c79-bf82-9eaa496663a2	Default adaptive trust policy	40	step_up	0.7000	block	30	20	t	68fe342d-d683-4f74-a9a8-17104d80b0a2	2026-11-24 02:18:07.924149+07	2026-11-25 01:39:15.544893+07	{"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "risk_engine_v2": {"rules": {"AUTH_001": {"points": 0, "enabled": true}, "AUTH_002": {"points": 0, "enabled": true}, "AUTH_003": {"points": 0, "enabled": true}, "AUTH_004": {"points": 0, "enabled": true}, "AUTH_005": {"points": 0, "enabled": true}, "AUTH_006": {"points": 0, "enabled": true}, "AUTH_007": {"points": 0, "enabled": true}, "AI_ANOMALY": {"points": 0, "enabled": true}, "DEVICE_001": {"points": 0, "enabled": true}, "DEVICE_002": {"points": 10, "enabled": true}, "DEVICE_003": {"points": 3, "enabled": true}, "DEVICE_004": {"points": 10, "enabled": true}, "DEVICE_005": {"points": 20, "enabled": true}, "DEVICE_006": {"points": 0, "enabled": true}, "NETWORK_001": {"points": 0, "enabled": true}, "NETWORK_002": {"points": 5, "enabled": true}, "NETWORK_003": {"points": 5, "enabled": true}, "NETWORK_004": {"points": 15, "enabled": true}, "NETWORK_005": {"points": 20, "enabled": true}, "NETWORK_006": {"points": 10, "enabled": true}, "SESSION_001": {"points": 0, "enabled": true}, "SESSION_002": {"points": 2, "enabled": true}, "SESSION_003": {"points": 5, "enabled": true}, "SESSION_004": {"points": 0, "enabled": true}, "BEHAVIOR_001": {"points": 0, "enabled": true}, "BEHAVIOR_002": {"points": 5, "enabled": true}, "BEHAVIOR_003": {"points": 8, "enabled": true}, "BEHAVIOR_004": {"points": 12, "enabled": true}, "BEHAVIOR_005": {"points": 15, "enabled": true}, "LOCATION_001": {"points": 0, "enabled": true}, "LOCATION_002": {"points": 5, "enabled": true}, "LOCATION_003": {"points": 10, "enabled": true}, "LOCATION_004": {"points": 15, "enabled": true}}, "enabled": true, "version": "risk-v2.0.0", "ai_enabled": true, "thresholds": {"allow_max": 19, "monitor_max": 39, "step_up_max": 69}, "ai_max_points": 5, "category_caps": {"DEVICE": 20, "NETWORK": 20, "SESSION": 5, "BEHAVIOR": 15, "LOCATION": 15, "AI_ANOMALY": 5, "AUTHENTICATION": 20}, "ai_min_confidence": 0.35, "ai_timeout_seconds": 4, "velocity_window_seconds": 600, "network_failed_threshold": 5}, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}
\.


--
-- TOC entry 5290 (class 0 OID 16883)
-- Dependencies: 236
-- Data for Name: device_trust_scores; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.device_trust_scores (id, user_id, device_id, score, level, confidence, factors, calculated_at, config_version) FROM stdin;
60e4291f-2418-46b1-acd7-ce03cac40c16	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	62	moderate	0.400	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 0.5, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.5, "weight": 35, "observed": 0, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 02:35:10.809675+07	\N
189e8871-9d36-40a3-a757-de477947695e	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	62	moderate	0.500	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.2, "weight": 35, "observed": 1, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 02:37:16.576326+07	\N
9b82154d-2f9a-4d24-8ba9-c3c4ef60a764	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	69	moderate	0.600	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.4, "weight": 35, "observed": 2, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 02:45:27.338535+07	\N
fa79c68d-e3ec-46c0-9a15-ca3cd96d52ba	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	69	moderate	0.600	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.4, "weight": 35, "observed": 2, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 20:09:50.351173+07	\N
991501e6-2e53-4c8b-9180-178198202cfe	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	76	moderate	0.700	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.6, "weight": 35, "observed": 3, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 21:00:01.276231+07	\N
55a75419-1827-47b1-9083-a2f3e06278e4	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	62	moderate	0.400	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 0.5, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.5, "weight": 35, "observed": 0, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 21:01:21.036909+07	\N
eb5564e4-61cb-4e25-9b15-af57b812ab52	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	62	moderate	0.400	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 0.5, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.5, "weight": 35, "observed": 0, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 21:02:36.273115+07	\N
5125c01f-7c6f-47a7-9bad-f04e9b9448e5	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	62	moderate	0.500	{"device_age": {"value": 0.5, "weight": 20, "explanation": "A longer observed history adds confidence; new devices are neutral.", "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts."}, "successful_logins": {"value": 0.2, "weight": 35, "observed": 1, "explanation": "Repeated successful logins increase confidence; no history is neutral."}}	2026-11-24 21:04:00.515295+07	\N
303b9bfe-44d0-41b5-af79-87dcbafb999f	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	79	moderate	0.690	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.8, "weight": 20, "observed": 1, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 16.0}, "successful_logins": {"cap": 5, "value": 0.8, "weight": 35, "observed": 4, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 28.0}}	2026-11-24 21:25:55.141675+07	1
c9246736-8778-4009-a763-72da414acb7e	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	69	moderate	0.520	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 0.4, "weight": 35, "observed": 2, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 14.0}}	2026-11-24 21:31:49.549552+07	1
07e8269d-06e8-4210-8304-8880c53843fa	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	82	high	0.850	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.625, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 12.5}, "successful_logins": {"cap": 5, "value": 1.0, "weight": 35, "observed": 5, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35.0}}	2026-11-25 01:33:54.780146+07	1
57c8b5cc-3908-48c2-a8f5-eeffb1f0ac60	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	83	high	0.850	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.667, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 13.33}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 6, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 01:34:40.03644+07	2
3e336683-2071-4739-b83c-d3a3573e8187	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	84	high	0.850	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.7, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 14.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 7, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 01:35:05.156822+07	2
f907fa32-e6af-4d3e-8175-5b2f605f98f5	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	76	moderate	0.580	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 0.6, "weight": 35, "observed": 3, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 21.0}}	2026-11-25 01:35:40.895367+07	2
259acc8f-18bf-4b3c-aedd-1c0d28508fdd	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	85	high	0.850	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.727, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 14.55}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 8, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 01:38:18.115796+07	2
7ef95b37-3f4f-4461-9eb7-e29f1c5b4882	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	83	high	0.640	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 0.8, "weight": 35, "observed": 4, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 28.0}}	2026-11-25 01:40:29.130906+07	3
d87ae6df-a3dc-4c6f-a925-bd217fb5f9f2	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	90	high	0.700	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1.0, "weight": 35, "observed": 5, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35.0}}	2026-11-25 01:47:50.483771+07	3
4bf9133c-2801-4c9d-b798-3c80e233e03b	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	85	high	0.850	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.75, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 15.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 9, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 01:51:28.643993+07	3
c40507c8-b021-4a5f-97e5-f3352bbec0c9	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	76	moderate	0.852	{"device_age": {"value": 0.033, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 0.67, "observed_days": 1}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.769, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 15.38}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 10, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 03:48:32.07223+07	3
ed4ea319-2b49-4bc4-809a-0feae9e9b858	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	90	high	0.700	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 6, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 03:49:03.774512+07	3
fa59888a-bae6-4cab-a209-73e7b7f3ff01	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	90	high	0.700	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 7, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 03:58:09.673594+07	3
555da1f4-c2d1-439a-89f8-4ff358f5c417	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	76	moderate	0.852	{"device_age": {"value": 0.033, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 0.67, "observed_days": 1}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.786, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 15.71}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 11, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 03:59:44.988825+07	3
d7c24cdc-39bd-48f1-950f-caeb06570b6e	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	90	high	0.700	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 8, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 04:05:22.571162+07	3
83501902-8a82-416a-a7b9-274b1d62007d	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	90	high	0.700	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 9, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 04:06:09.093344+07	3
c74aa67a-37b0-4785-aced-e872984a2688	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d332ef6e-d2ac-450b-b485-e05b46fb48e7	90	high	0.700	{"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 10, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 04:09:58.84657+07	3
3749df06-1a06-4d52-8814-906f00c8dc86	68fe342d-d683-4f74-a9a8-17104d80b0a2	75e28b1e-07e2-4586-947d-21e699ac2d5c	77	moderate	0.852	{"device_age": {"value": 0.033, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 0.67, "observed_days": 1}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.8, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 16.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 12, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}	2026-11-25 04:11:08.546141+07	3
\.


--
-- TOC entry 5272 (class 0 OID 16528)
-- Dependencies: 218
-- Data for Name: devices; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.devices (id, user_id, fingerprint_hash, device_name, device_type, os, browser, is_trusted, login_count, last_ip, last_country, first_seen_at, last_seen_at) FROM stdin;
a2fc5d22-aeca-4312-8a39-fb7d8602921e	7b06672c-c930-4fe3-a4f3-6a139959414d	cd2bd62fa08728b613a6a93c850c8e9df19620bdaac7e7b3ced0acd9f1ec705a	Windows · Chrome	browser	Windows	Chrome	f	2	127.0.0.1	\N	2026-11-25 11:27:55.216608+07	2026-11-25 17:32:13.744461+07
d332ef6e-d2ac-450b-b485-e05b46fb48e7	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	a013df1a9cd22a70d7398c7e105b771ce479993d8757ae5e522576344d245ed1	Windows · Chrome	browser	Windows	Chrome	f	18	127.0.0.1	\N	2026-11-24 21:00:34.637868+07	2026-11-25 17:43:53.449444+07
75e28b1e-07e2-4586-947d-21e699ac2d5c	68fe342d-d683-4f74-a9a8-17104d80b0a2	197d7bf8b05ad4946d572c3161459f907e0109c90e6e6f9b9b56d7628225c0c5	Windows · Chrome	browser	Windows	Chrome	f	24	127.0.0.1	\N	2026-11-24 02:31:50.944811+07	2026-11-25 19:35:37.983054+07
\.


--
-- TOC entry 5296 (class 0 OID 32793)
-- Dependencies: 242
-- Data for Name: email_outbox; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.email_outbox (id, recipient_email, recipient_user_id, recipient_type, event_id, event_type, subject, template_key, payload, status, attempts, max_attempts, next_attempt_at, locked_at, locked_by, last_error, idempotency_key, created_at, updated_at, sent_at) FROM stdin;
\.


--
-- TOC entry 5275 (class 0 OID 16586)
-- Dependencies: 221
-- Data for Name: email_verification_tokens; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.email_verification_tokens (id, user_id, token_hash, expires_at, used_at, created_at) FROM stdin;
\.


--
-- TOC entry 5278 (class 0 OID 16633)
-- Dependencies: 224
-- Data for Name: login_attempts; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.login_attempts (id, user_id, username_input, method, status, credential_id, device_id, ip_address, user_agent, country_code, city, latitude, longitude, failure_reason, is_simulated, created_at, completed_at) FROM stdin;
3f4df42c-04fe-471f-a9d2-2e6e1635addc	\N	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:22.81431+07	2026-11-24 02:22:22.834913+07
af39e614-3683-4eec-b759-d80218d407db	\N	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:36.072381+07	2026-11-24 02:22:36.0729+07
8da21c56-f2de-4e2c-82c5-d2c4f3f7c703	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:45.230169+07	2026-11-24 02:22:45.231244+07
d91278fa-4571-460f-a72d-d637e6f4a3ce	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:46.109311+07	2026-11-24 02:22:46.109737+07
dcd94311-05c5-4ec2-8e02-49c14d48ae81	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:47.33476+07	2026-11-24 02:22:47.335191+07
e383d637-80f0-4594-a6e6-2940ced4e90b	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:47.884954+07	2026-11-24 02:22:47.8855+07
0425e6d8-603e-4fb8-b813-ee6901e562d4	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:48.066089+07	2026-11-24 02:22:48.066518+07
4b825e24-9e13-405b-9eef-a43c823192f7	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:48.22376+07	2026-11-24 02:22:48.224207+07
1828cbb8-ee04-4f27-8456-0d64cfafd39c	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:48.391384+07	2026-11-24 02:22:48.391803+07
733a8a74-5bec-4d42-849e-0cd6436b80eb	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:48.603683+07	2026-11-24 02:22:48.604102+07
a29d0ff6-5d3d-4d95-89ef-710d1a5aaeb1	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:49.603119+07	2026-11-24 02:22:49.603592+07
44e77d2f-c494-495c-ab11-2afd26d9c6bd	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:49.804445+07	2026-11-24 02:22:49.80486+07
3ac82f82-bc08-4ef9-b123-13c42405a76f	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:22:56.126996+07	2026-11-24 02:22:56.12754+07
de5b9076-7e5b-4b82-aadd-308b4d368259	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:27:39.012016+07	2026-11-24 02:27:39.012656+07
6f9e1bfa-9e8c-4bbb-9a8b-46c91d3fdad1	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:27:40.271684+07	2026-11-24 02:27:40.272201+07
2d3e2127-b403-4767-98dd-d34355df6a7f	\N	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:31:27.065693+07	2026-11-24 02:31:27.075744+07
d2bc4a6a-ba50-4f5e-917c-0592ee72c604	\N	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:31:27.850407+07	2026-11-24 02:31:27.851474+07
9d40acf3-46c4-49eb-a090-53daa9474c45	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 02:35:10.809675+07	2026-11-24 02:35:23.4902+07
16b4af57-4c18-44f5-9dbb-784054ed93bf	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:37:00.420497+07	2026-11-24 02:37:00.4212+07
225bb5b3-9295-453b-ae35-090a7a0fe0ec	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:37:01.31023+07	2026-11-24 02:37:01.311185+07
bb4b4847-b5ce-4b3b-b9b2-c725a85f7416	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:37:08.98737+07	2026-11-24 02:37:08.988248+07
a98ee415-006d-4ee9-b32b-e9f1f9ab589f	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	blocked	\N	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 02:45:27.338535+07	2026-11-24 02:45:27.339321+07
467b2bee-e6e3-423a-953c-fd36bcb05aca	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 02:37:16.576326+07	2026-11-24 02:37:22.90952+07
71a5c79f-7725-439b-a90d-5baadd644c4d	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:38:20.414287+07	2026-11-24 02:38:20.415253+07
156795e4-bcd2-479b-92d6-6c012309e36c	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:38:24.534282+07	2026-11-24 02:38:24.535487+07
765f1b01-3c99-4ccd-9e8b-581e8e533cf2	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:38:25.510459+07	2026-11-24 02:38:25.510983+07
999db058-ae58-4305-ae01-ba87a281d891	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:38:41.581018+07	2026-11-24 02:38:41.581872+07
f5f8d56c-3507-45a7-99c8-59fa9602d25e	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:38:42.419314+07	2026-11-24 02:38:42.419878+07
0cc2df7c-f48f-4b09-9c1e-787193c2f1f1	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 02:38:51.171341+07	2026-11-24 02:38:51.172072+07
813240a4-b880-47ea-be34-e476d881f7f7	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 20:09:50.351173+07	2026-11-24 20:09:50.333277+07
b25e5d1a-d699-49b1-a6d2-5529d1212eb9	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 21:00:01.276231+07	2026-11-24 21:00:01.272786+07
560bb275-679c-4e3b-8b7c-83d0ad331dd6	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	step_up_required	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 21:01:21.036909+07	2026-11-24 21:01:21.034381+07
4c0b0e7c-6d79-4799-99f4-e97a571df476	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 21:02:36.273115+07	2026-11-24 21:02:36.270822+07
329bde80-51de-474b-aefe-ec8414c7cf40	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 21:03:53.280836+07	2026-11-24 21:03:53.283373+07
3bf9920a-4ad3-4994-867e-3cfb7b019499	\N	test1	password	failed	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-24 21:03:55.626971+07	2026-11-24 21:03:55.632647+07
0eb9621f-0b61-475a-8956-c4aa3b579338	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 21:04:00.515295+07	2026-11-24 21:04:00.511583+07
6b42dcff-1970-4a43-8279-467eb8e6b00a	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	success	\N	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 21:25:55.141675+07	2026-11-24 21:25:55.142265+07
38df6b0c-4fd9-4adc-b07d-38dea9cae797	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-24 21:31:49.549552+07	2026-11-24 21:31:49.547317+07
15047ed7-2704-47ef-b5c5-0da4fd346b5c	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-25 01:33:48.29183+07	2026-11-25 01:33:48.29305+07
5f82dca4-8b17-492d-8011-5660320ed3db	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	password	failed	\N	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	invalid_credentials	f	2026-11-25 01:33:49.413459+07	2026-11-25 01:33:49.415006+07
4881a951-2579-4b43-89fe-8a1266ce564f	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:33:54.780146+07	2026-11-25 01:33:54.76797+07
b79a8acb-29c6-47a8-aa01-3c4c89b8873d	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:34:40.03644+07	2026-11-25 01:34:40.034156+07
bed9a927-5e63-40d8-bc9f-ba528965f3b4	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:35:05.156822+07	2026-11-25 01:35:05.154939+07
fe51f039-4b04-465f-9e6c-a5db0df3717b	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:35:40.895367+07	2026-11-25 01:35:40.892987+07
3c9a1453-8437-4e7b-96d1-e68379e35095	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:38:18.115796+07	2026-11-25 01:38:18.112081+07
cc0b9024-17f2-436a-af82-943f25f9c370	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:40:29.130906+07	2026-11-25 01:40:29.128631+07
0fb7cd3a-7cfe-405b-85b3-e49c93c2a394	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:47:50.483771+07	2026-11-25 01:47:50.481514+07
aaed6f14-c089-42e1-af2b-1e1c53efeb1d	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 01:51:28.643993+07	2026-11-25 01:51:28.636045+07
f4141341-5df5-44cd-875b-d3afbc09ab2a	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 03:48:32.07223+07	2026-11-25 03:48:32.062836+07
9612eaa0-9fd8-4dfd-970e-5a642257f717	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 03:49:03.774512+07	2026-11-25 03:49:03.769439+07
434397ea-fcc5-4d86-a8ca-6322c1d39775	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 03:58:09.673594+07	2026-11-25 03:58:09.671176+07
722c7d05-775a-4da6-97c2-3363596cd6e0	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 03:59:44.988825+07	2026-11-25 03:59:44.984316+07
641b83f4-70c6-4d5f-af22-d685ad5f99a9	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 04:05:22.571162+07	2026-11-25 04:05:22.55759+07
23c4ffed-d88b-492a-a311-2e500cedd31d	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 04:06:09.093344+07	2026-11-25 04:06:09.091009+07
bb8e449d-4fa2-43e4-8243-1af5a4697298	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 04:09:58.84657+07	2026-11-25 04:09:58.83156+07
96e24f2c-0913-4a95-81da-be806cc3642c	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 04:11:08.546141+07	2026-11-25 04:11:08.543366+07
cd90aecb-7969-4521-b084-d19658171d61	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 11:15:44.089288+07	2026-11-25 11:15:44.071777+07
e5ba2b23-0201-4d71-9b30-05c417c6cf83	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 11:16:45.925291+07	2026-11-25 11:16:45.923032+07
f3c23f49-1941-4105-84c7-4f3c57eb4531	7b06672c-c930-4fe3-a4f3-6a139959414d	test2	passkey	success	01062fc3-0a1e-4b86-afb2-9d5f3478953b	a2fc5d22-aeca-4312-8a39-fb7d8602921e	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 11:27:59.722912+07	2026-11-25 11:27:59.718578+07
0b89a051-5874-4876-90dc-f07d115e6ef0	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:08:26.914566+07	2026-11-25 17:08:26.90169+07
eaea74f5-a24a-4047-9d54-e3fbb69eda15	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:08:52.122643+07	2026-11-25 17:08:52.1193+07
0036a733-afa0-4e7b-ae39-a58afef38377	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:20:12.843104+07	2026-11-25 17:20:12.833968+07
f501c6d8-127c-4a13-b9ac-04f49fa46737	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:21:51.886444+07	2026-11-25 17:21:51.882083+07
df10d96b-80c7-4422-baae-b7e5da2fe788	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:28:17.575463+07	2026-11-25 17:28:17.572986+07
127770f9-2502-45b2-907b-61994a2aea3d	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:29:45.479944+07	2026-11-25 17:29:45.475432+07
0002dfc7-60a7-441a-87e1-4185955de269	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:31:23.870594+07	2026-11-25 17:31:23.866232+07
0cf040ba-b4b7-423c-b374-3c3fa1ad4669	7b06672c-c930-4fe3-a4f3-6a139959414d	test2	passkey	success	01062fc3-0a1e-4b86-afb2-9d5f3478953b	a2fc5d22-aeca-4312-8a39-fb7d8602921e	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:32:13.748943+07	2026-11-25 17:32:13.744461+07
88d7fab2-7c85-4932-bc3a-c3579040ad11	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:33:26.773829+07	2026-11-25 17:33:26.770968+07
511c0a76-99b2-4dcd-bea5-a49f9dd41e73	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:36:51.595865+07	2026-11-25 17:36:51.590996+07
763c3598-2fac-43c1-a706-57e57c54e24c	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:37:04.893284+07	2026-11-25 17:37:04.891232+07
9f2905c7-ad4a-47ac-b15b-e8f86b18d251	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:43:21.640946+07	2026-11-25 17:43:21.629298+07
3dabd308-b943-4934-9d74-a83f39926191	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	passkey	success	0ba3947e-e236-47e5-adfa-41b1d125a03a	d332ef6e-d2ac-450b-b485-e05b46fb48e7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:43:53.454646+07	2026-11-25 17:43:53.449444+07
65e9ebfc-6b29-4902-a7e1-983963d01099	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 17:44:24.0554+07	2026-11-25 17:44:24.045116+07
7ff2f7b0-2597-4d2f-8dc5-cc14d26e9693	68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	passkey	success	f951c20a-0968-456e-b062-36e1069d2099	75e28b1e-07e2-4586-947d-21e699ac2d5c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-11-25 19:35:37.989177+07	2026-11-25 19:35:37.983054+07
\.


--
-- TOC entry 5295 (class 0 OID 32775)
-- Dependencies: 241
-- Data for Name: notifications; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.notifications (id, user_id, title, message, notification_type, severity, is_read, created_at, read_at, related_event_id) FROM stdin;
35682781-eba3-4f73-81c2-cd409776fc8f	68fe342d-d683-4f74-a9a8-17104d80b0a2	Successful sign-in	A new sign-in to your account succeeded using Passkey. If this was not you, review your account security.	LOGIN_SUCCESS	info	t	2026-11-25 17:43:21.640946+07	2026-11-25 17:43:28.21447+07	9f2905c7-ad4a-47ac-b15b-e8f86b18d251
b0ca03a4-209f-41f3-b0d5-77ee4c5a28d0	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	Successful sign-in	A new sign-in to your account succeeded using Passkey. If this was not you, review your account security.	LOGIN_SUCCESS	info	t	2026-11-25 17:43:53.454646+07	2026-11-25 17:44:05.597477+07	3dabd308-b943-4934-9d74-a83f39926191
96d88c2c-e4ae-427e-a737-b1d82ddd4400	68fe342d-d683-4f74-a9a8-17104d80b0a2	Successful sign-in	A new sign-in to your account succeeded using Passkey. If this was not you, review your account security.	LOGIN_SUCCESS	info	t	2026-11-25 17:44:24.0554+07	2026-11-25 17:44:33.444214+07	65e9ebfc-6b29-4902-a7e1-983963d01099
43b927e4-6243-4cf2-bd28-4ae07e336e7b	68fe342d-d683-4f74-a9a8-17104d80b0a2	User signed in - test1	Account: minh le (test1, 98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc)\nMethod: Passkey\nIP address: 127.0.0.1\nDevice/browser: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36\nLogin attempt: 3dabd308-b943-4934-9d74-a83f39926191	ADMIN_LOGIN_SUCCESS	info	t	2026-11-25 17:43:53.454646+07	2026-11-25 17:44:33.98925+07	3dabd308-b943-4934-9d74-a83f39926191
2d457915-eaec-4e93-91cd-8d7cbb6b47d2	68fe342d-d683-4f74-a9a8-17104d80b0a2	Successful sign-in	A new sign-in to your account succeeded using Passkey. If this was not you, review your account security.	LOGIN_SUCCESS	info	f	2026-11-25 19:35:37.989177+07	\N	7ff2f7b0-2597-4d2f-8dc5-cc14d26e9693
\.


--
-- TOC entry 5282 (class 0 OID 16735)
-- Dependencies: 228
-- Data for Name: recovery_codes; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.recovery_codes (id, user_id, code_hash, used_at, created_at) FROM stdin;
a9093772-a7be-475e-abef-eebc2fb93002	68fe342d-d683-4f74-a9a8-17104d80b0a2	07c92fbedda1f6f494ded72c299fce77f7a743c4db97d31d8a951ee37703e667	\N	2026-11-24 02:30:37.983744+07
d01e783c-9c62-4cae-8008-bb732e81898b	3c1a3086-d7d0-4464-9bb9-3afa5e3f460e	79cc047e4dcd092c2c06a416fc420d7f4d42b8c1e33a28a70cd4cac7e54024d6	\N	2026-11-24 02:30:37.983744+07
2003d67a-6eeb-4393-bac3-9b60b833ea4a	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	a3fa4462a1139a057e48a5834f0bcbc482f55b042c6cb72388b9bde2733f5374	\N	2026-11-24 21:00:27.608779+07
87bb696d-b497-4187-8492-b1a1bba9ab80	7b06672c-c930-4fe3-a4f3-6a139959414d	6982a39ad1703591f59444dc326e564778e9c625248bf494aabea2d08794db32	\N	2026-11-25 11:27:47.163345+07
\.


--
-- TOC entry 5279 (class 0 OID 16659)
-- Dependencies: 225
-- Data for Name: risk_assessments; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.risk_assessments (id, login_attempt_id, model_id, policy_id, risk_score, risk_level, decision, features, explanation, latency_ms, created_at, device_trust_score, overall_risk_score, scoring_config_version) FROM stdin;
a349577b-bba8-4c7e-afc8-8c1b5cc9ab60	9d40acf3-46c4-49eb-a090-53daa9474c45	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.4000	medium	step_up	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-23T19:35:10.807800+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": false, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 19, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 62, "failed_attempts_10m": 0, "device_trust_confidence": 0.4, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Unrecognized device detected during login.", "adaptive_action": "STEP_UP", "adaptive_policy_triggers": []}	\N	2026-11-24 02:35:10.809675+07	\N	\N	\N
7fe53bac-dd54-4c8d-92f0-34faf458c984	467b2bee-e6e3-423a-953c-fd36bcb05aca	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.3500	medium	step_up	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-23T19:37:16.574270+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 19, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 62, "failed_attempts_10m": 3, "device_trust_confidence": 0.5, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Moderate risk due to multiple recent failed attempts within 10 minutes, despite a known device and normal interaction duration.", "adaptive_action": "STEP_UP", "adaptive_policy_triggers": []}	\N	2026-11-24 02:37:16.576326+07	\N	\N	\N
48f17ac7-4761-4efd-a51e-e5d50669b840	a98ee415-006d-4ee9-b32b-e9f1f9ab589f	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.8500	high	deny	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-23T19:45:27.339321+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "deny_threshold": 0.7, "login_hour_utc": 19, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 69, "failed_attempts_10m": 9, "device_trust_confidence": 0.6, "adaptive_policy_triggers": ["high_login_risk"], "challenge_duration_seconds": 0}	{"engine": "GEMINI AI", "summary": "High frequency of failed attempts detected in a short time frame despite using a known device.", "adaptive_action": "BLOCK", "adaptive_policy_triggers": ["high_login_risk"]}	\N	2026-11-24 02:45:27.338535+07	\N	\N	\N
05bfeb67-cc37-477c-afc4-948b9aecd838	813240a4-b880-47ea-be34-e476d881f7f7	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T13:09:50.333277+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 13, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 69, "failed_attempts_10m": 0, "device_trust_confidence": 0.6, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "No significant risk signals detected. The device is recognized, there are no recent failed attempts, and the challenge duration was normal.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-24 20:09:50.351173+07	\N	\N	\N
523827da-d7a3-4baa-9a06-79e2f91674cb	b25e5d1a-d699-49b1-a6d2-5529d1212eb9	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T14:00:01.272786+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 14, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 76, "failed_attempts_10m": 0, "device_trust_confidence": 0.7, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Low risk. Recognized device, no recent failed login attempts, and normal operating parameters.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-24 21:00:01.276231+07	\N	\N	\N
60555ce3-c45a-4185-b264-3b8acf419980	560bb275-679c-4e3b-8b7c-83d0ad331dd6	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.3500	medium	step_up	{"user_id": "98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc", "location": null, "device_id": "d332ef6e-d2ac-450b-b485-e05b46fb48e7", "ip_address": "127.0.0.1", "login_time": "2026-11-24T14:01:21.034381+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": false, "credential_id": "AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4", "deny_threshold": 0.7, "login_hour_utc": 14, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 62, "failed_attempts_10m": 0, "device_trust_confidence": 0.4, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Unrecognized device detected during login attempt.", "adaptive_action": "STEP_UP", "adaptive_policy_triggers": []}	\N	2026-11-24 21:01:21.036909+07	\N	\N	\N
837d3c82-acd9-46b1-8281-5ffdd26ac987	4c0b0e7c-6d79-4799-99f4-e97a571df476	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc", "location": null, "device_id": "d332ef6e-d2ac-450b-b485-e05b46fb48e7", "ip_address": "127.0.0.1", "login_time": "2026-11-24T14:02:36.270822+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "credential_id": "AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4", "deny_threshold": 0.7, "login_hour_utc": 14, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 62, "failed_attempts_10m": 0, "device_trust_confidence": 0.4, "adaptive_policy_triggers": [], "challenge_duration_seconds": 2}	{"engine": "GEMINI AI", "summary": "No significant risk signals detected. The device is known, there are no recent failed attempts, the login hour is normal, and challenge duration is acceptable.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-24 21:02:36.273115+07	\N	\N	\N
e5a229f3-f2c0-4610-98fe-0f6955b9aca0	0eb9621f-0b61-475a-8956-c4aa3b579338	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc", "location": null, "device_id": "d332ef6e-d2ac-450b-b485-e05b46fb48e7", "ip_address": "127.0.0.1", "login_time": "2026-11-24T14:04:00.511583+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "credential_id": "AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4", "deny_threshold": 0.7, "login_hour_utc": 14, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 62, "failed_attempts_10m": 0, "device_trust_confidence": 0.5, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "No significant risk signals detected. The device is known, there are no recent failed attempts, and the challenge duration is normal.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-24 21:04:00.515295+07	\N	\N	\N
e4d8eba9-1eb2-4461-9714-376720d0457e	6b42dcff-1970-4a43-8279-467eb8e6b00a	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T14:25:55.142265+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.0, "deny_threshold": 0.7, "login_hour_utc": 14, "scoring_config": {"version": 1, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 79, "overall_risk_score": 8.4, "failed_attempts_10m": 0, "scoring_config_version": 1, "device_trust_confidence": 0.69, "adaptive_policy_triggers": [], "challenge_duration_seconds": 0}	{"engine": "GEMINI AI", "summary": "Overall risk 8.40/100 (AI 0.00 × 60% + device risk 21 × 40%). No authentication risk signals detected. The device is recognized, there are no recent failed attempts, and the challenge duration is normal.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-24 21:25:55.141675+07	79	8.40	1
4a843562-6dea-40ed-95ab-1e44cf354d85	38df6b0c-4fd9-4adc-b07d-38dea9cae797	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc", "location": null, "device_id": "d332ef6e-d2ac-450b-b485-e05b46fb48e7", "ip_address": "127.0.0.1", "login_time": "2026-11-24T14:31:49.547317+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.0, "credential_id": "AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4", "deny_threshold": 0.7, "login_hour_utc": 14, "scoring_config": {"version": 1, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 69, "overall_risk_score": 12.4, "failed_attempts_10m": 0, "scoring_config_version": 1, "device_trust_confidence": 0.52, "adaptive_policy_triggers": [], "challenge_duration_seconds": 2}	{"engine": "GEMINI AI", "summary": "Overall risk 12.40/100 (AI 0.00 × 60% + device risk 31 × 40%). No risk signals observed; known device with zero failed attempts.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-24 21:31:49.549552+07	69	12.40	1
d4171a31-864a-45e6-b415-2d679377223e	4881a951-2579-4b43-89fe-8a1266ce564f	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.3000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:33:54.767970+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.3, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 1, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 82, "overall_risk_score": 25.2, "failed_attempts_10m": 2, "scoring_config_version": 1, "device_trust_confidence": 0.85, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Overall risk 25.20/100 (AI 30.00 × 60% + device risk 18 × 40%). Low to moderate risk detected due to a small number of recent failed login attempts from a recognized device.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:33:54.780146+07	82	25.20	1
a56986b1-41af-4018-904b-8ca63a9570e6	b79a8acb-29c6-47a8-aa01-3c4c89b8873d	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.3000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:34:40.034156+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.3, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 2, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 83, "overall_risk_score": 24.8, "failed_attempts_10m": 2, "scoring_config_version": 2, "device_trust_confidence": 0.85, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Overall risk 24.80/100 (AI 30.00 × 60% + device risk 17 × 40%). Low to moderate risk detected due to recent failed attempts despite using a known device.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:34:40.03644+07	83	24.80	2
77201f90-1c9f-408c-bedb-38ee33ef553e	bed9a927-5e63-40d8-bc9f-ba528965f3b4	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.2000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:35:05.154939+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.2, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 2, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 84, "overall_risk_score": 18.4, "failed_attempts_10m": 2, "scoring_config_version": 2, "device_trust_confidence": 0.85, "adaptive_policy_triggers": [], "challenge_duration_seconds": 2}	{"engine": "GEMINI AI", "summary": "Overall risk 18.40/100 (AI 20.00 × 60% + device risk 16 × 40%). Low risk detected. Minor failed attempts observed, but the device is recognized and the challenge duration is short.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:35:05.156822+07	84	18.40	2
317a045d-9f85-424b-bdc2-8e3023a6f344	fe51f039-4b04-465f-9e6c-a5db0df3717b	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc", "location": null, "device_id": "d332ef6e-d2ac-450b-b485-e05b46fb48e7", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:35:40.892987+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.0, "credential_id": "AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 2, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 76, "overall_risk_score": 9.6, "failed_attempts_10m": 0, "scoring_config_version": 2, "device_trust_confidence": 0.58, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Overall risk 9.60/100 (AI 0.00 × 60% + device risk 24 × 40%). No significant risk signals detected. The device is recognized, there are no recent failed attempts, and the challenge duration is normal.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:35:40.895367+07	76	9.60	2
c6ed5ebf-f01f-4964-8eeb-2f65322f0587	3c9a1453-8437-4e7b-96d1-e68379e35095	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.2000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:38:18.112081+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.2, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 2, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 85, "overall_risk_score": 18.0, "failed_attempts_10m": 2, "scoring_config_version": 2, "device_trust_confidence": 0.85, "adaptive_policy_triggers": [], "challenge_duration_seconds": 2}	{"engine": "GEMINI AI", "summary": "Overall risk 18.00/100 (AI 20.00 × 60% + device risk 15 × 40%). Low risk detected. Two recent failed login attempts were observed, but the device is recognized and the challenge duration is short.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:38:18.115796+07	85	18.00	2
88931c06-5a0a-4c45-b773-d3e55850f1e6	cc0b9024-17f2-436a-af82-943f25f9c370	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc", "location": null, "device_id": "d332ef6e-d2ac-450b-b485-e05b46fb48e7", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:40:29.128631+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.0, "credential_id": "AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 83, "overall_risk_score": 6.8, "failed_attempts_10m": 0, "scoring_config_version": 3, "device_trust_confidence": 0.64, "adaptive_policy_triggers": [], "challenge_duration_seconds": 3}	{"engine": "GEMINI AI", "summary": "Overall risk 6.80/100 (AI 0.00 × 60% + device risk 17 × 40%). Authentication signals are entirely normal with a recognized device, zero recent failed attempts, and a standard login hour.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:40:29.130906+07	83	6.80	3
d22e8ddc-1e3c-4209-83ea-1f5f09c3505e	0fb7cd3a-7cfe-405b-85b3-e49c93c2a394	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc", "location": null, "device_id": "d332ef6e-d2ac-450b-b485-e05b46fb48e7", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:47:50.481514+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.0, "credential_id": "AdfMf5jOxel03Al8BtIlKNv8YvxU6x69YLqL7SWoyO4", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 90, "overall_risk_score": 4.0, "failed_attempts_10m": 0, "scoring_config_version": 3, "device_trust_confidence": 0.7, "adaptive_policy_triggers": [], "challenge_duration_seconds": 2}	{"engine": "GEMINI AI", "summary": "Overall risk 4.00/100 (AI 0.00 × 60% + device risk 10 × 40%). No significant risk signals detected. The device is known and there are no failed attempts.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:47:50.483771+07	90	4.00	3
a4fc0b4b-ddb0-4c98-94cd-e508ee45ec15	aaed6f14-c089-42e1-af2b-1e1c53efeb1d	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"user_id": "68fe342d-d683-4f74-a9a8-17104d80b0a2", "location": null, "device_id": "75e28b1e-07e2-4586-947d-21e699ac2d5c", "ip_address": "127.0.0.1", "login_time": "2026-11-24T18:51:28.636045+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36", "known_device": true, "ai_risk_score": 0.0, "credential_id": "tOCtMJM_w8YOpnh-x6D5SWq2aM_pzb8NQMMi3QHVyLE", "deny_threshold": 0.7, "login_hour_utc": 18, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "allow_threshold": 0.3, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 85, "overall_risk_score": 6.0, "failed_attempts_10m": 0, "scoring_config_version": 3, "device_trust_confidence": 0.85, "adaptive_policy_triggers": [], "challenge_duration_seconds": 2}	{"engine": "GEMINI AI", "summary": "Overall risk 6.00/100 (AI 0.00 × 60% + device risk 15 × 40%). No significant risk signals detected. The device is recognized, there are no recent failed attempts, and the challenge duration is normal.", "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 01:51:28.643993+07	85	6.00	3
bd034fd2-473f-44e4-88fc-e638d4e72172	f4141341-5df5-44cd-875b-d3afbc09ab2a	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "device_trust": {"level": "moderate", "score": 76, "factors": {"device_age": {"value": 0.033, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 0.67, "observed_days": 1}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.769, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 15.38}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 10, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.852, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-24T20:48:32.089707+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 76, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.852, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-24T20:48:32.089707+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 03:48:32.07223+07	76	0.00	3
9b7054ac-7537-464f-b8da-f4d7d02211d3	9612eaa0-9fd8-4dfd-970e-5a642257f717	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "device_trust": {"level": "high", "score": 90, "factors": {"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 6, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.7, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "ai_reasoning": "All provided signals indicate normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "evaluated_at": "2026-11-24T20:49:03.781832+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 90, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.7, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity. Gemini: All provided signals indicate normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "ai_reasoning": "All provided signals indicate normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "evaluated_at": "2026-11-24T20:49:03.781832+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 03:49:03.774512+07	90	0.00	3
ed4aea2f-1f67-446e-8063-b21cf3efac2e	434397ea-fcc5-4d86-a8ca-6322c1d39775	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "device_trust": {"level": "high", "score": 90, "factors": {"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 7, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.7, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-24T20:58:09.685811+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 90, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.7, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All signals indicate a normal login event. The device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-24T20:58:09.685811+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 03:58:09.673594+07	90	0.00	3
1ce4e7ce-853f-4d68-82f0-b9ea1f21e545	722c7d05-775a-4da6-97c2-3363596cd6e0	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "device_trust": {"level": "moderate", "score": 76, "factors": {"device_age": {"value": 0.033, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 0.67, "observed_days": 1}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.786, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 15.71}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 11, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.852, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied signals indicate normal login behavior: the device and IP are known, failed attempts are zero, velocity is not high, and the challenge duration is within expected limits.", "ai_reasoning": "All supplied signals indicate normal login behavior: the device and IP are known, failed attempts are zero, velocity is not high, and the challenge duration is within expected limits.", "evaluated_at": "2026-11-24T20:59:44.996066+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 76, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.852, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All supplied signals indicate normal login behavior: the device and IP are known, failed attempts are zero, velocity is not high, and the challenge duration is within expected limits. Gemini: All supplied signals indicate normal login behavior: the device and IP are known, failed attempts are zero, velocity is not high, and the challenge duration is within expected limits.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 20, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied signals indicate normal login behavior: the device and IP are known, failed attempts are zero, velocity is not high, and the challenge duration is within expected limits.", "ai_reasoning": "All supplied signals indicate normal login behavior: the device and IP are known, failed attempts are zero, velocity is not high, and the challenge duration is within expected limits.", "evaluated_at": "2026-11-24T20:59:44.996066+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 03:59:44.988825+07	76	0.00	3
8f07e2e2-89a6-418f-a265-2d85b1b7ef33	641b83f4-70c6-4d5f-af22-d685ad5f99a9	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "device_trust": {"level": "high", "score": 90, "factors": {"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 8, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.7, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login signals are completely normal, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "ai_reasoning": "All provided login signals are completely normal, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "evaluated_at": "2026-11-24T21:05:22.587114+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 90, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.7, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided login signals are completely normal, including a known device, known IP, zero failed attempts, and reasonable challenge duration. Gemini: All provided login signals are completely normal, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login signals are completely normal, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "ai_reasoning": "All provided login signals are completely normal, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "evaluated_at": "2026-11-24T21:05:22.587114+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 04:05:22.571162+07	90	0.00	3
17a01dc5-839e-4230-a1a1-d2b52eef86f1	23c4ffed-d88b-492a-a311-2e500cedd31d	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "device_trust": {"level": "high", "score": 90, "factors": {"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 9, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.7, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal and safe login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "ai_reasoning": "All provided signals indicate normal and safe login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "evaluated_at": "2026-11-24T21:06:09.103526+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 90, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.7, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal and safe login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration. Gemini: All provided signals indicate normal and safe login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal and safe login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "ai_reasoning": "All provided signals indicate normal and safe login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "evaluated_at": "2026-11-24T21:06:09.103526+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 04:06:09.093344+07	90	0.00	3
b17bf0dc-9caf-4ea2-a585-3a1dd5bf7a99	bb8e449d-4fa2-43e4-8243-1af5a4697298	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "device_trust": {"level": "high", "score": 90, "factors": {"device_age": {"value": 0.5, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 10.0, "observed_days": 0}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 1.0, "weight": 20, "observed": 0, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 20.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 10, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.7, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All provided signals indicate normal behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-24T21:09:58.863766+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 90, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.7, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior: the device and IP are known, there are no failed attempts, and velocity is low. Gemini: All provided signals indicate normal behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All provided signals indicate normal behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-24T21:09:58.863766+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 04:09:58.84657+07	90	0.00	3
38f3656d-fd43-4a8d-bb22-e29fc0319789	96e24f2c-0913-4a95-81da-be806cc3642c	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "device_trust": {"level": "moderate", "score": 77, "factors": {"device_age": {"value": 0.033, "weight": 20, "cap_days": 30, "explanation": "A longer observed history adds confidence; new devices are neutral.", "contribution": 0.67, "observed_days": 1}, "trusted_label": {"value": null, "weight": 0, "observed": false, "explanation": "Manual trust labels do not increase the score."}, "active_passkeys": {"value": 1.0, "weight": 25, "observed": 1, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral.", "contribution": 25.0}, "failure_history": {"value": 0.8, "weight": 20, "observed": 3, "explanation": "Failed attempts lower confidence relative to successful attempts.", "contribution": 16.0}, "successful_logins": {"cap": 5, "value": 1, "weight": 35, "observed": 12, "explanation": "Repeated successful logins increase confidence; no history is neutral.", "contribution": 35}}, "confidence": 0.852, "config_version": 3}, "ai_risk_score": 0.0, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "ai_reasoning": "All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "evaluated_at": "2026-11-24T21:11:08.557434+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "adaptive_policy_id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "device_trust_score": 77, "overall_risk_score": 0.0, "scoring_config_version": 3, "device_trust_confidence": 0.852, "adaptive_policy_triggers": []}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 21, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "ai_reasoning": "All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "evaluated_at": "2026-11-24T21:11:08.557434+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": [], "adaptive_policy_triggers": []}, "adaptive_action": "ALLOW", "adaptive_policy_triggers": []}	\N	2026-11-25 04:11:08.546141+07	77	0.00	3
5694d658-f7cf-4daf-8e1c-57f1b5746029	cd90aecb-7969-4521-b084-d19658171d61	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login signals are normal and secure with a recognized device and IP, zero failed attempts, and a standard challenge duration.", "ai_reasoning": "All provided login signals are normal and secure with a recognized device and IP, zero failed attempts, and a standard challenge duration.", "evaluated_at": "2026-11-25T04:15:44.109510+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided login signals are normal and secure with a recognized device and IP, zero failed attempts, and a standard challenge duration. Gemini: All provided login signals are normal and secure with a recognized device and IP, zero failed attempts, and a standard challenge duration.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login signals are normal and secure with a recognized device and IP, zero failed attempts, and a standard challenge duration.", "ai_reasoning": "All provided login signals are normal and secure with a recognized device and IP, zero failed attempts, and a standard challenge duration.", "evaluated_at": "2026-11-25T04:15:44.109510+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 11:15:44.089288+07	\N	\N	\N
4fce8e43-c43f-4099-a9ce-76bb2fdafda1	e5ba2b23-0201-4d71-9b30-05c417c6cf83	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: The login signals indicate a known device and known IP with zero failed attempts in the window and low IP failed velocity, pointing to normal and expected user behavior despite the unusual login hour.", "ai_reasoning": "The login signals indicate a known device and known IP with zero failed attempts in the window and low IP failed velocity, pointing to normal and expected user behavior despite the unusual login hour.", "evaluated_at": "2026-11-25T04:16:45.934202+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: The login signals indicate a known device and known IP with zero failed attempts in the window and low IP failed velocity, pointing to normal and expected user behavior despite the unusual login hour. Gemini: The login signals indicate a known device and known IP with zero failed attempts in the window and low IP failed velocity, pointing to normal and expected user behavior despite the unusual login hour.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: The login signals indicate a known device and known IP with zero failed attempts in the window and low IP failed velocity, pointing to normal and expected user behavior despite the unusual login hour.", "ai_reasoning": "The login signals indicate a known device and known IP with zero failed attempts in the window and low IP failed velocity, pointing to normal and expected user behavior despite the unusual login hour.", "evaluated_at": "2026-11-25T04:16:45.934202+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 11:16:45.925291+07	\N	\N	\N
e582197a-2324-4c63-b060-fcb383fc0a8d	f3c23f49-1941-4105-84c7-4f3c57eb4531	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.1100	low	allow	{"signals": {"known_device": false, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 11, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 10, "reason": "Device is not recognized from account history", "rule_id": "DEVICE_002", "category": "DEVICE", "evidence": {"known_device": false}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 10}, {"points": 1, "reason": "The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "rule_id": "AI_ANOMALY", "category": "AI_ANOMALY", "evidence": {"signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "ip_failed_velocity_high"], "confidence": 0.8, "anomaly_level": "LOW"}, "triggered": true, "hard_block": false, "max_points": 5, "configured_points": 1}], "signals": {"known_device": false, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 1, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 10, "factors": [{"points": 10, "reason": "Device is not recognized from account history", "rule_id": "DEVICE_002", "category": "DEVICE", "evidence": {"known_device": false}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 10}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 1, "factors": [{"points": 1, "reason": "The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "rule_id": "AI_ANOMALY", "category": "AI_ANOMALY", "evidence": {"signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "ip_failed_velocity_high"], "confidence": 0.8, "anomaly_level": "LOW"}, "triggered": true, "hard_block": false, "max_points": 5, "configured_points": 1}], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "Device is not recognized from account history; The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high. Gemini: The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "ai_reasoning": "The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "evaluated_at": "2026-11-25T04:27:59.738070+00:00", "ai_confidence": 0.8, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 10}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 1}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "MONITOR", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "Device is not recognized from account history; The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high. Gemini: The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high. Gemini: The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "risk_engine_v2": {"level": "LOW", "score": 11, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 10, "reason": "Device is not recognized from account history", "rule_id": "DEVICE_002", "category": "DEVICE", "evidence": {"known_device": false}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 10}, {"points": 1, "reason": "The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "rule_id": "AI_ANOMALY", "category": "AI_ANOMALY", "evidence": {"signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "ip_failed_velocity_high"], "confidence": 0.8, "anomaly_level": "LOW"}, "triggered": true, "hard_block": false, "max_points": 5, "configured_points": 1}], "signals": {"known_device": false, "login_hour_utc": 4, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 1, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 10, "factors": [{"points": 10, "reason": "Device is not recognized from account history", "rule_id": "DEVICE_002", "category": "DEVICE", "evidence": {"known_device": false}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 10}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 1, "factors": [{"points": 1, "reason": "The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "rule_id": "AI_ANOMALY", "category": "AI_ANOMALY", "evidence": {"signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "ip_failed_velocity_high"], "confidence": 0.8, "anomaly_level": "LOW"}, "triggered": true, "hard_block": false, "max_points": 5, "configured_points": 1}], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "Device is not recognized from account history; The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high. Gemini: The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "ai_reasoning": "The login attempt originates from an unknown device, which introduces a minor anomaly, though there are no failed attempts and velocity is not high.", "evaluated_at": "2026-11-25T04:27:59.738070+00:00", "ai_confidence": 0.8, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 10}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 1}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "MONITOR", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 11:27:59.722912+07	\N	\N	\N
7760ebc1-8234-4366-bd30-bc3958150f46	0b89a051-5874-4876-90dc-f07d115e6ef0	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior. The device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All provided signals indicate normal behavior. The device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-25T10:08:26.942807+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior. The device and IP are known, there are no failed attempts, and velocity is low. Gemini: All provided signals indicate normal behavior. The device and IP are known, there are no failed attempts, and velocity is low.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal behavior. The device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All provided signals indicate normal behavior. The device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-25T10:08:26.942807+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:08:26.914566+07	\N	\N	\N
dc0358b7-2634-4465-9e5b-471a164303e7	eaea74f5-a24a-4047-9d54-e3fbb69eda15	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 10}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 10}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided security signals indicate normal behavior, including a known device, known IP, zero failed attempts, and low velocity.", "ai_reasoning": "All provided security signals indicate normal behavior, including a known device, known IP, zero failed attempts, and low velocity.", "evaluated_at": "2026-11-25T10:08:52.132161+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided security signals indicate normal behavior, including a known device, known IP, zero failed attempts, and low velocity. Gemini: All provided security signals indicate normal behavior, including a known device, known IP, zero failed attempts, and low velocity.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 10}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided security signals indicate normal behavior, including a known device, known IP, zero failed attempts, and low velocity.", "ai_reasoning": "All provided security signals indicate normal behavior, including a known device, known IP, zero failed attempts, and low velocity.", "evaluated_at": "2026-11-25T10:08:52.132161+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:08:52.122643+07	\N	\N	\N
9cc03767-9d85-4b3c-bfdc-9375a6e090d0	0036a733-afa0-4e7b-ae39-a58afef38377	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": "GEMINI_TIMEOUT", "decision": "ALLOW", "ai_points": 0, "ai_status": "UNAVAILABLE", "ai_signals": [], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals.", "ai_reasoning": null, "evaluated_at": "2026-11-25T10:20:12.858770+00:00", "ai_confidence": null, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": null, "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. AI status: UNAVAILABLE; deterministic rules continued without AI points.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": "GEMINI_TIMEOUT", "decision": "ALLOW", "ai_points": 0, "ai_status": "UNAVAILABLE", "ai_signals": [], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals.", "ai_reasoning": null, "evaluated_at": "2026-11-25T10:20:12.858770+00:00", "ai_confidence": null, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": null, "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:20:12.843104+07	\N	\N	\N
471e868b-fca6-4391-ad8b-de84a7c6526e	f501c6d8-127c-4a13-b9ac-04f49fa46737	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, normal login hour, zero high-velocity failures, and a quick challenge duration.", "ai_reasoning": "All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, normal login hour, zero high-velocity failures, and a quick challenge duration.", "evaluated_at": "2026-11-25T10:21:51.895543+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, normal login hour, zero high-velocity failures, and a quick challenge duration. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, normal login hour, zero high-velocity failures, and a quick challenge duration.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, normal login hour, zero high-velocity failures, and a quick challenge duration.", "ai_reasoning": "All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, normal login hour, zero high-velocity failures, and a quick challenge duration.", "evaluated_at": "2026-11-25T10:21:51.895543+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:21:51.886444+07	\N	\N	\N
e387e672-d707-409c-bfe7-9c8c67651699	df10d96b-80c7-4422-baae-b7e5da2fe788	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login-security signals are normal, with a known device, known IP, no failed attempts, and typical interaction metrics.", "ai_reasoning": "All provided login-security signals are normal, with a known device, known IP, no failed attempts, and typical interaction metrics.", "evaluated_at": "2026-11-25T10:28:17.584444+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided login-security signals are normal, with a known device, known IP, no failed attempts, and typical interaction metrics. Gemini: All provided login-security signals are normal, with a known device, known IP, no failed attempts, and typical interaction metrics.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login-security signals are normal, with a known device, known IP, no failed attempts, and typical interaction metrics.", "ai_reasoning": "All provided login-security signals are normal, with a known device, known IP, no failed attempts, and typical interaction metrics.", "evaluated_at": "2026-11-25T10:28:17.584444+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:28:17.575463+07	\N	\N	\N
3cebcbdc-be5f-4029-91cd-ced135c09d65	127770f9-2502-45b2-907b-61994a2aea3d	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": "GEMINI_TIMEOUT", "decision": "ALLOW", "ai_points": 0, "ai_status": "UNAVAILABLE", "ai_signals": [], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals.", "ai_reasoning": null, "evaluated_at": "2026-11-25T10:29:45.490602+00:00", "ai_confidence": null, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": null, "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. AI status: UNAVAILABLE; deterministic rules continued without AI points.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": "GEMINI_TIMEOUT", "decision": "ALLOW", "ai_points": 0, "ai_status": "UNAVAILABLE", "ai_signals": [], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals.", "ai_reasoning": null, "evaluated_at": "2026-11-25T10:29:45.490602+00:00", "ai_confidence": null, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": null, "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:29:45.479944+07	\N	\N	\N
111e7bca-d451-44e0-b921-9d83d9f61d4c	0002dfc7-60a7-441a-87e1-4185955de269	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal and secure login conditions, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "ai_reasoning": "All provided signals indicate normal and secure login conditions, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "evaluated_at": "2026-11-25T10:31:23.878057+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal and secure login conditions, including a known device, known IP, zero failed attempts, and reasonable challenge duration. Gemini: All provided signals indicate normal and secure login conditions, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided signals indicate normal and secure login conditions, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "ai_reasoning": "All provided signals indicate normal and secure login conditions, including a known device, known IP, zero failed attempts, and reasonable challenge duration.", "evaluated_at": "2026-11-25T10:31:23.878057+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:31:23.870594+07	\N	\N	\N
91729a89-1fdf-4c01-bb2a-115af9c237e2	0cf040ba-b4b7-423c-b374-3c3fa1ad4669	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are consistent with normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "ai_reasoning": "All supplied login-security signals are consistent with normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "evaluated_at": "2026-11-25T10:32:13.763279+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are consistent with normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity. Gemini: All supplied login-security signals are consistent with normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are consistent with normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "ai_reasoning": "All supplied login-security signals are consistent with normal behavior, including a known device, known IP, zero failed attempts, and no high IP failure velocity.", "evaluated_at": "2026-11-25T10:32:13.763279+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:32:13.748943+07	\N	\N	\N
eb36d09a-50a5-43f1-87c6-21fab31aeae4	88d7fab2-7c85-4932-bc3a-c3579040ad11	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": "GEMINI_TIMEOUT", "decision": "ALLOW", "ai_points": 0, "ai_status": "UNAVAILABLE", "ai_signals": [], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals.", "ai_reasoning": null, "evaluated_at": "2026-11-25T10:33:26.797151+00:00", "ai_confidence": null, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": null, "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. AI status: UNAVAILABLE; deterministic rules continued without AI points.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": "GEMINI_TIMEOUT", "decision": "ALLOW", "ai_points": 0, "ai_status": "UNAVAILABLE", "ai_signals": [], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals.", "ai_reasoning": null, "evaluated_at": "2026-11-25T10:33:26.797151+00:00", "ai_confidence": null, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": null, "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:33:26.773829+07	\N	\N	\N
9bb9ef52-aa7c-4958-a4dd-5c2c5285e80b	511c0a76-99b2-4dcd-bea5-a49f9dd41e73	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login-security signals are normal, with a known device, known IP, zero failed attempts, and typical challenge duration and login hour.", "ai_reasoning": "All provided login-security signals are normal, with a known device, known IP, zero failed attempts, and typical challenge duration and login hour.", "evaluated_at": "2026-11-25T10:36:51.603301+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All provided login-security signals are normal, with a known device, known IP, zero failed attempts, and typical challenge duration and login hour. Gemini: All provided login-security signals are normal, with a known device, known IP, zero failed attempts, and typical challenge duration and login hour.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 2}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All provided login-security signals are normal, with a known device, known IP, zero failed attempts, and typical challenge duration and login hour.", "ai_reasoning": "All provided login-security signals are normal, with a known device, known IP, zero failed attempts, and typical challenge duration and login hour.", "evaluated_at": "2026-11-25T10:36:51.603301+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:36:51.595865+07	\N	\N	\N
a71fc7cf-23d2-4ac8-be1d-049133c0de8a	763c3598-2fac-43c1-a706-57e57c54e24c	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate a standard, known, and successful login pattern with no failed attempts, a known device, and a known IP address.", "ai_reasoning": "All input signals indicate a standard, known, and successful login pattern with no failed attempts, a known device, and a known IP address.", "evaluated_at": "2026-11-25T10:37:04.907719+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate a standard, known, and successful login pattern with no failed attempts, a known device, and a known IP address. Gemini: All input signals indicate a standard, known, and successful login pattern with no failed attempts, a known device, and a known IP address.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate a standard, known, and successful login pattern with no failed attempts, a known device, and a known IP address.", "ai_reasoning": "All input signals indicate a standard, known, and successful login pattern with no failed attempts, a known device, and a known IP address.", "evaluated_at": "2026-11-25T10:37:04.907719+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:37:04.893284+07	\N	\N	\N
c8f46d49-d4e6-4202-9967-508e540f4468	9f2905c7-ad4a-47ac-b15b-e8f86b18d251	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "ai_reasoning": "All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "evaluated_at": "2026-11-25T10:43:21.657825+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "ai_reasoning": "All input signals indicate normal login behavior, including a known device, known IP, zero failed attempts, and a low challenge duration.", "evaluated_at": "2026-11-25T10:43:21.657825+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:43:21.640946+07	\N	\N	\N
f011fa09-d688-4391-957d-f5ac76525291	3dabd308-b943-4934-9d74-a83f39926191	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 4}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 4}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, and low IP failure velocity.", "ai_reasoning": "All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, and low IP failure velocity.", "evaluated_at": "2026-11-25T10:43:53.465501+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, and low IP failure velocity. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, and low IP failure velocity.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 4}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, and low IP failure velocity.", "ai_reasoning": "All supplied login-security signals are normal, including a known device, known IP, zero failed attempts, and low IP failure velocity.", "evaluated_at": "2026-11-25T10:43:53.465501+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:43:53.454646+07	\N	\N	\N
c16f2809-5e24-418c-b45d-5ca4576e5ca9	65e9ebfc-6b29-4902-a7e1-983963d01099	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: The login attempt originates from a known device and known IP address with no failed attempts in the window and normal velocity, indicating standard, non-anomalous behavior.", "ai_reasoning": "The login attempt originates from a known device and known IP address with no failed attempts in the window and normal velocity, indicating standard, non-anomalous behavior.", "evaluated_at": "2026-11-25T10:44:24.068904+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: The login attempt originates from a known device and known IP address with no failed attempts in the window and normal velocity, indicating standard, non-anomalous behavior. Gemini: The login attempt originates from a known device and known IP address with no failed attempts in the window and normal velocity, indicating standard, non-anomalous behavior.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 10, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 1}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: The login attempt originates from a known device and known IP address with no failed attempts in the window and normal velocity, indicating standard, non-anomalous behavior.", "ai_reasoning": "The login attempt originates from a known device and known IP address with no failed attempts in the window and normal velocity, indicating standard, non-anomalous behavior.", "evaluated_at": "2026-11-25T10:44:24.068904+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 17:44:24.0554+07	\N	\N	\N
e13bcdfc-6a80-459b-bce1-8953d5a4a422	7ff2f7b0-2597-4d2f-8dc5-cc14d26e9693	3a6cd723-403b-402c-8acc-a641ac9e14f4	bfd7da27-afb1-44ec-81d8-e41ab82f28f4	0.0000	low	allow	{"signals": {"known_ip": true, "known_device": true, "login_hour_utc": 12, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 12, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All signals indicate normal login behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All signals indicate normal login behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-25T12:35:38.003930+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	{"engine": "HYBRID RULE + AI", "summary": "No configured risk rule was triggered by available signals. Gemini: All signals indicate normal login behavior: the device and IP are known, there are no failed attempts, and velocity is low. Gemini: All signals indicate normal login behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "risk_engine_v2": {"level": "LOW", "score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}, {"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "signals": {"known_ip": true, "known_device": true, "login_hour_utc": 12, "failed_attempts_window": 0, "ip_failed_velocity_high": false, "challenge_duration_seconds": 3}, "ai_error": null, "decision": "ALLOW", "ai_points": 0, "ai_status": "SUCCESS", "ai_signals": ["known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high"], "categories": [{"score": 0, "factors": [{"points": 0, "reason": "FIDO/Passkey verification succeeded", "rule_id": "AUTH_001", "category": "AUTHENTICATION", "evidence": {"fido_verified": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "AUTHENTICATION", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "Device is recognized from account history", "rule_id": "DEVICE_001", "category": "DEVICE", "evidence": {"known_device": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "DEVICE", "max_score": 20}, {"score": 0, "factors": [{"points": 0, "reason": "IP was observed in prior account login history", "rule_id": "NETWORK_001", "category": "NETWORK", "evidence": {"known_ip": true}, "triggered": true, "hard_block": false, "max_points": 20, "configured_points": 0}], "category": "NETWORK", "max_score": 20}, {"score": 0, "factors": [], "category": "LOCATION", "max_score": 15}, {"score": 0, "factors": [], "category": "BEHAVIOR", "max_score": 15}, {"score": 0, "factors": [], "category": "SESSION", "max_score": 5}, {"score": 0, "factors": [], "category": "AI_ANOMALY", "max_score": 5}], "hard_block": false, "explanation": "No configured risk rule was triggered by available signals. Gemini: All signals indicate normal login behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "ai_reasoning": "All signals indicate normal login behavior: the device and IP are known, there are no failed attempts, and velocity is low.", "evaluated_at": "2026-11-25T12:35:38.003930+00:00", "ai_confidence": 1.0, "ai_max_points": 5, "config_version": "risk-v2.0.0", "category_scores": {"device": {"max": 20, "score": 0}, "network": {"max": 20, "score": 0}, "session": {"max": 5, "score": 0}, "behavior": {"max": 15, "score": 0}, "location": {"max": 15, "score": 0}, "ai_anomaly": {"max": 5, "score": 0}, "authentication": {"max": 20, "score": 0}}, "requires_step_up": false, "ai_recommendation": "NONE", "effective_decision": "ALLOW", "hard_block_reasons": []}}	\N	2026-11-25 19:35:37.989177+07	\N	\N	\N
\.


--
-- TOC entry 5293 (class 0 OID 24589)
-- Dependencies: 239
-- Data for Name: risk_engine_v2_policies; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.risk_engine_v2_policies (id, name, config, is_active, updated_by, created_at, updated_at) FROM stdin;
7baf2af0-5a6d-4c79-bf82-9eaa496663a2	Default adaptive trust policy · Risk Engine V2	{"rules": {"AUTH_001": {"points": 0, "enabled": true}, "AUTH_002": {"points": 0, "enabled": true}, "AUTH_003": {"points": 0, "enabled": true}, "AUTH_004": {"points": 0, "enabled": true}, "AUTH_005": {"points": 0, "enabled": true}, "AUTH_006": {"points": 0, "enabled": true}, "AUTH_007": {"points": 0, "enabled": true}, "AI_ANOMALY": {"points": 0, "enabled": true}, "DEVICE_001": {"points": 0, "enabled": true}, "DEVICE_002": {"points": 10, "enabled": true}, "DEVICE_003": {"points": 3, "enabled": true}, "DEVICE_004": {"points": 10, "enabled": true}, "DEVICE_005": {"points": 20, "enabled": true}, "DEVICE_006": {"points": 0, "enabled": true}, "NETWORK_001": {"points": 0, "enabled": true}, "NETWORK_002": {"points": 5, "enabled": true}, "NETWORK_003": {"points": 5, "enabled": true}, "NETWORK_004": {"points": 15, "enabled": true}, "NETWORK_005": {"points": 20, "enabled": true}, "NETWORK_006": {"points": 10, "enabled": true}, "SESSION_001": {"points": 0, "enabled": true}, "SESSION_002": {"points": 2, "enabled": true}, "SESSION_003": {"points": 5, "enabled": true}, "SESSION_004": {"points": 0, "enabled": true}, "BEHAVIOR_001": {"points": 0, "enabled": true}, "BEHAVIOR_002": {"points": 5, "enabled": true}, "BEHAVIOR_003": {"points": 8, "enabled": true}, "BEHAVIOR_004": {"points": 12, "enabled": true}, "BEHAVIOR_005": {"points": 15, "enabled": true}, "LOCATION_001": {"points": 0, "enabled": true}, "LOCATION_002": {"points": 5, "enabled": true}, "LOCATION_003": {"points": 10, "enabled": true}, "LOCATION_004": {"points": 15, "enabled": true}}, "enabled": true, "version": "risk-v2.0.0", "ai_enabled": true, "thresholds": {"allow_max": 19, "monitor_max": 39, "step_up_max": 69}, "ai_max_points": 5, "category_caps": {"DEVICE": 20, "NETWORK": 20, "SESSION": 5, "BEHAVIOR": 15, "LOCATION": 15, "AI_ANOMALY": 5, "AUTHENTICATION": 20}, "ai_min_confidence": 0.35, "ai_timeout_seconds": 4, "velocity_window_seconds": 600, "network_failed_threshold": 5}	t	68fe342d-d683-4f74-a9a8-17104d80b0a2	2026-11-24 02:18:07.924149+07	2026-11-25 01:39:15.544893+07
\.


--
-- TOC entry 5294 (class 0 OID 24607)
-- Dependencies: 240
-- Data for Name: risk_engine_v2_policy_history; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.risk_engine_v2_policy_history (id, policy_id, actor_id, snapshot, created_at) FROM stdin;
\.


--
-- TOC entry 5285 (class 0 OID 16785)
-- Dependencies: 231
-- Data for Name: risk_feedback; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.risk_feedback (id, risk_assessment_id, labeled_by, label, note, created_at) FROM stdin;
\.


--
-- TOC entry 5277 (class 0 OID 16608)
-- Dependencies: 223
-- Data for Name: risk_policies; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.risk_policies (id, name, allow_threshold, deny_threshold, max_failed_attempts, lockout_minutes, step_up_methods, otp_ttl_seconds, session_ttl_minutes, blocked_countries, is_active, updated_by, created_at, updated_at) FROM stdin;
bfd7da27-afb1-44ec-81d8-e41ab82f28f4	Default Demo Policy	0.300	0.700	5	15	{email_otp}	300	480	{}	t	\N	2026-11-24 02:30:37.983744+07	2026-11-24 02:30:37.983744+07
\.


--
-- TOC entry 5284 (class 0 OID 16766)
-- Dependencies: 230
-- Data for Name: security_alerts; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.security_alerts (id, user_id, risk_assessment_id, type, severity, message, is_read, created_at, resolved_at) FROM stdin;
59747680-c698-4ab8-8ab1-fb06644339b8	68fe342d-d683-4f74-a9a8-17104d80b0a2	\N	high_risk_login	warning	Additional Passkey verification required (risk policy): Unrecognized device detected during login.	f	2026-11-24 02:35:10.809675+07	\N
c4f65134-51aa-496e-ace4-5586e97fa77a	68fe342d-d683-4f74-a9a8-17104d80b0a2	\N	high_risk_login	warning	Additional Passkey verification required (risk policy): Moderate risk due to multiple recent failed attempts within 10 minutes, despite a known device and normal interaction duration.	f	2026-11-24 02:37:16.576326+07	\N
26b9314a-7234-44a8-9437-b0439b652cb6	68fe342d-d683-4f74-a9a8-17104d80b0a2	\N	high_risk_login	critical	Password login blocked by adaptive security policy (high_login_risk): High frequency of failed attempts detected in a short time frame despite using a known device.	f	2026-11-24 02:45:27.338535+07	\N
8febfed8-d3e3-4bc3-9b79-66987432d0d3	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	\N	high_risk_login	warning	Additional Passkey verification required (risk policy): Unrecognized device detected during login attempt.	f	2026-11-24 21:01:21.036909+07	\N
\.


--
-- TOC entry 5289 (class 0 OID 16864)
-- Dependencies: 235
-- Data for Name: security_policy_history; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.security_policy_history (id, policy_id, actor_id, snapshot, created_at) FROM stdin;
bf2ae260-1eca-4d79-a84d-e075e491f3eb	7baf2af0-5a6d-4c79-bf82-9eaa496663a2	\N	{"name": "Default adaptive trust policy", "is_active": true, "high_risk_action": "block", "low_trust_action": "step_up", "inactive_after_days": 30, "min_device_trust_score": 40, "suspicious_drop_points": 20, "high_login_risk_threshold": 0.7}	2026-11-24 02:18:07.924149+07
2fe4ec94-63d7-47b1-8309-8ed11b60d4f6	7baf2af0-5a6d-4c79-bf82-9eaa496663a2	68fe342d-d683-4f74-a9a8-17104d80b0a2	{"id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "name": "Default adaptive trust policy", "is_active": true, "updated_at": "2026-11-24T18:34:23.224076+00:00", "scoring_config": {"version": 2, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "high_risk_action": "block", "low_trust_action": "step_up", "inactive_after_days": 30, "min_device_trust_score": 40, "suspicious_drop_points": 20, "high_login_risk_threshold": 0.7}	2026-11-25 01:34:23.207422+07
3ddb0df6-4687-43e0-93ad-d2edd3deb248	7baf2af0-5a6d-4c79-bf82-9eaa496663a2	68fe342d-d683-4f74-a9a8-17104d80b0a2	{"id": "7baf2af0-5a6d-4c79-bf82-9eaa496663a2", "name": "Default adaptive trust policy", "is_active": true, "updated_at": "2026-11-24T18:39:15.544893+00:00", "scoring_config": {"version": 3, "weights": {"device_age": 20, "active_passkeys": 25, "failure_history": 20, "successful_logins": 35}, "ai_risk_weight": 60, "device_risk_weight": 40, "device_age_cap_days": 30, "successful_login_cap": 5}, "high_risk_action": "block", "low_trust_action": "step_up", "inactive_after_days": 30, "min_device_trust_score": 40, "suspicious_drop_points": 20, "high_login_risk_threshold": 0.7}	2026-11-25 01:39:15.539612+07
\.


--
-- TOC entry 5281 (class 0 OID 16703)
-- Dependencies: 227
-- Data for Name: sessions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.sessions (id, user_id, login_attempt_id, device_id, credential_id, refresh_token_hash, ip_address, user_agent, risk_level, step_up_completed, created_at, last_active_at, expires_at, revoked_at, revoked_reason) FROM stdin;
cef08ac0-9987-4043-ad55-92514910b531	68fe342d-d683-4f74-a9a8-17104d80b0a2	9d40acf3-46c4-49eb-a090-53daa9474c45	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	81cf9a9161045aef396730da7d8c8685e5e2c841ccfe8e1f16a33a2ed521c596	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	medium	t	2026-11-24 02:35:23.489657+07	2026-11-24 02:35:23.489657+07	2026-11-24 10:35:23.494975+07	2026-11-24 02:36:40.518016+07	user_logout
0ed4720e-181b-4764-a806-99a2a7b581a5	68fe342d-d683-4f74-a9a8-17104d80b0a2	467b2bee-e6e3-423a-953c-fd36bcb05aca	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	4cdd722277f897cef95862061d0bfa32caf95b19addecc741608fb23f121cb4b	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	medium	t	2026-11-24 02:37:22.907929+07	2026-11-24 02:37:22.907929+07	2026-11-24 10:37:22.913738+07	2026-11-24 02:37:52.95677+07	user_logout
bd57d0bf-82c9-480d-863d-228f4934b653	68fe342d-d683-4f74-a9a8-17104d80b0a2	813240a4-b880-47ea-be34-e476d881f7f7	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	075727f81b13bf3f51204b74347ecd3728697a22dc5bf7631e4aa6b380c0440b	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-24 20:09:50.351173+07	2026-11-24 20:09:50.351173+07	2026-11-25 04:09:51.816101+07	2026-11-24 20:09:58.590046+07	user_logout
3933966c-ae2d-475a-944c-85b8961d8912	68fe342d-d683-4f74-a9a8-17104d80b0a2	b25e5d1a-d699-49b1-a6d2-5529d1212eb9	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	e8ed68be2b20a4dc55f6f8e1941e9ac2bc73e1a4db6b49ab0b3b992e673654b5	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-24 21:00:01.276231+07	2026-11-24 21:00:01.276231+07	2026-11-25 05:00:03.080526+07	2026-11-24 21:00:13.593953+07	user_logout
fe5542d1-d76a-4fcb-94b2-6ea1661fa20f	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	4c0b0e7c-6d79-4799-99f4-e97a571df476	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	a642c1f4783edf7ec785072c8c056d91fe243ebd6202d58211834d4652237b5e	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-24 21:02:36.273115+07	2026-11-24 21:02:36.273115+07	2026-11-25 05:02:37.571787+07	2026-11-24 21:03:43.371467+07	user_logout
62952950-1762-40f0-a658-9aa10ba4e436	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	0eb9621f-0b61-475a-8956-c4aa3b579338	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	350950a9e843caad133298b28fe4d7438b0d32359d8764a7fce9a4b3b221b6b7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-24 21:04:00.515295+07	2026-11-24 21:04:00.515295+07	2026-11-25 05:04:02.275459+07	2026-11-24 21:04:34.895106+07	user_logout
40983337-668f-483f-83eb-19ee23133434	68fe342d-d683-4f74-a9a8-17104d80b0a2	6b42dcff-1970-4a43-8279-467eb8e6b00a	75e28b1e-07e2-4586-947d-21e699ac2d5c	\N	398d9e23753f0af93351e8f3f3c4b9565626fd26475ee8f8e1cf54993ed28dce	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-24 21:25:55.141675+07	2026-11-24 21:25:55.141675+07	2026-11-25 05:25:57.894334+07	2026-11-24 21:31:17.464328+07	user_logout
ed8cb1b8-aa14-4a03-884c-89cf0a140905	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	38df6b0c-4fd9-4adc-b07d-38dea9cae797	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	059c29fdc5c1d30dcb348ac8ef823b739a9b187e784b48afe0ef5c8a8e309ad1	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-24 21:31:49.549552+07	2026-11-24 21:31:49.549552+07	2026-11-25 05:31:52.599079+07	2026-11-25 01:33:31.861129+07	user_logout
80fd8c34-0e8a-4d02-85e4-2872bc35daeb	68fe342d-d683-4f74-a9a8-17104d80b0a2	4881a951-2579-4b43-89fe-8a1266ce564f	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	01f4ff9265cb103d74517314153905397b1a0499da98c2f928f7f8a4f84340e0	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:33:54.780146+07	2026-11-25 01:33:54.780146+07	2026-11-25 09:33:56.431091+07	2026-11-25 01:34:34.848507+07	user_logout
3e55554b-2068-4ce5-8b0e-336baa4efd69	68fe342d-d683-4f74-a9a8-17104d80b0a2	b79a8acb-29c6-47a8-aa01-3c4c89b8873d	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	db794f59856412c3bfd6da6bdf41156a2eeb04e8124861b2631b2fc149cf48c0	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:34:40.03644+07	2026-11-25 01:34:40.03644+07	2026-11-25 09:34:41.471225+07	2026-11-25 01:34:53.793041+07	user_logout
233b5dde-267b-4e38-aecb-3d43895e83b9	68fe342d-d683-4f74-a9a8-17104d80b0a2	bed9a927-5e63-40d8-bc9f-ba528965f3b4	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	ecc2f2707f21a1f806fe2a8e1336554b4b5e11a2243c30d7d3c1f66b1279ffaa	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:35:05.156822+07	2026-11-25 01:35:05.156822+07	2026-11-25 09:35:06.528786+07	2026-11-25 01:35:10.87765+07	user_logout
68b8c650-17a9-475d-813a-b68878ab3b89	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	fe51f039-4b04-465f-9e6c-a5db0df3717b	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	32461cef71bac444d39f89faab561ce899d01359588caf3359f68dc3d6d459f4	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:35:40.895367+07	2026-11-25 01:35:40.895367+07	2026-11-25 09:35:42.263519+07	2026-11-25 01:38:00.639812+07	user_logout
6571b51f-2368-4622-8bd3-6dca8bf58a5b	68fe342d-d683-4f74-a9a8-17104d80b0a2	3c9a1453-8437-4e7b-96d1-e68379e35095	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	910a84bd0bab5b9a4b3a1759505101419919114b5cf3e8da13bffeab719b8e97	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:38:18.115796+07	2026-11-25 01:38:18.115796+07	2026-11-25 09:38:19.399482+07	2026-11-25 01:39:37.489869+07	user_logout
7f01df67-0a21-4b64-ac1d-8483d8557c6e	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	cc0b9024-17f2-436a-af82-943f25f9c370	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	39755a2ca72dc9324f935da7f0c0e4817f36a26f0a46f4f4d8e70c7fabc0cb73	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:40:29.130906+07	2026-11-25 01:40:29.130906+07	2026-11-25 09:40:30.227661+07	2026-11-25 01:40:43.208302+07	user_logout
465aef94-ab38-415c-a6ad-75195f803f86	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	0fb7cd3a-7cfe-405b-85b3-e49c93c2a394	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	705b883cee0fbe2d00bde953688654e02881548e0a3e764c1809c80ab1647704	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:47:50.483771+07	2026-11-25 01:47:50.483771+07	2026-11-25 09:47:51.575193+07	2026-11-25 01:51:23.068846+07	user_logout
a9e8fef3-a96e-4883-92e4-ec433e7fbf33	68fe342d-d683-4f74-a9a8-17104d80b0a2	aaed6f14-c089-42e1-af2b-1e1c53efeb1d	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	d7bc4f51f0486759fb923dd163bdc6fc1ee3d905ffa1f229d642b96e6e27f582	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 01:51:28.643993+07	2026-11-25 01:51:28.643993+07	2026-11-25 09:51:29.923601+07	2026-11-25 03:48:24.552997+07	user_logout
90a1f0e0-a5cf-4edf-8da4-14862c0c23f9	68fe342d-d683-4f74-a9a8-17104d80b0a2	f4141341-5df5-44cd-875b-d3afbc09ab2a	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	c0f51675eaefc7c64ee11b7e4ee051a2b260ceca7e5e7a84698860869f137fe2	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 03:48:32.07223+07	2026-11-25 03:48:32.07223+07	2026-11-25 11:48:33.615236+07	2026-11-25 03:48:51.394526+07	user_logout
b0b91d55-9a1e-4e83-ac7e-b6f572934cd3	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	9612eaa0-9fd8-4dfd-970e-5a642257f717	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	ae3e4c9759c49d8dd1b1faf516249ec48a7ac16daee799dd5b4dbd1931126bba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 03:49:03.774512+07	2026-11-25 03:49:03.774512+07	2026-11-25 11:49:05.816774+07	2026-11-25 03:49:36.197769+07	user_logout
ca272164-ae82-4e5c-8a3e-38eccf8cdb96	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	434397ea-fcc5-4d86-a8ca-6322c1d39775	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	7c9743999afddc13aa720748597034f12c1b1c7fb0f516d19f9864b00d1b183d	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 03:58:09.673594+07	2026-11-25 03:58:09.673594+07	2026-11-25 11:58:12.097696+07	2026-11-25 03:59:38.597477+07	user_logout
67eb9c9b-55aa-4d26-b549-b9806ac7ce94	68fe342d-d683-4f74-a9a8-17104d80b0a2	722c7d05-775a-4da6-97c2-3363596cd6e0	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	8b558655a1b86ff32543a332b80ad419bf6e4172903dfff77c83ae2a45d1b730	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 03:59:44.988825+07	2026-11-25 03:59:44.988825+07	2026-11-25 11:59:46.539536+07	2026-11-25 04:01:16.860895+07	user_logout
339d4ce0-9e31-4de5-839b-24824bb435c8	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	641b83f4-70c6-4d5f-af22-d685ad5f99a9	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	7506ba6fda76ac7558deefc9eb63c3eeeb2d6df661f1848b599c431e1f9f1fb7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 04:05:22.571162+07	2026-11-25 04:05:22.571162+07	2026-11-25 12:05:25.621615+07	2026-11-25 04:06:04.823706+07	user_logout
f4458b7b-28ab-49dd-a1f0-a3da41e69309	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	23c4ffed-d88b-492a-a311-2e500cedd31d	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	0f304e13e1af091cb1264c2eb59072e831cc9b6d45420146587079fb27896334	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 04:06:09.093344+07	2026-11-25 04:06:09.093344+07	2026-11-25 12:06:10.407294+07	2026-11-25 04:09:49.207092+07	user_logout
15032a9e-584b-42c9-84f9-7a4ebdae2223	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	bb8e449d-4fa2-43e4-8243-1af5a4697298	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	b64411fe1f850d046069980929fc49d7f6de99a82235cbd0508437de20565c04	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 04:09:58.84657+07	2026-11-25 04:09:58.84657+07	2026-11-25 12:10:04.308714+07	2026-11-25 04:11:02.093638+07	user_logout
a66eb4ca-6f29-43cb-ab64-306fd9afb477	68fe342d-d683-4f74-a9a8-17104d80b0a2	96e24f2c-0913-4a95-81da-be806cc3642c	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	561ff95522289ba3ecfdf9d7aa70e34fc56dd9453cd78e22b16dcb11e16e3dac	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 04:11:08.546141+07	2026-11-25 04:11:08.546141+07	2026-11-25 12:11:10.219406+07	\N	\N
9f02a785-7716-487c-bf0d-b8ae20e9b4bf	68fe342d-d683-4f74-a9a8-17104d80b0a2	cd90aecb-7969-4521-b084-d19658171d61	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	c4a26e167dd6246bab5551767e636d3833b21dc1a01945b41342874d37fae2eb	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 11:15:44.089288+07	2026-11-25 11:15:44.089288+07	2026-11-25 19:15:45.259801+07	2026-11-25 11:16:39.848364+07	user_logout
b8d39e96-c116-4459-9808-57fd71362bae	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	e5ba2b23-0201-4d71-9b30-05c417c6cf83	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	8bcc982e18bc4af499720f48e92cd1a6e69a066e06a7c76681dfc90ea70234dd	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 11:16:45.925291+07	2026-11-25 11:16:45.925291+07	2026-11-25 19:16:46.885841+07	2026-11-25 11:27:34.153801+07	user_logout
11a126e6-b659-480b-b58b-1ade6ccbd426	7b06672c-c930-4fe3-a4f3-6a139959414d	f3c23f49-1941-4105-84c7-4f3c57eb4531	a2fc5d22-aeca-4312-8a39-fb7d8602921e	01062fc3-0a1e-4b86-afb2-9d5f3478953b	279870a480b53e13e1829d3a825ca90d6081ddac26bf629f81940caf85e58935	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 11:27:59.722912+07	2026-11-25 11:27:59.722912+07	2026-11-25 19:28:01.065637+07	\N	\N
24729dde-fde3-4364-b04c-f59e457bdf93	68fe342d-d683-4f74-a9a8-17104d80b0a2	0b89a051-5874-4876-90dc-f07d115e6ef0	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	4f6738d51bd6d1e20d88b9ac8fd4a9d77bdaf9f151a29f9a65faff867b5106a5	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:08:26.914566+07	2026-11-25 17:08:26.914566+07	2026-11-26 01:08:28.41041+07	2026-11-25 17:08:38.415374+07	user_logout
11e9e968-c34d-45e1-9ee6-80aaaa8d3702	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	eaea74f5-a24a-4047-9d54-e3fbb69eda15	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	6c555687ff3dde2be48e0470804617d17666e0441e6dbc35f3c8d7fb7bd6b171	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:08:52.122643+07	2026-11-25 17:08:52.122643+07	2026-11-26 01:08:54.18227+07	2026-11-25 17:09:04.048024+07	user_logout
afa96a65-aed9-4363-b792-f130e9f1f3ff	68fe342d-d683-4f74-a9a8-17104d80b0a2	0036a733-afa0-4e7b-ae39-a58afef38377	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	4584e60d51a3df72b300155a32167d9f6c58c6fd5b8923895b1c816ab02a75e1	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:20:12.843104+07	2026-11-25 17:20:12.843104+07	2026-11-26 01:20:21.069057+07	2026-11-25 17:20:43.799645+07	user_logout
5d645936-9aa2-4e6f-a531-9e054faa854d	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	f501c6d8-127c-4a13-b9ac-04f49fa46737	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	abe2d196eeed56f4a4f16e7c09f88bc972bd191290cf6d588e7b483a61dd0981	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:21:51.886444+07	2026-11-25 17:21:51.886444+07	2026-11-26 01:21:57.36628+07	2026-11-25 17:28:13.784281+07	user_logout
150c074f-7993-4fff-b08e-3ce3db1eea45	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	df10d96b-80c7-4422-baae-b7e5da2fe788	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	f46cac655dc42048824cdaee4b5118b9796cec33bf71f241ad6f42da983daaab	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:28:17.575463+07	2026-11-25 17:28:17.575463+07	2026-11-26 01:28:18.971437+07	2026-11-25 17:29:40.892434+07	user_logout
6e0820d1-bbe0-44ff-b444-a89d9f54a72b	68fe342d-d683-4f74-a9a8-17104d80b0a2	127770f9-2502-45b2-907b-61994a2aea3d	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	6c40f4c110ce37aea6f4eac07b5fd5624f2c3ffd56fc3661788ac8ee4ea6d0e5	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:29:45.479944+07	2026-11-25 17:29:45.479944+07	2026-11-26 01:29:51.428215+07	2026-11-25 17:30:24.71398+07	user_logout
f91a5293-11b5-461a-9a65-b6898ee8da0e	68fe342d-d683-4f74-a9a8-17104d80b0a2	0002dfc7-60a7-441a-87e1-4185955de269	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	a81c4274201b80175dbd4f51187c6e006638fe4910673e58ffba01a9914e992b	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:31:23.870594+07	2026-11-25 17:31:23.870594+07	2026-11-26 01:31:25.194852+07	2026-11-25 17:32:05.163233+07	user_logout
9d8736b5-0500-4e00-b9ef-5a0dba2cb79e	7b06672c-c930-4fe3-a4f3-6a139959414d	0cf040ba-b4b7-423c-b374-3c3fa1ad4669	a2fc5d22-aeca-4312-8a39-fb7d8602921e	01062fc3-0a1e-4b86-afb2-9d5f3478953b	950bd8cc6fbbeaf61ae1cdc6838ec34b88016fe340813e1aef8ca876ce814bec	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:32:13.748943+07	2026-11-25 17:32:13.748943+07	2026-11-26 01:32:15.016928+07	2026-11-25 17:33:21.688385+07	user_logout
a5856aa1-6d60-41bf-9c03-655357d971e0	68fe342d-d683-4f74-a9a8-17104d80b0a2	88d7fab2-7c85-4932-bc3a-c3579040ad11	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	dad8bf8cd9f47d1205e5188749392f66194199a08bdabfe7f613bc4b52c4232b	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:33:26.773829+07	2026-11-25 17:33:26.773829+07	2026-11-26 01:33:35.011746+07	2026-11-25 17:33:53.402923+07	user_logout
85a1dc61-3e1b-4b20-8157-9a1428d6d1ec	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	511c0a76-99b2-4dcd-bea5-a49f9dd41e73	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	aa07f555f8486510caf3120651c17cf8f53b09192245f62d44015fb61f9b1805	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:36:51.595865+07	2026-11-25 17:36:51.595865+07	2026-11-26 01:36:53.043188+07	2026-11-25 17:37:00.726482+07	user_logout
e5829deb-1cc4-4b9a-8e68-7f16c31a03f2	68fe342d-d683-4f74-a9a8-17104d80b0a2	763c3598-2fac-43c1-a706-57e57c54e24c	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	3a4d91f455a03c47a1fc3f2507bb8081502edd5daff2fcd752415f03274f8c18	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:37:04.893284+07	2026-11-25 17:37:04.893284+07	2026-11-26 01:37:06.289015+07	2026-11-25 17:37:29.83271+07	user_logout
c8d3efc7-c058-4e86-a686-d6fb72a1b7cc	68fe342d-d683-4f74-a9a8-17104d80b0a2	9f2905c7-ad4a-47ac-b15b-e8f86b18d251	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	1a2d1ddef42524475b052e11dfe0fb77084bc34e51c9e1cd19baff82be581d0b	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:43:21.640946+07	2026-11-25 17:43:21.640946+07	2026-11-26 01:43:23.13037+07	2026-11-25 17:43:46.062093+07	user_logout
819beb61-a76c-417c-b924-10f0c1308c6e	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	3dabd308-b943-4934-9d74-a83f39926191	d332ef6e-d2ac-450b-b485-e05b46fb48e7	0ba3947e-e236-47e5-adfa-41b1d125a03a	7e8823e0dbb550957cbdbd91080c958c0366324dc8dfacfa02924de879381754	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:43:53.454646+07	2026-11-25 17:43:53.454646+07	2026-11-26 01:43:54.860662+07	2026-11-25 17:44:17.641104+07	user_logout
387cef09-38ab-4cc4-bc92-d2ac8cb55fa3	68fe342d-d683-4f74-a9a8-17104d80b0a2	65e9ebfc-6b29-4902-a7e1-983963d01099	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	ee6a0dccb239538cd5c27fa74a9a9afb9d1248276e57806799ec0fded70dfbb7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 17:44:24.0554+07	2026-11-25 17:44:24.0554+07	2026-11-26 01:44:25.503277+07	2026-11-25 17:44:38.965325+07	user_logout
7174c107-f6f0-4692-bf00-61600c37930e	68fe342d-d683-4f74-a9a8-17104d80b0a2	7ff2f7b0-2597-4d2f-8dc5-cc14d26e9693	75e28b1e-07e2-4586-947d-21e699ac2d5c	f951c20a-0968-456e-b062-36e1069d2099	d3b93259d11a742ec16bc5075e09160bdfe3446e83b44c62cc07639bee9ffee1	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36	low	f	2026-11-25 19:35:37.989177+07	2026-11-25 19:35:37.989177+07	2026-11-26 03:35:39.499332+07	\N	\N
\.


--
-- TOC entry 5280 (class 0 OID 16684)
-- Dependencies: 226
-- Data for Name: step_up_challenges; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.step_up_challenges (id, login_attempt_id, user_id, method, code_hash, attempts, max_attempts, status, created_at, expires_at, verified_at) FROM stdin;
9c535d8a-dbf2-4b76-ae26-e91e84a45dcb	9d40acf3-46c4-49eb-a090-53daa9474c45	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey	e5ac5b8fc0e02836ffb6d7bfcc0b657e5e3985fc0d9ac350869555ac66eb9afa	0	3	verified	2026-11-24 02:35:10.809675+07	2026-11-24 02:40:10.8078+07	2026-11-24 02:35:23.4902+07
ac3297ee-aca3-4fe0-adee-9c9d7ede8d79	467b2bee-e6e3-423a-953c-fd36bcb05aca	68fe342d-d683-4f74-a9a8-17104d80b0a2	passkey	f2b0740b6e2a7b81cfd43aa1fb7475b636bfd295d3f2e3c0c20bfd5215b784a4	0	3	verified	2026-11-24 02:37:16.576326+07	2026-11-24 02:42:16.57427+07	2026-11-24 02:37:22.90952+07
09cf23e1-f578-472a-aa66-d36cbf030513	560bb275-679c-4e3b-8b7c-83d0ad331dd6	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	passkey	3e0f16c1167cdf3db447f9e973375b1fd2cb63398a9a3cc2ea3b98e6fa722aef	0	3	pending	2026-11-24 21:01:21.036909+07	2026-11-24 21:06:21.034381+07	\N
\.


--
-- TOC entry 5292 (class 0 OID 16929)
-- Dependencies: 238
-- Data for Name: user_account_extensions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.user_account_extensions (user_id, password_hash, google_sub, google_picture_url, avatar_key, birth_date, gender, country, city, bio, contact_email, phone, phone_verified, created_at, updated_at) FROM stdin;
68fe342d-d683-4f74-a9a8-17104d80b0a2	$argon2id$v=19$m=65536,t=3,p=4$ITovz7HtmsgHWsH97WL8Pg$G5d6aGCVXBkFCbuWVrkbJQUJ/gGmjDf4chO8727eByI	\N	\N	d347583a00ae42a483666c14eb464875.webp	\N	\N	\N	\N	\N	\N	\N	f	2026-11-24 02:36:33.127168+07	2026-11-24 02:44:55.791582+07
98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	$argon2id$v=19$m=65536,t=3,p=4$TEhWDrAAr7ffLOSVsvle0A$dLACtyl+KbVOGSqWTKpCTjkv18NZXvmAG3XCwLbwa04	\N	\N	0b14b8277563483ba1922dae1594d8e7.webp	\N	\N	\N	\N	\N	\N	\N	f	2026-11-25 01:35:56.589217+07	2026-11-25 03:49:33.350397+07
7b06672c-c930-4fe3-a4f3-6a139959414d	$argon2id$v=19$m=65536,t=3,p=4$oxvMG/pM4OuEeFVaHD2GIg$28n10nmcBIAF0lwDdjYvpjXQfHyJdYBldxOZqWWcCGc	\N	\N	aca6e35b5d624010a97b7683f273ddcc.webp	\N	\N	\N	\N	\N	\N	\N	f	2026-11-25 11:28:19.994926+07	2026-11-25 11:28:43.009872+07
\.


--
-- TOC entry 5283 (class 0 OID 16748)
-- Dependencies: 229
-- Data for Name: user_behavior_profiles; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.user_behavior_profiles (user_id, usual_countries, usual_login_hours, total_success, total_failed, avg_logins_per_day, last_login_country, last_login_lat, last_login_lon, last_login_at, updated_at) FROM stdin;
\.


--
-- TOC entry 5271 (class 0 OID 16509)
-- Dependencies: 217
-- Data for Name: users; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.users (id, username, email, display_name, webauthn_user_id, role, status, email_verified, failed_attempts, locked_until, last_login_at, created_at, updated_at) FROM stdin;
3c1a3086-d7d0-4464-9bb9-3afa5e3f460e	demo	demo@example.com	Demo User	\\x11488edb6d7c74a5c3aca138c7d15b04c6594725ec52f8993cb9a3f9c753fcf3	user	active	f	0	\N	\N	2026-11-24 02:30:37.983744+07	2026-11-24 02:30:37.983744+07
98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	test1	leminh1801200885@gmail.com	minh le	\\x48b950a2a3b1a3ffe729d90ba2da9129abba076d7a84cfaf70058fb6246c062d	user	active	f	0	\N	2026-11-25 17:43:53.449444+07	2026-11-24 21:00:27.608779+07	2026-11-24 21:00:27.608779+07
68fe342d-d683-4f74-a9a8-17104d80b0a2	admin	admin@example.com	System Administrator	\\xa3ef55013ddbf7cf7d35dbd5a798a1454279fec22f91c0a284a1342222c84926	admin	active	f	0	\N	2026-11-25 19:35:37.983054+07	2026-11-24 02:30:37.983744+07	2026-11-24 02:30:37.983744+07
7b06672c-c930-4fe3-a4f3-6a139959414d	test2	leminh18012003335@gmail.com	minh le	\\x10f00e746a7ba071156364868ae77b1a28a065e741969294c0c95786c58f2b34	user	active	f	0	\N	2026-11-25 17:32:13.744461+07	2026-11-25 11:27:47.163345+07	2026-11-25 11:27:47.163345+07
\.


--
-- TOC entry 5274 (class 0 OID 16571)
-- Dependencies: 220
-- Data for Name: webauthn_challenges; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.webauthn_challenges (id, user_id, challenge, type, ip_address, created_at, expires_at, used_at) FROM stdin;
2e712bb6-f5f8-412d-9a51-9fc3f2c3b006	68fe342d-d683-4f74-a9a8-17104d80b0a2	iEW-W6Pfuc05qMgKEG2_8qt_q3qpPyaNYm3csnKQ7c4	registration	127.0.0.1	2026-11-24 02:31:44.108578+07	2026-11-24 02:36:44.113878+07	2026-11-24 02:31:50.935519+07
28976693-d80c-4be8-a24a-3562165e117f	68fe342d-d683-4f74-a9a8-17104d80b0a2	Xz7g7uEwgS6qWUe-bRiL7CabAZyfiy5p1N_BlQsF2sw	authentication	127.0.0.1	2026-11-24 02:31:55.161885+07	2026-11-24 02:36:55.162991+07	2026-11-24 02:32:02.051002+07
18744798-bb65-4819-a7b5-b0bbafb69e55	68fe342d-d683-4f74-a9a8-17104d80b0a2	8EN6XaPtrhWX8gwJdFvOKJhhZSAx_Q8F0YG-iS58j7s	authentication	127.0.0.1	2026-11-24 02:35:07.50104+07	2026-11-24 02:40:07.502438+07	2026-11-24 02:35:10.8078+07
da74384d-f6a0-4f2e-95aa-d5d9811b1072	68fe342d-d683-4f74-a9a8-17104d80b0a2	BRmfQzexgSjTuU2suCqFunPMdbgqI_20KQT3Z012LDE	authentication	127.0.0.1	2026-11-24 02:35:10.809675+07	2026-11-24 02:40:10.8078+07	2026-11-24 02:35:23.4902+07
468b1607-965e-4504-b3d0-60e9fad1e9ab	68fe342d-d683-4f74-a9a8-17104d80b0a2	hTsrHRzovaA7Y-_5691wlYHGuAElRg4d52NkRHvtR-g	authentication	127.0.0.1	2026-11-24 02:36:42.107604+07	2026-11-24 02:41:42.10887+07	2026-11-24 02:36:45.034145+07
9478b9a2-c492-43df-8e82-3abe87afbad3	68fe342d-d683-4f74-a9a8-17104d80b0a2	lvTLd_Jk25jXD7NdiZlj7MWWVQ9B7RSfUoEPPfFQoTA	authentication	127.0.0.1	2026-11-24 02:36:48.208692+07	2026-11-24 02:41:48.21147+07	\N
8bf77e69-aa27-4f4d-a5e8-9258ce9348c6	68fe342d-d683-4f74-a9a8-17104d80b0a2	yDZwgybFbvywSOo8zfsQ584-RFOffZVMweE9pH6izbk	authentication	127.0.0.1	2026-11-24 02:37:13.202474+07	2026-11-24 02:42:13.203753+07	2026-11-24 02:37:16.57427+07
8096e1e9-a215-4d5a-9e2d-9fa63b9641f8	68fe342d-d683-4f74-a9a8-17104d80b0a2	fHRPQ7sRKt2el2DgCt-AeM7ppkDrYCvVWYTymxZqZjQ	authentication	127.0.0.1	2026-11-24 02:37:16.576326+07	2026-11-24 02:42:16.57427+07	2026-11-24 02:37:22.90952+07
5e1435d7-cf98-4c60-8399-123e32b24c29	68fe342d-d683-4f74-a9a8-17104d80b0a2	RGr-WH25_YQENDV6nh7kQGa4C4fzi2z8FVsmM2SS5Zg	authentication	127.0.0.1	2026-11-24 02:45:41.980396+07	2026-11-24 02:50:41.98152+07	2026-11-24 02:45:45.163467+07
0eeed265-e52a-4cb9-b495-353c497fe324	68fe342d-d683-4f74-a9a8-17104d80b0a2	zBFlJScUWVYfN-JbwMtgf4cV_FtPlhFsutSykuRb_0U	authentication	127.0.0.1	2026-11-24 02:45:53.567805+07	2026-11-24 02:50:53.569562+07	2026-11-24 02:45:56.665407+07
422d64b6-5a2d-4798-81d2-e8b3b17bd22b	68fe342d-d683-4f74-a9a8-17104d80b0a2	dPnYrwgzR4kgiEnStTzgxGFgwTF7vZPxuA19vw0c-H4	authentication	127.0.0.1	2026-11-24 20:09:46.468563+07	2026-11-24 20:14:46.494483+07	2026-11-24 20:09:50.333277+07
d7d3cb40-c180-41ef-8125-e1ef709d9d65	68fe342d-d683-4f74-a9a8-17104d80b0a2	ZyugoZxmV1TBR2S2tvumeh6Za9i2re-107XimuNv-vc	authentication	127.0.0.1	2026-11-24 20:59:58.141521+07	2026-11-24 21:04:58.143329+07	2026-11-24 21:00:01.272786+07
6662d8b5-698a-48b1-b23d-c883d275a09a	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d2V2-SONPQifHsA2riO8zjHzDdRymgbCOxMYbMd-dew	registration	127.0.0.1	2026-11-24 21:00:27.623962+07	2026-11-24 21:05:27.628746+07	2026-11-24 21:00:34.63626+07
f4169ba9-b687-4266-996a-02d805230e1e	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	-nf6t6rl_PLfvRmYs84dfywei0CYZwbBcu9W_BE-uB0	authentication	127.0.0.1	2026-11-24 21:00:39.214919+07	2026-11-24 21:05:39.216173+07	2026-11-24 21:00:42.340424+07
fd26eb8b-8d68-4cbd-9671-2ec86b94fdd1	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	XgiQMpHApx7ljNc7dgTx5fU7yAOg7OcMKe86rTpf3Q4	authentication	127.0.0.1	2026-11-24 21:01:00.154589+07	2026-11-24 21:06:00.16003+07	2026-11-24 21:01:03.470226+07
8f1b2a7c-c27c-4a5b-9c62-7731f5a2d60f	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	X4OPN_1eC0F4mgj7oKt5_A0qWfuGbAc0MTEYmI_DCew	authentication	127.0.0.1	2026-11-24 21:01:17.409045+07	2026-11-24 21:06:17.410609+07	2026-11-24 21:01:21.034381+07
66a4bc7c-378e-4cfd-8e0e-b6565bf1bdc3	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	4JWh2qmnB2rU3b0k5t_A0jUv38IJdIZIVj4sz5bmoHI	authentication	127.0.0.1	2026-11-24 21:01:21.036909+07	2026-11-24 21:06:21.034381+07	\N
4759e648-4135-4674-ac76-16277142b508	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	RWxvB0AT0MryzoF6G4JodKizBUsPBuvDsyxudOmMfqU	authentication	127.0.0.1	2026-11-24 21:01:26.432692+07	2026-11-24 21:06:26.434026+07	2026-11-24 21:01:29.569426+07
a9f15739-43f1-43c2-b692-e098d722ff88	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	z-_dY0ST_WAGhl7gFXXbkB1M_czWNJgKlbYWaic0-ck	authentication	127.0.0.1	2026-11-24 21:01:32.985088+07	2026-11-24 21:06:32.986831+07	2026-11-24 21:01:36.066217+07
5ae35fed-f9c9-46bf-899d-3e30520c27c7	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	-G6hm_3XAp3pNgEI3SbKwv3kNOYjXxfP11-9HpcsSY4	authentication	127.0.0.1	2026-11-24 21:02:20.692676+07	2026-11-24 21:07:20.695487+07	2026-11-24 21:02:23.530754+07
08d77bbb-2999-4938-904c-d9162abdfd84	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	Tq6qUnb0eDGYAZdq8sb5je8KJdKXG4_rNz1GOMfIxwg	authentication	127.0.0.1	2026-11-24 21:02:25.813539+07	2026-11-24 21:07:25.81519+07	2026-11-24 21:02:28.535786+07
ed44da6b-d8fc-41e5-9d64-5c2daa0fdcce	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	FOcq6TM0qoWgCMr9iJgfgqFT3GEXYfcvMKAnRrPNgWI	authentication	127.0.0.1	2026-11-24 21:02:33.375674+07	2026-11-24 21:07:33.377402+07	2026-11-24 21:02:36.270822+07
7baf6ec9-1c46-4bb8-95d5-da2a86a0155f	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	d--ViClGUGu5cD03cGirVjYsBD5Kvua8-Giqgauixa4	authentication	127.0.0.1	2026-11-24 21:03:57.333706+07	2026-11-24 21:08:57.334857+07	2026-11-24 21:04:00.511583+07
d97d07f4-34c7-4243-9815-f80cb4b64491	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	dGHAO0AVP8WflwXi1O55clDI1-gXhgpgfUCvkQeQ3xM	authentication	127.0.0.1	2026-11-24 21:31:23.607955+07	2026-11-24 21:36:23.610668+07	2026-11-24 21:31:26.56746+07
f0e4c533-74df-4762-b7f9-6b773fa58822	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	HXdvGtKQbzFtEGy2qpohyKQuSi9Zp7LY6cnx3Cj3m5c	authentication	127.0.0.1	2026-11-24 21:31:29.72106+07	2026-11-24 21:36:29.724499+07	2026-11-24 21:31:32.355177+07
c7b2902e-a8b7-45fc-8b69-13e040ca3ecf	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	1SifemWx8K_9NuDGfGJGepHSdDpG_rHXj-MQgTTtIc8	authentication	127.0.0.1	2026-11-24 21:31:42.099657+07	2026-11-24 21:36:42.100661+07	2026-11-24 21:31:44.804903+07
daf61759-af9f-4ae3-b177-aee55896fd5a	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	GJwBi5Of-uSQGyS_spRBO_AGhfakFp2HVwImt8lwoEQ	authentication	127.0.0.1	2026-11-24 21:31:47.186207+07	2026-11-24 21:36:47.187546+07	2026-11-24 21:31:49.547317+07
f7b11ada-f8c7-4b78-be07-53ebbb1dad99	68fe342d-d683-4f74-a9a8-17104d80b0a2	jbigZ0fYnms7-wI7YAOFVprtgWxBG72WyOFEWI8BNlc	authentication	127.0.0.1	2026-11-25 01:33:51.644154+07	2026-11-25 01:38:51.649281+07	2026-11-25 01:33:54.76797+07
1d4f1207-840f-4351-8a86-53573dc5a5c8	68fe342d-d683-4f74-a9a8-17104d80b0a2	dvtpXw0-4oRW8QT1D1uyBd-5G2sZbfWERfd_ffFVlNk	authentication	127.0.0.1	2026-11-25 01:34:36.949171+07	2026-11-25 01:39:36.955365+07	2026-11-25 01:34:40.034156+07
43f359ea-17f5-4ffb-b34b-0e5e74562bec	68fe342d-d683-4f74-a9a8-17104d80b0a2	D79Nx9smlEdxFMBqTfczm4XnOlpFJ_RL8K3LV2AJ0x0	authentication	127.0.0.1	2026-11-25 01:34:57.293075+07	2026-11-25 01:39:57.294312+07	2026-11-25 01:35:00.087979+07
b33a7737-292d-4c34-ad50-6550551c48b3	68fe342d-d683-4f74-a9a8-17104d80b0a2	zpawSVefsXIHcvnKygMdig4AYRO-dm-pzswRqb0hgV4	authentication	127.0.0.1	2026-11-25 01:35:02.753148+07	2026-11-25 01:40:02.754504+07	2026-11-25 01:35:05.154939+07
ec80ce66-3a24-4083-818a-f49fc9b9207d	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	ivctzLcIcN4DIf6Cay8qdktSTJcAFpM-PHakztnvCFA	authentication	127.0.0.1	2026-11-25 01:35:16.519088+07	2026-11-25 01:40:16.521552+07	2026-11-25 01:35:19.181374+07
dfbc99df-965f-4357-a9cd-88754264664d	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	sIklHRivr_qnDHFz0HeOhi7PDuPaw8FSk3JpnyxRGzM	authentication	127.0.0.1	2026-11-25 01:35:25.116141+07	2026-11-25 01:40:25.117756+07	2026-11-25 01:35:28.122689+07
ee77b28e-9165-414a-94bb-31b6371bb7fc	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	jD95PMSWoDulyHifQm9pSiBhooWXa7UzYQXRLLlswBo	authentication	127.0.0.1	2026-11-25 01:35:30.192961+07	2026-11-25 01:40:30.194068+07	2026-11-25 01:35:33.890151+07
b162b23a-316b-40ea-ba78-00e6d88b682d	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	XOq8cnmMvP-EM88RHLEBspp-n9ZXSnGhnpYKvymIG8E	authentication	127.0.0.1	2026-11-25 01:35:37.361529+07	2026-11-25 01:40:37.363332+07	2026-11-25 01:35:40.892987+07
129539ba-1e9c-4f50-9990-e85a8f6e1443	68fe342d-d683-4f74-a9a8-17104d80b0a2	DHCt4kwC-cac4VylauHxIo0uhoMU2NE09EYeO9mfO3s	authentication	127.0.0.1	2026-11-25 01:38:08.401632+07	2026-11-25 01:43:08.40346+07	2026-11-25 01:38:10.828167+07
4c6a7c7a-5166-4e96-bccd-a23f791aedce	68fe342d-d683-4f74-a9a8-17104d80b0a2	xTJgYv4MsRoJLLM4zHCEwyIVL3WpXVRmiqPeeziPklM	authentication	127.0.0.1	2026-11-25 01:38:15.57836+07	2026-11-25 01:43:15.582184+07	2026-11-25 01:38:18.112081+07
b1c280c1-752c-4eb3-83fe-934b2553f3bf	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	v_n_5hI6ZgNf4BH_Hwhu3T2Arwx4DrvvX3Uu-g1CeK8	authentication	127.0.0.1	2026-11-25 01:39:51.912548+07	2026-11-25 01:44:51.913731+07	2026-11-25 01:39:54.81883+07
3cf286af-e6ac-4fed-b7f9-aba14d80c1cc	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	MIKMgA9ovcLGacG1T7r_9q_bpPyeXSc1MiEpeySZfJs	authentication	127.0.0.1	2026-11-25 01:39:57.485334+07	2026-11-25 01:44:57.488876+07	2026-11-25 01:40:00.639177+07
56e94be2-28e9-4ae9-aa97-d1711b603cff	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	K18TDc0cGsys0LoIBWji7ouJB43-aaU0g5ZIAWZ7q9M	authentication	127.0.0.1	2026-11-25 01:40:10.119706+07	2026-11-25 01:45:10.121099+07	2026-11-25 01:40:12.736531+07
2209c2e8-f233-41d6-9e7c-f0ddca3652a1	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	ONJgK1QJhglCaInnLdsLC0h5QM13ij9xEKj1RJmkc7Q	authentication	127.0.0.1	2026-11-25 01:40:25.72334+07	2026-11-25 01:45:25.725+07	2026-11-25 01:40:29.128631+07
79a25f33-2a7c-4649-899f-86db396ec5a0	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	Wp8z8VRt8UELmI1w-h_NK75LRz0dTnDyU-AKOqKx-XM	authentication	127.0.0.1	2026-11-25 01:47:16.598529+07	2026-11-25 01:52:16.599769+07	2026-11-25 01:47:19.666063+07
1c0be5ac-66c6-4243-a9f3-720295d47e29	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	OtXWhGqg-EkjTbhFLnNMIz8147816bhfMQq3jkDk6Ig	authentication	127.0.0.1	2026-11-25 01:47:21.70734+07	2026-11-25 01:52:21.70856+07	2026-11-25 01:47:26.332148+07
63244b45-90ec-4c34-abf3-7267e626844b	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	pZ5puA7hzDeCck_QFQLbu9HcaX3MReBVExfyYzSKxTU	authentication	127.0.0.1	2026-11-25 01:47:28.387668+07	2026-11-25 01:52:28.3891+07	2026-11-25 01:47:30.838784+07
655d609a-0239-4ced-8cd5-b9e019be4908	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	kkcqjtr4iKgSSIygYdi3dYRSnoxNo0MUTKQClK49nQY	authentication	127.0.0.1	2026-11-25 01:47:41.849783+07	2026-11-25 01:52:41.850851+07	2026-11-25 01:47:44.935776+07
d56223d6-ed96-40c1-8631-86d63409534c	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	J87kKZstrbL3HNCSot75rdJfrsfqIsB9ZSseZJ6OZyw	authentication	127.0.0.1	2026-11-25 01:47:47.684515+07	2026-11-25 01:52:47.686252+07	2026-11-25 01:47:50.481514+07
fccaee9b-eff0-45d2-aa74-3db1d240b1c6	68fe342d-d683-4f74-a9a8-17104d80b0a2	_xyZvf3uyzdWrK_qUArAgEqSUPviiknwXbyGlgWc4VM	authentication	127.0.0.1	2026-11-25 01:51:25.732648+07	2026-11-25 01:56:25.734025+07	2026-11-25 01:51:28.636045+07
115c807c-5cee-4b2d-9dbd-d73a8b7517d9	68fe342d-d683-4f74-a9a8-17104d80b0a2	NCcVzHCaxkFUlSvS-_pXz2ulLdxD5GTSzkk9z9Ad51Q	authentication	127.0.0.1	2026-11-25 03:48:28.606127+07	2026-11-25 03:53:28.622434+07	2026-11-25 03:48:32.062836+07
1c305d29-5559-4a6c-ad31-75114bd04832	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	k_cjLg4HrwvFME9DhsCPaTjKVdTDzOHtX2bgFSlygTc	authentication	127.0.0.1	2026-11-25 03:49:00.854658+07	2026-11-25 03:54:00.859166+07	2026-11-25 03:49:03.769439+07
27004aca-5c67-461b-a930-eaa3a2dd51d8	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	4Dw09VXdwKIe0cVVoIB_oS-g60CtVJ5LnMPr1YEyWio	authentication	127.0.0.1	2026-11-25 03:58:06.163465+07	2026-11-25 04:03:06.16803+07	2026-11-25 03:58:09.671176+07
7ec04366-d613-40e9-b78e-31001eff47d8	68fe342d-d683-4f74-a9a8-17104d80b0a2	HHyUj-380BVCA__XXLwlZgurGcv-TwyflWJ3l6P55RM	authentication	127.0.0.1	2026-11-25 03:59:41.87021+07	2026-11-25 04:04:41.875411+07	2026-11-25 03:59:44.984316+07
633ce185-a196-499f-8253-ee5163258eb5	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	2f8PJSi1_CfnqQ1yBeDTOYRi-7GSxRxLNgdf7_5Jm8c	authentication	127.0.0.1	2026-11-25 04:05:20.292729+07	2026-11-25 04:10:20.302252+07	2026-11-25 04:05:22.55759+07
75bfd804-1fe6-484d-a8d5-dbfbebdfd1ee	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	Qrixp8_HwnaIXYWpdLzxyCfDkXh7Sxs9shJd7igMFqA	authentication	127.0.0.1	2026-11-25 04:06:06.036081+07	2026-11-25 04:11:06.041224+07	2026-11-25 04:06:09.091009+07
349b3688-5aaa-4174-81f4-6e6abe6a9630	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	nlEc0nnTFKsHSCEHlH5SY2kULShfEcSka0Iow44Uzz8	authentication	127.0.0.1	2026-11-25 04:09:55.518262+07	2026-11-25 04:14:55.526457+07	2026-11-25 04:09:58.83156+07
ec65a051-d1bd-4c28-8937-0d1842297f46	68fe342d-d683-4f74-a9a8-17104d80b0a2	shhv81gwPJnNN9lOw9CrwkSwclD5ChUkTuJGb2UpoVA	authentication	127.0.0.1	2026-11-25 04:11:05.269009+07	2026-11-25 04:16:05.272941+07	2026-11-25 04:11:08.543366+07
60be3fa0-5342-4e22-88e9-8c49e09e2504	68fe342d-d683-4f74-a9a8-17104d80b0a2	ETOHZN-4s12BOdh-zjL5VVAnQqJMdodcBqxju2IaU-o	authentication	127.0.0.1	2026-11-25 11:15:40.550245+07	2026-11-25 11:20:40.593725+07	2026-11-25 11:15:44.071777+07
f921d669-c3bb-4d0a-882f-297123ce66c7	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	TqWcXWAkVG6HH8q0HJ7IWb5ewT13KomusvSvmA2ySfY	authentication	127.0.0.1	2026-11-25 11:16:43.046868+07	2026-11-25 11:21:43.05146+07	2026-11-25 11:16:45.923032+07
8b2ec25e-16ef-4cfa-b3bf-bd3b0b33de18	7b06672c-c930-4fe3-a4f3-6a139959414d	co0EesQboEuC_VDBr5zuPfTfcNqzTtdUlTOIAuNBiBc	registration	127.0.0.1	2026-11-25 11:27:47.183694+07	2026-11-25 11:32:47.185536+07	2026-11-25 11:27:55.215043+07
150be648-af2e-4509-904c-bfcc1aa2be5f	7b06672c-c930-4fe3-a4f3-6a139959414d	Xx8ucTksjYKcu6sgP-9utpQVi2gSwEXCZV_Ub5juzv4	authentication	127.0.0.1	2026-11-25 11:27:57.145927+07	2026-11-25 11:32:57.152045+07	2026-11-25 11:27:59.718578+07
42721d7a-8bcc-470f-aab4-74de31588ff0	68fe342d-d683-4f74-a9a8-17104d80b0a2	Mz09Hn03mw9HhvQadPQnBvzE_2zHYsQBZUZ3BH-30Ls	authentication	127.0.0.1	2026-11-25 17:08:23.902612+07	2026-11-25 17:13:23.933082+07	2026-11-25 17:08:26.90169+07
bfd7fdd0-167b-4708-9cc6-2e33b670ab98	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	IlGd6ya0MUMu9EIoxVTPQ2pqya1Hq0vG2G7SSd5F32E	authentication	127.0.0.1	2026-11-25 17:08:41.701917+07	2026-11-25 17:13:41.705301+07	2026-11-25 17:08:52.1193+07
87e33dba-7a58-47db-800d-4c5847a4890e	68fe342d-d683-4f74-a9a8-17104d80b0a2	pGRyaJJ1pvXscYsIIY9K17J7Eu_g6IYCujVsDOfxpSs	authentication	127.0.0.1	2026-11-25 17:20:10.245039+07	2026-11-25 17:25:10.272973+07	2026-11-25 17:20:12.833968+07
3f6f2342-f6b1-4902-bf3c-7fbcf031cff0	68fe342d-d683-4f74-a9a8-17104d80b0a2	T2UrBWEMV6xb5l3E7Yc2Qr4oifB2YfvkJWn1fZrbqd8	authentication	127.0.0.1	2026-11-25 17:21:46.437643+07	2026-11-25 17:26:46.44537+07	\N
a12d70ff-b154-47bd-abe6-8b2a95e6646f	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	yF4M1WNoVhkyAzXq7Y7LgNhcJc97w2hqixCOi3Suqyg	authentication	127.0.0.1	2026-11-25 17:21:50.339144+07	2026-11-25 17:26:50.344726+07	2026-11-25 17:21:51.882083+07
81a2df6e-a402-460e-8d7f-ad36e5f64cf0	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	9SbLAD_qUEsARh0JbMWd0GxV5x8Q5F6jxItyw-zRFkw	authentication	127.0.0.1	2026-11-25 17:28:15.334988+07	2026-11-25 17:33:15.342656+07	2026-11-25 17:28:17.572986+07
f603e014-3661-4a9d-8e77-6d7ca64091d3	68fe342d-d683-4f74-a9a8-17104d80b0a2	L4fHosZVhVwAotRvafDyzGq_ZQPn1YHEp-AcKM3uDA4	authentication	127.0.0.1	2026-11-25 17:29:44.091282+07	2026-11-25 17:34:44.10104+07	2026-11-25 17:29:45.475432+07
a17ea915-fdd2-4abd-86d0-5171e72c4840	68fe342d-d683-4f74-a9a8-17104d80b0a2	lZ994xF_1TeK5IPflLy9TYO49Nv7962_RjQ5e0SnhRo	authentication	127.0.0.1	2026-11-25 17:31:21.72986+07	2026-11-25 17:36:21.742836+07	2026-11-25 17:31:23.866232+07
55d6daab-1727-41dd-baed-35430eebd606	7b06672c-c930-4fe3-a4f3-6a139959414d	2M7FnCyrdEEQzPMbGdHn7mWVLaRnlvtb6G-zlX64V9Q	authentication	127.0.0.1	2026-11-25 17:32:12.059757+07	2026-11-25 17:37:12.07118+07	2026-11-25 17:32:13.744461+07
b1b0af02-a8c1-4dcc-b6ba-6a9262f1b5eb	68fe342d-d683-4f74-a9a8-17104d80b0a2	95FgExqwC56AT7TfEwFEAEr6OeXNsf9HTRZrGr909_0	authentication	127.0.0.1	2026-11-25 17:33:24.436632+07	2026-11-25 17:38:24.440467+07	2026-11-25 17:33:26.770968+07
2eaf7288-5ca8-4490-958b-e26582c5fd7c	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	OKnDfZYvx_MAM43kNKh-o1zFdnv-lgGMLWob3Y9R024	authentication	127.0.0.1	2026-11-25 17:36:49.254022+07	2026-11-25 17:41:49.257354+07	2026-11-25 17:36:51.590996+07
2da5abef-9b47-444d-ac0f-bc64a4c1288a	68fe342d-d683-4f74-a9a8-17104d80b0a2	oyqXYwWKa6anwjRgh-UozlRAIymTR1Lazv6Zz4wvb_A	authentication	127.0.0.1	2026-11-25 17:37:02.93107+07	2026-11-25 17:42:02.936256+07	2026-11-25 17:37:04.891232+07
fae21ce7-7dd1-4df4-9302-510329bd95e8	68fe342d-d683-4f74-a9a8-17104d80b0a2	sAfhea6c0NdGpcCb1h4wspRjFPMk84lAqhXafZ5ZIy4	authentication	127.0.0.1	2026-11-25 17:43:19.962292+07	2026-11-25 17:48:19.989066+07	2026-11-25 17:43:21.629298+07
a50a25f7-542a-4bf4-ad1c-5bb9d020d9d8	98fa1665-6aa2-4a5c-a4a4-8205aca1d0fc	nfVLJcckzsz65W5oONjrHt4B3DB9NsFcoITyyVxn2ho	authentication	127.0.0.1	2026-11-25 17:43:49.217728+07	2026-11-25 17:48:49.231691+07	2026-11-25 17:43:53.449444+07
0bfd8af9-7de0-40dc-a6a8-99d4b41213a1	68fe342d-d683-4f74-a9a8-17104d80b0a2	yhlymakxuyhXUHBWdLvQDmEg4UVlVMZpc-NaUydZOto	authentication	127.0.0.1	2026-11-25 17:44:22.086727+07	2026-11-25 17:49:22.090546+07	2026-11-25 17:44:24.045116+07
fe0629fb-56ca-45ca-976e-be356aac7c17	68fe342d-d683-4f74-a9a8-17104d80b0a2	hQwxhxSBAtyCGoGSP58IB56a4gSi6gGMdol6GQTIUD0	authentication	127.0.0.1	2026-11-25 19:35:34.954557+07	2026-11-25 19:40:34.959937+07	2026-11-25 19:35:37.983054+07
\.


--
-- TOC entry 5302 (class 0 OID 0)
-- Dependencies: 232
-- Name: audit_logs_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.audit_logs_id_seq', 103, true);


--
-- TOC entry 5007 (class 2606 OID 16605)
-- Name: ai_models ai_models_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.ai_models
    ADD CONSTRAINT ai_models_pkey PRIMARY KEY (id);


--
-- TOC entry 5049 (class 2606 OID 16813)
-- Name: audit_logs audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);


--
-- TOC entry 4995 (class 2606 OID 16560)
-- Name: credentials credentials_credential_id_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT credentials_credential_id_key UNIQUE (credential_id);


--
-- TOC entry 4997 (class 2606 OID 16558)
-- Name: credentials credentials_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT credentials_pkey PRIMARY KEY (id);


--
-- TOC entry 5063 (class 2606 OID 16913)
-- Name: device_security_events device_security_events_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_security_events
    ADD CONSTRAINT device_security_events_pkey PRIMARY KEY (id);


--
-- TOC entry 5052 (class 2606 OID 16857)
-- Name: device_trust_policies device_trust_policies_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_trust_policies
    ADD CONSTRAINT device_trust_policies_name_key UNIQUE (name);


--
-- TOC entry 5054 (class 2606 OID 16855)
-- Name: device_trust_policies device_trust_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_trust_policies
    ADD CONSTRAINT device_trust_policies_pkey PRIMARY KEY (id);


--
-- TOC entry 5060 (class 2606 OID 16893)
-- Name: device_trust_scores device_trust_scores_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_trust_scores
    ADD CONSTRAINT device_trust_scores_pkey PRIMARY KEY (id);


--
-- TOC entry 4990 (class 2606 OID 16538)
-- Name: devices devices_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT devices_pkey PRIMARY KEY (id);


--
-- TOC entry 5083 (class 2606 OID 32812)
-- Name: email_outbox email_outbox_idempotency_key_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_outbox
    ADD CONSTRAINT email_outbox_idempotency_key_key UNIQUE (idempotency_key);


--
-- TOC entry 5085 (class 2606 OID 32810)
-- Name: email_outbox email_outbox_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_outbox
    ADD CONSTRAINT email_outbox_pkey PRIMARY KEY (id);


--
-- TOC entry 5005 (class 2606 OID 16591)
-- Name: email_verification_tokens email_verification_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_verification_tokens
    ADD CONSTRAINT email_verification_tokens_pkey PRIMARY KEY (id);


--
-- TOC entry 5017 (class 2606 OID 16643)
-- Name: login_attempts login_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT login_attempts_pkey PRIMARY KEY (id);


--
-- TOC entry 5080 (class 2606 OID 32784)
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- TOC entry 5035 (class 2606 OID 16740)
-- Name: recovery_codes recovery_codes_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.recovery_codes
    ADD CONSTRAINT recovery_codes_pkey PRIMARY KEY (id);


--
-- TOC entry 5022 (class 2606 OID 16668)
-- Name: risk_assessments risk_assessments_login_attempt_id_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT risk_assessments_login_attempt_id_key UNIQUE (login_attempt_id);


--
-- TOC entry 5024 (class 2606 OID 16666)
-- Name: risk_assessments risk_assessments_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT risk_assessments_pkey PRIMARY KEY (id);


--
-- TOC entry 5070 (class 2606 OID 24600)
-- Name: risk_engine_v2_policies risk_engine_v2_policies_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_engine_v2_policies
    ADD CONSTRAINT risk_engine_v2_policies_name_key UNIQUE (name);


--
-- TOC entry 5072 (class 2606 OID 24598)
-- Name: risk_engine_v2_policies risk_engine_v2_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_engine_v2_policies
    ADD CONSTRAINT risk_engine_v2_policies_pkey PRIMARY KEY (id);


--
-- TOC entry 5076 (class 2606 OID 24614)
-- Name: risk_engine_v2_policy_history risk_engine_v2_policy_history_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_engine_v2_policy_history
    ADD CONSTRAINT risk_engine_v2_policy_history_pkey PRIMARY KEY (id);


--
-- TOC entry 5045 (class 2606 OID 16792)
-- Name: risk_feedback risk_feedback_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT risk_feedback_pkey PRIMARY KEY (id);


--
-- TOC entry 5011 (class 2606 OID 16627)
-- Name: risk_policies risk_policies_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_policies
    ADD CONSTRAINT risk_policies_name_key UNIQUE (name);


--
-- TOC entry 5013 (class 2606 OID 16625)
-- Name: risk_policies risk_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_policies
    ADD CONSTRAINT risk_policies_pkey PRIMARY KEY (id);


--
-- TOC entry 5042 (class 2606 OID 16774)
-- Name: security_alerts security_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_alerts
    ADD CONSTRAINT security_alerts_pkey PRIMARY KEY (id);


--
-- TOC entry 5058 (class 2606 OID 16871)
-- Name: security_policy_history security_policy_history_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_policy_history
    ADD CONSTRAINT security_policy_history_pkey PRIMARY KEY (id);


--
-- TOC entry 5030 (class 2606 OID 16712)
-- Name: sessions sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT sessions_pkey PRIMARY KEY (id);


--
-- TOC entry 5032 (class 2606 OID 16714)
-- Name: sessions sessions_refresh_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT sessions_refresh_token_hash_key UNIQUE (refresh_token_hash);


--
-- TOC entry 5027 (class 2606 OID 16692)
-- Name: step_up_challenges step_up_challenges_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.step_up_challenges
    ADD CONSTRAINT step_up_challenges_pkey PRIMARY KEY (id);


--
-- TOC entry 4993 (class 2606 OID 16540)
-- Name: devices uq_device_per_user; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT uq_device_per_user UNIQUE (user_id, fingerprint_hash);


--
-- TOC entry 5047 (class 2606 OID 16794)
-- Name: risk_feedback uq_feedback_per_reviewer; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT uq_feedback_per_reviewer UNIQUE (risk_assessment_id, labeled_by);


--
-- TOC entry 5009 (class 2606 OID 16607)
-- Name: ai_models uq_model_version; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.ai_models
    ADD CONSTRAINT uq_model_version UNIQUE (name, version);


--
-- TOC entry 5037 (class 2606 OID 16742)
-- Name: recovery_codes uq_recovery_code; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.recovery_codes
    ADD CONSTRAINT uq_recovery_code UNIQUE (user_id, code_hash);


--
-- TOC entry 5066 (class 2606 OID 16941)
-- Name: user_account_extensions uq_user_account_extensions_google_sub; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_account_extensions
    ADD CONSTRAINT uq_user_account_extensions_google_sub UNIQUE (google_sub);


--
-- TOC entry 5068 (class 2606 OID 16939)
-- Name: user_account_extensions user_account_extensions_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_account_extensions
    ADD CONSTRAINT user_account_extensions_pkey PRIMARY KEY (user_id);


--
-- TOC entry 5039 (class 2606 OID 16760)
-- Name: user_behavior_profiles user_behavior_profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_behavior_profiles
    ADD CONSTRAINT user_behavior_profiles_pkey PRIMARY KEY (user_id);


--
-- TOC entry 4982 (class 2606 OID 16525)
-- Name: users users_email_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_key UNIQUE (email);


--
-- TOC entry 4984 (class 2606 OID 16521)
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- TOC entry 4986 (class 2606 OID 16523)
-- Name: users users_username_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_username_key UNIQUE (username);


--
-- TOC entry 4988 (class 2606 OID 16527)
-- Name: users users_webauthn_user_id_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_webauthn_user_id_key UNIQUE (webauthn_user_id);


--
-- TOC entry 5001 (class 2606 OID 16580)
-- Name: webauthn_challenges webauthn_challenges_challenge_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.webauthn_challenges
    ADD CONSTRAINT webauthn_challenges_challenge_key UNIQUE (challenge);


--
-- TOC entry 5003 (class 2606 OID 16578)
-- Name: webauthn_challenges webauthn_challenges_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.webauthn_challenges
    ADD CONSTRAINT webauthn_challenges_pkey PRIMARY KEY (id);


--
-- TOC entry 5040 (class 1259 OID 16830)
-- Name: idx_alerts_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_alerts_user ON public.security_alerts USING btree (user_id);


--
-- TOC entry 5018 (class 1259 OID 16824)
-- Name: idx_assessments_login; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_assessments_login ON public.risk_assessments USING btree (login_attempt_id);


--
-- TOC entry 5019 (class 1259 OID 16825)
-- Name: idx_assessments_model; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_assessments_model ON public.risk_assessments USING btree (model_id);


--
-- TOC entry 5020 (class 1259 OID 16826)
-- Name: idx_assessments_policy; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_assessments_policy ON public.risk_assessments USING btree (policy_id);


--
-- TOC entry 5014 (class 1259 OID 16823)
-- Name: idx_attempts_ip_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_attempts_ip_time ON public.login_attempts USING btree (ip_address, created_at);


--
-- TOC entry 5015 (class 1259 OID 16822)
-- Name: idx_attempts_user_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_attempts_user_time ON public.login_attempts USING btree (user_id, created_at);


--
-- TOC entry 5050 (class 1259 OID 16832)
-- Name: idx_audit_actor; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_audit_actor ON public.audit_logs USING btree (actor_id);


--
-- TOC entry 4999 (class 1259 OID 16821)
-- Name: idx_challenges_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_challenges_user ON public.webauthn_challenges USING btree (user_id);


--
-- TOC entry 4998 (class 1259 OID 16820)
-- Name: idx_credentials_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_credentials_user ON public.credentials USING btree (user_id);


--
-- TOC entry 4991 (class 1259 OID 16819)
-- Name: idx_devices_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_devices_user ON public.devices USING btree (user_id);


--
-- TOC entry 5043 (class 1259 OID 16831)
-- Name: idx_feedback_assessment; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_feedback_assessment ON public.risk_feedback USING btree (risk_assessment_id);


--
-- TOC entry 5033 (class 1259 OID 16829)
-- Name: idx_recovery_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_recovery_user ON public.recovery_codes USING btree (user_id);


--
-- TOC entry 5028 (class 1259 OID 16828)
-- Name: idx_sessions_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_sessions_user ON public.sessions USING btree (user_id);


--
-- TOC entry 5025 (class 1259 OID 16827)
-- Name: idx_stepup_login; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_stepup_login ON public.step_up_challenges USING btree (login_attempt_id);


--
-- TOC entry 5064 (class 1259 OID 16924)
-- Name: ix_device_security_events_owner_device_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_device_security_events_owner_device_time ON public.device_security_events USING btree (user_id, device_id, occurred_at DESC);


--
-- TOC entry 5061 (class 1259 OID 16904)
-- Name: ix_device_trust_scores_owner_device_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_device_trust_scores_owner_device_time ON public.device_trust_scores USING btree (user_id, device_id, calculated_at DESC);


--
-- TOC entry 5086 (class 1259 OID 32818)
-- Name: ix_email_outbox_pending_due; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_email_outbox_pending_due ON public.email_outbox USING btree (next_attempt_at, created_at) WHERE ((status)::text = 'PENDING'::text);


--
-- TOC entry 5087 (class 1259 OID 32819)
-- Name: ix_email_outbox_processing_lease; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_email_outbox_processing_lease ON public.email_outbox USING btree (locked_at) WHERE ((status)::text = 'PROCESSING'::text);


--
-- TOC entry 5077 (class 1259 OID 32791)
-- Name: ix_notifications_user_created; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_notifications_user_created ON public.notifications USING btree (user_id, created_at DESC);


--
-- TOC entry 5078 (class 1259 OID 32790)
-- Name: ix_notifications_user_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_notifications_user_id ON public.notifications USING btree (user_id);


--
-- TOC entry 5074 (class 1259 OID 24625)
-- Name: ix_risk_engine_v2_policy_history_policy_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_risk_engine_v2_policy_history_policy_id ON public.risk_engine_v2_policy_history USING btree (policy_id);


--
-- TOC entry 5056 (class 1259 OID 16882)
-- Name: ix_security_policy_history_policy_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX ix_security_policy_history_policy_time ON public.security_policy_history USING btree (policy_id, created_at DESC);


--
-- TOC entry 5055 (class 1259 OID 16863)
-- Name: uq_device_trust_policies_one_active; Type: INDEX; Schema: public; Owner: postgres
--

CREATE UNIQUE INDEX uq_device_trust_policies_one_active ON public.device_trust_policies USING btree (is_active) WHERE is_active;


--
-- TOC entry 5081 (class 1259 OID 32792)
-- Name: uq_notifications_recipient_event; Type: INDEX; Schema: public; Owner: postgres
--

CREATE UNIQUE INDEX uq_notifications_recipient_event ON public.notifications USING btree (user_id, related_event_id);


--
-- TOC entry 5073 (class 1259 OID 24606)
-- Name: uq_risk_engine_v2_one_active; Type: INDEX; Schema: public; Owner: postgres
--

CREATE UNIQUE INDEX uq_risk_engine_v2_one_active ON public.risk_engine_v2_policies USING btree (is_active) WHERE (is_active = true);


--
-- TOC entry 5118 (class 2606 OID 16919)
-- Name: device_security_events device_security_events_device_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_security_events
    ADD CONSTRAINT device_security_events_device_id_fkey FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE CASCADE;


--
-- TOC entry 5119 (class 2606 OID 16914)
-- Name: device_security_events device_security_events_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_security_events
    ADD CONSTRAINT device_security_events_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5113 (class 2606 OID 16858)
-- Name: device_trust_policies device_trust_policies_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_trust_policies
    ADD CONSTRAINT device_trust_policies_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5116 (class 2606 OID 16899)
-- Name: device_trust_scores device_trust_scores_device_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_trust_scores
    ADD CONSTRAINT device_trust_scores_device_id_fkey FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE CASCADE;


--
-- TOC entry 5117 (class 2606 OID 16894)
-- Name: device_trust_scores device_trust_scores_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_trust_scores
    ADD CONSTRAINT device_trust_scores_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5125 (class 2606 OID 32813)
-- Name: email_outbox email_outbox_recipient_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_outbox
    ADD CONSTRAINT email_outbox_recipient_user_id_fkey FOREIGN KEY (recipient_user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5108 (class 2606 OID 16780)
-- Name: security_alerts fk_alerts_assessment; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_alerts
    ADD CONSTRAINT fk_alerts_assessment FOREIGN KEY (risk_assessment_id) REFERENCES public.risk_assessments(id) ON DELETE SET NULL;


--
-- TOC entry 5109 (class 2606 OID 16775)
-- Name: security_alerts fk_alerts_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_alerts
    ADD CONSTRAINT fk_alerts_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5097 (class 2606 OID 16669)
-- Name: risk_assessments fk_assessments_login_attempt; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT fk_assessments_login_attempt FOREIGN KEY (login_attempt_id) REFERENCES public.login_attempts(id) ON DELETE CASCADE;


--
-- TOC entry 5098 (class 2606 OID 16674)
-- Name: risk_assessments fk_assessments_model; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT fk_assessments_model FOREIGN KEY (model_id) REFERENCES public.ai_models(id) ON DELETE SET NULL;


--
-- TOC entry 5099 (class 2606 OID 16679)
-- Name: risk_assessments fk_assessments_policy; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT fk_assessments_policy FOREIGN KEY (policy_id) REFERENCES public.risk_policies(id) ON DELETE SET NULL;


--
-- TOC entry 5094 (class 2606 OID 16649)
-- Name: login_attempts fk_attempts_credential; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT fk_attempts_credential FOREIGN KEY (credential_id) REFERENCES public.credentials(id) ON DELETE SET NULL;


--
-- TOC entry 5095 (class 2606 OID 16654)
-- Name: login_attempts fk_attempts_device; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT fk_attempts_device FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- TOC entry 5096 (class 2606 OID 16644)
-- Name: login_attempts fk_attempts_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT fk_attempts_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5112 (class 2606 OID 16814)
-- Name: audit_logs fk_audit_actor; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT fk_audit_actor FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5107 (class 2606 OID 16761)
-- Name: user_behavior_profiles fk_behavior_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_behavior_profiles
    ADD CONSTRAINT fk_behavior_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5091 (class 2606 OID 16581)
-- Name: webauthn_challenges fk_challenges_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.webauthn_challenges
    ADD CONSTRAINT fk_challenges_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5089 (class 2606 OID 16566)
-- Name: credentials fk_credentials_device; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT fk_credentials_device FOREIGN KEY (registered_device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- TOC entry 5090 (class 2606 OID 16561)
-- Name: credentials fk_credentials_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT fk_credentials_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5088 (class 2606 OID 16541)
-- Name: devices fk_devices_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT fk_devices_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5092 (class 2606 OID 16592)
-- Name: email_verification_tokens fk_email_tokens_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_verification_tokens
    ADD CONSTRAINT fk_email_tokens_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5110 (class 2606 OID 16795)
-- Name: risk_feedback fk_feedback_assessment; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT fk_feedback_assessment FOREIGN KEY (risk_assessment_id) REFERENCES public.risk_assessments(id) ON DELETE CASCADE;


--
-- TOC entry 5111 (class 2606 OID 16800)
-- Name: risk_feedback fk_feedback_reviewer; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT fk_feedback_reviewer FOREIGN KEY (labeled_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5106 (class 2606 OID 16743)
-- Name: recovery_codes fk_recovery_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.recovery_codes
    ADD CONSTRAINT fk_recovery_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5093 (class 2606 OID 16628)
-- Name: risk_policies fk_risk_policies_updated_by; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_policies
    ADD CONSTRAINT fk_risk_policies_updated_by FOREIGN KEY (updated_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5102 (class 2606 OID 16730)
-- Name: sessions fk_sessions_credential; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_credential FOREIGN KEY (credential_id) REFERENCES public.credentials(id) ON DELETE SET NULL;


--
-- TOC entry 5103 (class 2606 OID 16725)
-- Name: sessions fk_sessions_device; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_device FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- TOC entry 5104 (class 2606 OID 16720)
-- Name: sessions fk_sessions_login_attempt; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_login_attempt FOREIGN KEY (login_attempt_id) REFERENCES public.login_attempts(id) ON DELETE SET NULL;


--
-- TOC entry 5105 (class 2606 OID 16715)
-- Name: sessions fk_sessions_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5100 (class 2606 OID 16693)
-- Name: step_up_challenges fk_stepup_login_attempt; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.step_up_challenges
    ADD CONSTRAINT fk_stepup_login_attempt FOREIGN KEY (login_attempt_id) REFERENCES public.login_attempts(id) ON DELETE CASCADE;


--
-- TOC entry 5101 (class 2606 OID 16698)
-- Name: step_up_challenges fk_stepup_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.step_up_challenges
    ADD CONSTRAINT fk_stepup_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5120 (class 2606 OID 16942)
-- Name: user_account_extensions fk_user_account_extensions_user; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_account_extensions
    ADD CONSTRAINT fk_user_account_extensions_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5124 (class 2606 OID 32785)
-- Name: notifications notifications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5121 (class 2606 OID 24601)
-- Name: risk_engine_v2_policies risk_engine_v2_policies_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_engine_v2_policies
    ADD CONSTRAINT risk_engine_v2_policies_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5122 (class 2606 OID 24620)
-- Name: risk_engine_v2_policy_history risk_engine_v2_policy_history_actor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_engine_v2_policy_history
    ADD CONSTRAINT risk_engine_v2_policy_history_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5123 (class 2606 OID 24615)
-- Name: risk_engine_v2_policy_history risk_engine_v2_policy_history_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.risk_engine_v2_policy_history
    ADD CONSTRAINT risk_engine_v2_policy_history_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.risk_engine_v2_policies(id) ON DELETE CASCADE;


--
-- TOC entry 5114 (class 2606 OID 16877)
-- Name: security_policy_history security_policy_history_actor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_policy_history
    ADD CONSTRAINT security_policy_history_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5115 (class 2606 OID 16872)
-- Name: security_policy_history security_policy_history_policy_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_policy_history
    ADD CONSTRAINT security_policy_history_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.device_trust_policies(id) ON DELETE CASCADE;


-- Completed on 2026-11-25 19:59:55

--
-- PostgreSQL database dump complete
--

\unrestrict 5ctRQAubCHVa7q05YsxH05eJMNzVtR0OTDC70Cit5xHRF3vYvLtM1VNXU56AWhz

