-- FidoGuard consolidated PostgreSQL schema.
-- Schema-only export: no user rows, seed INSERTs, or sequence values.
-- This file replaces incremental schema scripts and is the single DDL source of truth.

-- FidoGuard PostgreSQL schema only.
-- Derived from fidofinal_dump.sql; COPY rows and sequence values are intentionally excluded.

--
-- PostgreSQL database dump
--


-- Dumped from database version 18.6
-- Dumped by pg_dump version 18.6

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
-- Name: alert_severity; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.alert_severity AS ENUM (
    'info',
    'warning',
    'critical'
);


--
-- Name: alert_type; Type: TYPE; Schema: public; Owner: -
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


--
-- Name: attempt_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.attempt_status AS ENUM (
    'pending',
    'success',
    'failed',
    'step_up_required',
    'blocked'
);


--
-- Name: auth_method; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.auth_method AS ENUM (
    'passkey',
    'email_otp',
    'recovery_code',
    'password',
    'google'
);


--
-- Name: authenticator_attachment; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.authenticator_attachment AS ENUM (
    'platform',
    'cross-platform'
);


--
-- Name: challenge_type; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.challenge_type AS ENUM (
    'registration',
    'authentication'
);


--
-- Name: credential_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.credential_status AS ENUM (
    'active',
    'revoked'
);


--
-- Name: feedback_label; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.feedback_label AS ENUM (
    'legitimate',
    'fraud'
);


--
-- Name: model_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.model_status AS ENUM (
    'training',
    'active',
    'archived'
);


--
-- Name: risk_decision; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.risk_decision AS ENUM (
    'allow',
    'step_up',
    'deny'
);


--
-- Name: risk_level; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.risk_level AS ENUM (
    'low',
    'medium',
    'high'
);


--
-- Name: step_up_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.step_up_status AS ENUM (
    'pending',
    'verified',
    'failed',
    'expired'
);


--
-- Name: user_role; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.user_role AS ENUM (
    'user',
    'admin'
);


--
-- Name: user_status; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.user_status AS ENUM (
    'pending',
    'active',
    'locked',
    'disabled'
);


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ai_models; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: audit_logs; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: audit_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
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
-- Name: credentials; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: devices; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: email_verification_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_verification_tokens (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    token_hash character(64) NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: login_attempts; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: recovery_codes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.recovery_codes (
    id uuid NOT NULL,
    user_id uuid NOT NULL,
    code_hash character(64) NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: risk_assessments; Type: TABLE; Schema: public; Owner: -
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
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: risk_feedback; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.risk_feedback (
    id uuid NOT NULL,
    risk_assessment_id uuid NOT NULL,
    labeled_by uuid,
    label public.feedback_label NOT NULL,
    note text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: risk_policies; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: security_alerts; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: sessions; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: step_up_challenges; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: user_behavior_profiles; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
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


--
-- Name: webauthn_challenges; Type: TABLE; Schema: public; Owner: -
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


--


--


--


--


--


--


--


--


--


--


--


--


--


--


--


--


--
-- Name: audit_logs_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--



--
-- Name: ai_models ai_models_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_models
    ADD CONSTRAINT ai_models_pkey PRIMARY KEY (id);


--
-- Name: audit_logs audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);


--
-- Name: credentials credentials_credential_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT credentials_credential_id_key UNIQUE (credential_id);


--
-- Name: credentials credentials_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT credentials_pkey PRIMARY KEY (id);


--
-- Name: devices devices_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT devices_pkey PRIMARY KEY (id);


--
-- Name: email_verification_tokens email_verification_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_verification_tokens
    ADD CONSTRAINT email_verification_tokens_pkey PRIMARY KEY (id);


--
-- Name: login_attempts login_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT login_attempts_pkey PRIMARY KEY (id);


--
-- Name: recovery_codes recovery_codes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recovery_codes
    ADD CONSTRAINT recovery_codes_pkey PRIMARY KEY (id);


--
-- Name: risk_assessments risk_assessments_login_attempt_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT risk_assessments_login_attempt_id_key UNIQUE (login_attempt_id);


--
-- Name: risk_assessments risk_assessments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT risk_assessments_pkey PRIMARY KEY (id);


--
-- Name: risk_feedback risk_feedback_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT risk_feedback_pkey PRIMARY KEY (id);


--
-- Name: risk_policies risk_policies_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_policies
    ADD CONSTRAINT risk_policies_name_key UNIQUE (name);


--
-- Name: risk_policies risk_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_policies
    ADD CONSTRAINT risk_policies_pkey PRIMARY KEY (id);


--
-- Name: security_alerts security_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_alerts
    ADD CONSTRAINT security_alerts_pkey PRIMARY KEY (id);


--
-- Name: sessions sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT sessions_pkey PRIMARY KEY (id);


--
-- Name: sessions sessions_refresh_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT sessions_refresh_token_hash_key UNIQUE (refresh_token_hash);


--
-- Name: step_up_challenges step_up_challenges_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.step_up_challenges
    ADD CONSTRAINT step_up_challenges_pkey PRIMARY KEY (id);


--
-- Name: devices uq_device_per_user; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT uq_device_per_user UNIQUE (user_id, fingerprint_hash);


--
-- Name: risk_feedback uq_feedback_per_reviewer; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT uq_feedback_per_reviewer UNIQUE (risk_assessment_id, labeled_by);


--
-- Name: ai_models uq_model_version; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_models
    ADD CONSTRAINT uq_model_version UNIQUE (name, version);


--
-- Name: recovery_codes uq_recovery_code; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recovery_codes
    ADD CONSTRAINT uq_recovery_code UNIQUE (user_id, code_hash);


--
-- Name: user_behavior_profiles user_behavior_profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_behavior_profiles
    ADD CONSTRAINT user_behavior_profiles_pkey PRIMARY KEY (user_id);


--
-- Name: users users_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_key UNIQUE (email);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: users users_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_username_key UNIQUE (username);


--
-- Name: users users_webauthn_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_webauthn_user_id_key UNIQUE (webauthn_user_id);


--
-- Name: webauthn_challenges webauthn_challenges_challenge_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webauthn_challenges
    ADD CONSTRAINT webauthn_challenges_challenge_key UNIQUE (challenge);


--
-- Name: webauthn_challenges webauthn_challenges_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webauthn_challenges
    ADD CONSTRAINT webauthn_challenges_pkey PRIMARY KEY (id);


--
-- Name: idx_alerts_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_alerts_user ON public.security_alerts USING btree (user_id);


--
-- Name: idx_assessments_login; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_assessments_login ON public.risk_assessments USING btree (login_attempt_id);


--
-- Name: idx_assessments_model; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_assessments_model ON public.risk_assessments USING btree (model_id);


--
-- Name: idx_assessments_policy; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_assessments_policy ON public.risk_assessments USING btree (policy_id);


--
-- Name: idx_attempts_ip_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_attempts_ip_time ON public.login_attempts USING btree (ip_address, created_at);


--
-- Name: idx_attempts_user_time; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_attempts_user_time ON public.login_attempts USING btree (user_id, created_at);


--
-- Name: idx_audit_actor; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_audit_actor ON public.audit_logs USING btree (actor_id);


--
-- Name: idx_challenges_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_challenges_user ON public.webauthn_challenges USING btree (user_id);


--
-- Name: idx_credentials_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_credentials_user ON public.credentials USING btree (user_id);


--
-- Name: idx_devices_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_devices_user ON public.devices USING btree (user_id);


--
-- Name: idx_feedback_assessment; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_feedback_assessment ON public.risk_feedback USING btree (risk_assessment_id);


--
-- Name: idx_recovery_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_recovery_user ON public.recovery_codes USING btree (user_id);


--
-- Name: idx_sessions_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_sessions_user ON public.sessions USING btree (user_id);


--
-- Name: idx_stepup_login; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_stepup_login ON public.step_up_challenges USING btree (login_attempt_id);


--
-- Name: security_alerts fk_alerts_assessment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_alerts
    ADD CONSTRAINT fk_alerts_assessment FOREIGN KEY (risk_assessment_id) REFERENCES public.risk_assessments(id) ON DELETE SET NULL;


--
-- Name: security_alerts fk_alerts_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.security_alerts
    ADD CONSTRAINT fk_alerts_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: risk_assessments fk_assessments_login_attempt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT fk_assessments_login_attempt FOREIGN KEY (login_attempt_id) REFERENCES public.login_attempts(id) ON DELETE CASCADE;


--
-- Name: risk_assessments fk_assessments_model; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT fk_assessments_model FOREIGN KEY (model_id) REFERENCES public.ai_models(id) ON DELETE SET NULL;


--
-- Name: risk_assessments fk_assessments_policy; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_assessments
    ADD CONSTRAINT fk_assessments_policy FOREIGN KEY (policy_id) REFERENCES public.risk_policies(id) ON DELETE SET NULL;


--
-- Name: login_attempts fk_attempts_credential; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT fk_attempts_credential FOREIGN KEY (credential_id) REFERENCES public.credentials(id) ON DELETE SET NULL;


--
-- Name: login_attempts fk_attempts_device; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT fk_attempts_device FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- Name: login_attempts fk_attempts_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.login_attempts
    ADD CONSTRAINT fk_attempts_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: audit_logs fk_audit_actor; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT fk_audit_actor FOREIGN KEY (actor_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: user_behavior_profiles fk_behavior_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_behavior_profiles
    ADD CONSTRAINT fk_behavior_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: webauthn_challenges fk_challenges_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.webauthn_challenges
    ADD CONSTRAINT fk_challenges_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: credentials fk_credentials_device; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT fk_credentials_device FOREIGN KEY (registered_device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- Name: credentials fk_credentials_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.credentials
    ADD CONSTRAINT fk_credentials_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: devices fk_devices_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT fk_devices_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: email_verification_tokens fk_email_tokens_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_verification_tokens
    ADD CONSTRAINT fk_email_tokens_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: risk_feedback fk_feedback_assessment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT fk_feedback_assessment FOREIGN KEY (risk_assessment_id) REFERENCES public.risk_assessments(id) ON DELETE CASCADE;


--
-- Name: risk_feedback fk_feedback_reviewer; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_feedback
    ADD CONSTRAINT fk_feedback_reviewer FOREIGN KEY (labeled_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: recovery_codes fk_recovery_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.recovery_codes
    ADD CONSTRAINT fk_recovery_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: risk_policies fk_risk_policies_updated_by; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.risk_policies
    ADD CONSTRAINT fk_risk_policies_updated_by FOREIGN KEY (updated_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: sessions fk_sessions_credential; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_credential FOREIGN KEY (credential_id) REFERENCES public.credentials(id) ON DELETE SET NULL;


--
-- Name: sessions fk_sessions_device; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_device FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- Name: sessions fk_sessions_login_attempt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_login_attempt FOREIGN KEY (login_attempt_id) REFERENCES public.login_attempts(id) ON DELETE SET NULL;


--
-- Name: sessions fk_sessions_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sessions
    ADD CONSTRAINT fk_sessions_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: step_up_challenges fk_stepup_login_attempt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.step_up_challenges
    ADD CONSTRAINT fk_stepup_login_attempt FOREIGN KEY (login_attempt_id) REFERENCES public.login_attempts(id) ON DELETE CASCADE;


--
-- Name: step_up_challenges fk_stepup_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.step_up_challenges
    ADD CONSTRAINT fk_stepup_user FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--




-- Consolidated schema changes from the former incremental SQL files.

-- Consolidated from 20261028_01_account_auth_profile.sql; seed/data statements omitted.
CREATE TABLE IF NOT EXISTS user_account_extensions (
    user_id UUID PRIMARY KEY,
    password_hash TEXT,
    google_sub VARCHAR(255),
    google_picture_url TEXT,
    avatar_key VARCHAR(64),
    birth_date DATE,
    gender VARCHAR(32),
    country VARCHAR(100),
    city VARCHAR(100),
    bio VARCHAR(500),
    contact_email VARCHAR(255),
    phone VARCHAR(32),
    phone_verified BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_user_account_extensions_user
        FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    CONSTRAINT uq_user_account_extensions_google_sub UNIQUE (google_sub),
    CONSTRAINT ck_user_account_extensions_birth_date
        CHECK (birth_date IS NULL OR birth_date <= CURRENT_DATE)
);

-- Consolidated from 20261107_01_device_trust.sql; seed/data statements omitted.
CREATE TABLE device_security_events (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id UUID NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
    event_type VARCHAR(40) NOT NULL,
    details JSONB NOT NULL DEFAULT '{}'::jsonb,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Consolidated from 20261107_01_device_trust.sql; seed/data statements omitted.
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

-- Consolidated from 20261108_01_adaptive_security.sql; seed/data statements omitted.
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

-- Consolidated from 20261108_01_adaptive_security.sql; seed/data statements omitted.
CREATE TABLE security_policy_history (
    id UUID PRIMARY KEY,
    policy_id UUID NOT NULL REFERENCES device_trust_policies(id) ON DELETE CASCADE,
    actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
    snapshot JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Consolidated from 20261115_01_notifications.sql; seed/data statements omitted.
CREATE TABLE notifications (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(160) NOT NULL,
    message TEXT NOT NULL,
    notification_type VARCHAR(40) NOT NULL,
    severity VARCHAR(16) NOT NULL DEFAULT 'info',
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    read_at TIMESTAMPTZ,
    related_event_id UUID
);

-- Consolidated from 20261119_01_email_outbox.sql; seed/data statements omitted.
CREATE TABLE email_outbox (
    id UUID PRIMARY KEY,
    recipient_email VARCHAR(320) NOT NULL,
    recipient_user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    recipient_type VARCHAR(16) NOT NULL,
    CONSTRAINT ck_email_outbox_recipient_type CHECK (recipient_type IN ('USER', 'ADMIN', 'SYSTEM')),
    CONSTRAINT ck_email_outbox_recipient_user CHECK (
        (recipient_type = 'USER' AND recipient_user_id IS NOT NULL)
        OR (recipient_type <> 'USER' AND recipient_user_id IS NULL)
    ),
    event_id UUID,
    event_type VARCHAR(64) NOT NULL,
    subject VARCHAR(255) NOT NULL,
    template_key VARCHAR(80) NOT NULL,
    payload JSONB NOT NULL DEFAULT '{}'::jsonb,
    status VARCHAR(16) NOT NULL DEFAULT 'PENDING',
    attempts INTEGER NOT NULL DEFAULT 0,
    max_attempts INTEGER NOT NULL DEFAULT 5,
    next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    locked_at TIMESTAMPTZ,
    locked_by VARCHAR(128),
    last_error TEXT,
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    sent_at TIMESTAMPTZ,
    CONSTRAINT ck_email_outbox_status CHECK (status IN ('PENDING', 'PROCESSING', 'SENT', 'FAILED')),
    CONSTRAINT ck_email_outbox_attempts CHECK (attempts >= 0 AND max_attempts > 0 AND attempts <= max_attempts)
);

-- Consolidated from 20261126_01_risk_engine_v2_policy.sql; seed/data statements omitted.
CREATE TABLE IF NOT EXISTS risk_engine_v2_policies (
    id UUID PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    config JSONB NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Consolidated from 20261126_01_risk_engine_v2_policy.sql; seed/data statements omitted.
CREATE TABLE IF NOT EXISTS risk_engine_v2_policy_history (
    id UUID PRIMARY KEY,
    policy_id UUID NOT NULL REFERENCES risk_engine_v2_policies(id) ON DELETE CASCADE,
    actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
    snapshot JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Consolidated from 20261028_01_account_auth_profile.sql; seed/data statements omitted.
ALTER TYPE auth_method ADD VALUE IF NOT EXISTS 'google';

-- Consolidated from 20261028_01_account_auth_profile.sql; seed/data statements omitted.
ALTER TYPE auth_method ADD VALUE IF NOT EXISTS 'password';

-- Consolidated from 20261124_01_risk_scoring.sql; seed/data statements omitted.
ALTER TABLE device_trust_policies ADD COLUMN IF NOT EXISTS scoring_config JSONB NOT NULL DEFAULT '{"weights":{"successful_logins":35,"active_passkeys":25,"device_age":20,"failure_history":20},"successful_login_cap":5,"device_age_cap_days":30,"ai_risk_weight":60,"device_risk_weight":40,"version":1}'::jsonb;

-- Consolidated from 20261124_01_risk_scoring.sql; seed/data statements omitted.
ALTER TABLE device_trust_scores ADD COLUMN IF NOT EXISTS config_version INTEGER;

-- Consolidated from 20261124_01_risk_scoring.sql; seed/data statements omitted.
ALTER TABLE risk_assessments ADD COLUMN IF NOT EXISTS device_trust_score SMALLINT CHECK (device_trust_score BETWEEN 0 AND 100);

-- Consolidated from 20261124_01_risk_scoring.sql; seed/data statements omitted.
ALTER TABLE risk_assessments ADD COLUMN IF NOT EXISTS overall_risk_score NUMERIC(5,2) CHECK (overall_risk_score BETWEEN 0 AND 100);

-- Consolidated from 20261124_01_risk_scoring.sql; seed/data statements omitted.
ALTER TABLE risk_assessments ADD COLUMN IF NOT EXISTS scoring_config_version INTEGER;

-- Consolidated from 20261107_01_device_trust.sql; seed/data statements omitted.
CREATE INDEX ix_device_security_events_owner_device_time
    ON device_security_events (user_id, device_id, occurred_at DESC);

-- Consolidated from 20261107_01_device_trust.sql; seed/data statements omitted.
CREATE INDEX ix_device_trust_scores_owner_device_time
    ON device_trust_scores (user_id, device_id, calculated_at DESC);

-- Consolidated from 20261108_01_adaptive_security.sql; seed/data statements omitted.
CREATE INDEX ix_security_policy_history_policy_time
    ON security_policy_history (policy_id, created_at DESC);

-- Consolidated from 20261108_01_adaptive_security.sql; seed/data statements omitted.
CREATE UNIQUE INDEX uq_device_trust_policies_one_active
    ON device_trust_policies (is_active) WHERE is_active;

-- Consolidated from 20261115_01_notifications.sql; seed/data statements omitted.
CREATE INDEX ix_notifications_user_created
    ON notifications(user_id, created_at DESC);

-- Consolidated from 20261115_01_notifications.sql; seed/data statements omitted.
CREATE INDEX ix_notifications_user_id ON notifications(user_id);

-- Consolidated from 20261115_01_notifications.sql; seed/data statements omitted.
CREATE UNIQUE INDEX uq_notifications_recipient_event
    ON notifications(user_id, related_event_id);

-- Consolidated from 20261119_01_email_outbox.sql; seed/data statements omitted.
CREATE INDEX ix_email_outbox_pending_due
    ON email_outbox (next_attempt_at, created_at) WHERE status = 'PENDING';

-- Consolidated from 20261119_01_email_outbox.sql; seed/data statements omitted.
CREATE INDEX ix_email_outbox_processing_lease
    ON email_outbox (locked_at) WHERE status = 'PROCESSING';

-- Consolidated from 20261126_01_risk_engine_v2_policy.sql; seed/data statements omitted.
CREATE INDEX IF NOT EXISTS ix_risk_engine_v2_policy_history_policy_id
    ON risk_engine_v2_policy_history(policy_id);

-- Consolidated from 20261126_01_risk_engine_v2_policy.sql; seed/data statements omitted.
CREATE UNIQUE INDEX IF NOT EXISTS uq_risk_engine_v2_one_active
    ON risk_engine_v2_policies (is_active) WHERE is_active = TRUE;
