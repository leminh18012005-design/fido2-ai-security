--
-- PostgreSQL database dump
--

\restrict r58khMR4VHD0qcDCRwxa4FYjoWh5asnxrRaB4WKPBECVO28on8PePcZaonAmmEs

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
    'recovery_code'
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
-- Data for Name: ai_models; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.ai_models (id, name, version, algorithm, artifact_path, feature_schema, metrics, training_samples, status, trained_at, activated_at, created_at) FROM stdin;
47306660-d721-4bc6-af96-bb584fd67f3b	DEMO / MOCK AI	1.0	deterministic-demo-rules	mock://risk-engine	{"fields": ["ip_address", "user_agent", "location", "login_time"]}	{"is_mock": true}	\N	active	\N	\N	2026-09-28 11:26:21.688918+07
\.


--
-- Data for Name: audit_logs; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.audit_logs (id, actor_id, action, entity_type, entity_id, ip_address, details, created_at) FROM stdin;
10	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	479efafb-9e90-47d7-a0db-61cd4c03304b	127.0.0.1	{"scenario": "HIGH"}	2026-09-28 11:38:04.155035+07
11	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	7fb3d2bf-d9eb-4e03-b57c-b29f44fe54bf	127.0.0.1	{"scenario": "MEDIUM"}	2026-09-28 11:38:06.476055+07
12	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	07b58ba6-c48e-4102-8e2c-5acbbad14840	127.0.0.1	{"scenario": "HIGH"}	2026-09-28 11:38:07.676111+07
13	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	f3fafeba-3d66-4872-af2d-81fb96198293	127.0.0.1	{"scenario": "CUSTOM"}	2026-09-28 11:38:08.623057+07
14	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	d9cf62ea-433a-4e47-a447-6264606dda17	127.0.0.1	{"scenario": "CUSTOM"}	2026-09-28 11:38:09.340281+07
15	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	aacc32df-435b-4b89-8c96-05c8a8ba0fe4	127.0.0.1	{"scenario": "CUSTOM"}	2026-09-28 11:38:10.02707+07
16	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	0c43f728-1db7-4cb8-a0b8-d9af8113c2bc	127.0.0.1	{"scenario": "CUSTOM"}	2026-09-28 11:38:10.554105+07
46	c4d0e481-76fa-4254-a071-84ffa8a6a008	account_created	user	c4d0e481-76fa-4254-a071-84ffa8a6a008	127.0.0.1	{}	2026-09-28 12:01:13.966507+07
47	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	122a6e1d-1e08-42ca-b288-0588c89fc1ff	127.0.0.1	{"scenario": "MEDIUM"}	2026-09-28 12:03:04.834466+07
48	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	b011f7dd-5502-4fdd-9132-5ebbc65c4678	127.0.0.1	{"scenario": "MEDIUM"}	2026-09-28 12:03:08.726591+07
49	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	47a878b0-a5d2-4192-a20e-e14db85ae489	127.0.0.1	{"scenario": "MEDIUM"}	2026-09-28 12:03:09.40251+07
50	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	79f77e63-9826-4703-a661-f73f4bc62460	127.0.0.1	{"scenario": "MEDIUM"}	2026-09-28 12:03:10.178956+07
51	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	5a1d751d-677b-44d9-a1e4-802e6c1736e3	127.0.0.1	{"scenario": "MEDIUM"}	2026-09-28 12:03:10.792424+07
52	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	e8e3cd88-6128-4fef-9873-f0119956b775	127.0.0.1	{"scenario": "MEDIUM"}	2026-09-28 12:03:11.459746+07
53	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	1ac9ed32-0321-4d40-983f-94975807041b	127.0.0.1	{"scenario": "HIGH"}	2026-09-28 12:03:12.508732+07
54	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	tester_risk_simulated	login_attempt	eef59848-c028-4c0c-b45c-4e824ff22301	127.0.0.1	{"scenario": "LOW"}	2026-09-28 12:03:13.865498+07
55	e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	account_created	user	e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	127.0.0.1	{}	2026-09-28 12:05:12.3243+07
56	87978408-6849-4f97-86b1-626d17ad191f	account_created	user	87978408-6849-4f97-86b1-626d17ad191f	127.0.0.1	{}	2026-10-01 10:19:50.762698+07
57	9b5ebb1c-9874-421e-acea-482665208363	account_created	user	9b5ebb1c-9874-421e-acea-482665208363	127.0.0.1	{}	2026-10-01 10:20:16.700559+07
58	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_registered	credential	1A44o0q2MIk2_pMWe9DsxFnQYeNgJI0MINkTTJzQJtU	127.0.0.1	{}	2026-10-01 10:29:30.478526+07
59	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_registered	credential	lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo	127.0.0.1	{}	2026-10-01 10:34:45.778135+07
60	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	49ad7ee8-1249-4d24-ac81-ae3042999838	127.0.0.1	{}	2026-10-01 10:35:09.36795+07
61	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	9b910a37-7fc4-4610-a15c-8e04accbd513	127.0.0.1	{}	2026-10-01 10:36:17.08077+07
62	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	b8c0f3ba-b88b-4c18-b2ce-56eca99fefb6	127.0.0.1	{}	2026-10-01 10:38:09.179892+07
63	a47a952d-3093-430d-adc1-fbd773f48d88	user_status_changed	user	e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	127.0.0.1	{"to": "active", "from": "pending"}	2026-10-01 10:38:22.718485+07
64	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	0c0e8f44-9ec8-4402-8281-c7d4dfe3349b	127.0.0.1	{}	2026-10-01 10:38:31.779269+07
65	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	2c7a5a9a-ea92-4491-abfe-69752ea73d84	127.0.0.1	{}	2026-10-01 10:38:52.162747+07
66	a47a952d-3093-430d-adc1-fbd773f48d88	user_status_changed	user	e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	127.0.0.1	{"to": "pending", "from": "active"}	2026-10-01 10:39:09.581745+07
67	a47a952d-3093-430d-adc1-fbd773f48d88	user_status_changed	user	e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	127.0.0.1	{"to": "active", "from": "pending"}	2026-10-01 10:39:11.947089+07
68	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	538595c6-bc5d-48b0-b4ac-6e6df224eccc	127.0.0.1	{}	2026-10-01 11:26:50.283062+07
69	6c37b733-4143-4e07-b111-c5d3a475abfa	account_created	user	6c37b733-4143-4e07-b111-c5d3a475abfa	127.0.0.1	{}	2026-10-01 11:27:06.205714+07
70	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_registered	credential	tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU	127.0.0.1	{}	2026-10-01 11:27:17.202452+07
71	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_login_risk_evaluated	login_attempt	8bd7285e-69e7-45f5-9a0d-a377682b053b	127.0.0.1	{}	2026-10-01 11:27:26.833963+07
72	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_login_risk_evaluated	login_attempt	819dff58-6c76-44eb-86e3-8b55bbf08602	127.0.0.1	{}	2026-10-01 11:28:03.891447+07
73	6c37b733-4143-4e07-b111-c5d3a475abfa	logout	session	e7e13a0a-9847-41e4-b6d8-0a9a86c60ff8	127.0.0.1	{}	2026-10-01 11:28:16.582657+07
74	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	2ceb7f1e-44c5-4ce9-9216-5c76de4568dd	127.0.0.1	{}	2026-10-01 11:28:40.040159+07
75	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	311f8c85-efd0-49a8-9858-162bc76be361	127.0.0.1	{}	2026-10-01 11:39:09.418014+07
76	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	beae70d9-55ce-4521-a551-f4f5fb8ce76a	127.0.0.1	{}	2026-10-01 11:39:30.254748+07
77	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	0b1a7983-72a2-481f-be60-f2f32775d475	127.0.0.1	{}	2026-10-02 09:38:31.108037+07
78	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	8402b5ad-be70-4613-be6e-f6bd7b1198f0	127.0.0.1	{}	2026-10-02 09:39:14.710458+07
79	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	4b9259f2-98cb-4aee-acb7-29359bc921be	127.0.0.1	{}	2026-10-02 09:39:30.025233+07
80	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	e5f0ac88-d89b-4966-8bbc-b2adf49a4c64	127.0.0.1	{}	2026-10-02 09:39:32.37098+07
81	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_login_risk_evaluated	login_attempt	ad3f7cb9-795c-4b27-b4ab-0072509074ee	127.0.0.1	{}	2026-10-02 09:39:43.747897+07
82	a15177d9-f5f6-48dc-9b72-08519550d909	account_created	user	a15177d9-f5f6-48dc-9b72-08519550d909	127.0.0.1	{}	2026-10-02 09:40:57.684383+07
83	a15177d9-f5f6-48dc-9b72-08519550d909	passkey_registered	credential	SGsMYNhy2FKmak33RA26rCBIk4jtzaSyH3kEl--WxVY	127.0.0.1	{}	2026-10-02 09:41:09.161429+07
84	a15177d9-f5f6-48dc-9b72-08519550d909	passkey_login_risk_evaluated	login_attempt	f9defbc7-281e-41a6-84b7-61c44cd7e7c9	127.0.0.1	{}	2026-10-02 09:41:26.010998+07
85	a15177d9-f5f6-48dc-9b72-08519550d909	logout	session	66af5bb3-0892-4ea0-a833-568af3e0ce4a	127.0.0.1	{}	2026-10-02 09:41:29.608295+07
86	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	ada42804-597f-4676-b64b-f5f27ba6e736	127.0.0.1	{}	2026-10-02 09:41:37.756752+07
87	a47a952d-3093-430d-adc1-fbd773f48d88	user_status_changed	user	a15177d9-f5f6-48dc-9b72-08519550d909	127.0.0.1	{"to": "locked", "from": "active"}	2026-10-02 09:41:52.411559+07
88	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	0f55e1be-aa04-4ffc-80a7-e1963d381918	127.0.0.1	{}	2026-10-02 09:41:57.396874+07
89	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	12a62277-3ce6-4c40-8fed-070d287e9b04	127.0.0.1	{}	2026-10-02 09:43:13.915274+07
90	a47a952d-3093-430d-adc1-fbd773f48d88	user_status_changed	user	a15177d9-f5f6-48dc-9b72-08519550d909	127.0.0.1	{"to": "disabled", "from": "locked"}	2026-10-02 09:43:30.975104+07
122	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	8c878fde-eeef-42b2-961d-0bbbdf0e8d9e	127.0.0.1	{}	2026-10-02 10:48:31.020393+07
123	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	7ff51132-9e92-44f1-a086-fea7c00d85e6	127.0.0.1	{}	2026-10-02 10:49:08.863637+07
124	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_login_risk_evaluated	login_attempt	da7af56f-9d2d-4502-8d14-38950b42d15d	127.0.0.1	{}	2026-10-02 10:49:44.418123+07
125	6c37b733-4143-4e07-b111-c5d3a475abfa	logout	session	6d5fbdcd-ffce-4d78-a242-ae20d903d42c	127.0.0.1	{}	2026-10-02 10:49:54.421221+07
126	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	296e789e-3208-41d8-8f2a-6921061a6a12	127.0.0.1	{}	2026-10-02 10:50:01.098002+07
127	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	12aab494-3e5e-4894-b17b-4f1df71f72b6	127.0.0.1	{}	2026-10-02 10:53:47.523748+07
128	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_login_risk_evaluated	login_attempt	23994a8c-65c3-411e-99b1-cf1e653f6711	127.0.0.1	{}	2026-10-02 10:54:01.838117+07
129	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	3a734e13-f110-493b-b460-899c4d51b376	127.0.0.1	{}	2026-10-03 08:16:10.417838+07
130	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	891eafd7-0378-45d0-978e-0c6d237dbf28	127.0.0.1	{}	2026-10-03 08:16:43.074784+07
131	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_login_risk_evaluated	login_attempt	b6fec52b-835e-4306-bfa6-e9bb181763b7	127.0.0.1	{}	2026-10-03 08:23:45.083433+07
132	6c37b733-4143-4e07-b111-c5d3a475abfa	logout	session	2e198836-01d9-4763-8160-42356742c737	127.0.0.1	{}	2026-10-03 08:24:03.168297+07
133	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	26084a16-e05c-4807-8f90-0bd4411b6a3e	127.0.0.1	{}	2026-10-03 08:29:05.235413+07
134	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	1ca99d13-ac0f-4b4f-9131-b04779ca5e06	127.0.0.1	{}	2026-10-03 08:29:31.505211+07
135	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	39548a77-05ff-41e6-95c7-24ce8bc449ea	127.0.0.1	{}	2026-10-03 08:54:08.700827+07
136	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	bcb5ec11-61b1-4339-846e-74af3ddd0fa8	127.0.0.1	{}	2026-10-03 08:54:36.142617+07
137	6c37b733-4143-4e07-b111-c5d3a475abfa	passkey_login_risk_evaluated	login_attempt	d8c762e7-c789-4716-a823-9ec109e1f2fa	127.0.0.1	{}	2026-10-03 08:54:47.549283+07
138	6c37b733-4143-4e07-b111-c5d3a475abfa	logout	session	cf896a3f-4326-499e-ace7-e6caa1c5425c	127.0.0.1	{}	2026-10-03 08:55:55.454111+07
139	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	161b2aa0-a01c-4185-9617-fb6f4dd52564	127.0.0.1	{}	2026-10-26 17:33:19.780101+07
140	a47a952d-3093-430d-adc1-fbd773f48d88	logout	session	e5e3f03d-d51b-4668-b724-5f71604fea6b	127.0.0.1	{}	2026-10-26 17:33:32.51066+07
141	a47a952d-3093-430d-adc1-fbd773f48d88	passkey_login_risk_evaluated	login_attempt	b1693d69-e4d2-4dac-b0ba-ea65ebfe6ef9	127.0.0.1	{}	2026-10-28 11:35:07.462891+07
\.


--
-- Data for Name: credentials; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.credentials (id, user_id, registered_device_id, credential_id, public_key, sign_count, transports, aaguid, attachment, credential_device_type, backup_eligible, backup_state, attestation_format, nickname, status, created_at, last_used_at, revoked_at) FROM stdin;
68c85171-6282-4296-917f-a548380aa32d	6c37b733-4143-4e07-b111-c5d3a475abfa	37eaaffb-a8a5-46e0-95af-aaa89069d804	tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU	\\xa501020326200121582055d1b188503871e5817d19eb12366ff687511ef5c8bd0795ac48c67c0db1adef225820508247a0d43a804a3cea96b3e92b3bfd4eb80fd35f4bc6d98bae7db3037aa759	7	{internal}	08987058-cadc-4b81-b6e1-30de50dcbe96	platform	single_device	f	f	none	My passkey	active	2026-10-01 11:27:17.202452+07	2026-10-03 08:54:47.519737+07	\N
9f66da17-a45d-416d-8ff5-fb34f7a47c06	a47a952d-3093-430d-adc1-fbd773f48d88	ef98f582-a10c-434c-a132-c7f8bfb06eba	lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo	\\xa5010203262001215820ed3ef8880cb94bc4477e12a1035b623bef91f9f118a676b68edc092a25723963225820797b907302ee3ba33ac723272033b2ba088da75d443b912412b0dc83d5574681	16	{internal}	08987058-cadc-4b81-b6e1-30de50dcbe96	platform	single_device	f	f	none	My passkey	active	2026-10-01 10:34:45.778135+07	2026-10-28 11:35:07.336951+07	\N
0814b3ad-a0ef-4cae-9b1e-0822644204ad	a15177d9-f5f6-48dc-9b72-08519550d909	c6bbb01a-4a5e-415c-9c1f-21d409242490	SGsMYNhy2FKmak33RA26rCBIk4jtzaSyH3kEl--WxVY	\\xa50102032620012158203a1c09a16ef7fc6dc6e76ba0cd360c56ce4f64880fcd11e062c482806ba23235225820ac8b1efda67f9ee59afc0565338381d41803502dd416b1cb6a2a3a7a26daea1e	1	{internal}	08987058-cadc-4b81-b6e1-30de50dcbe96	platform	single_device	f	f	none	My passkey	active	2026-10-02 09:41:09.161429+07	2026-10-02 09:41:25.983852+07	\N
\.


--
-- Data for Name: devices; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.devices (id, user_id, fingerprint_hash, device_name, device_type, os, browser, is_trusted, login_count, last_ip, last_country, first_seen_at, last_seen_at) FROM stdin;
c6bbb01a-4a5e-415c-9c1f-21d409242490	a15177d9-f5f6-48dc-9b72-08519550d909	049d5a24c01146ef7749ca95c6ee9cf09957536a60c2044756f08f0b9c5e312d	Windows · Chrome	browser	Windows	Chrome	f	1	127.0.0.1	\N	2026-10-02 09:41:09.161429+07	2026-10-02 09:41:25.983852+07
37eaaffb-a8a5-46e0-95af-aaa89069d804	6c37b733-4143-4e07-b111-c5d3a475abfa	bae30fe70733ed906db2278dfef5ec1eed5be2cbbcfc04135d8a77b1790d55a5	Windows · Chrome	browser	Windows	Chrome	f	7	127.0.0.1	\N	2026-10-01 11:27:17.202452+07	2026-10-03 08:54:47.519737+07
ef98f582-a10c-434c-a132-c7f8bfb06eba	a47a952d-3093-430d-adc1-fbd773f48d88	c8e26e6d42c0ceead0a04b5ac55eae978113e8604586758a5ccec525f240217b	Windows · Chrome	browser	Windows	Chrome	f	16	127.0.0.1	\N	2026-10-01 10:29:30.478526+07	2026-10-28 11:35:07.336951+07
\.


--
-- Data for Name: email_verification_tokens; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.email_verification_tokens (id, user_id, token_hash, expires_at, used_at, created_at) FROM stdin;
\.


--
-- Data for Name: login_attempts; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.login_attempts (id, user_id, username_input, method, status, credential_id, device_id, ip_address, user_agent, country_code, city, latitude, longitude, failure_reason, is_simulated, created_at, completed_at) FROM stdin;
479efafb-9e90-47d7-a0db-61cd4c03304b	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	blocked	\N	\N	203.0.113.77	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	3.00000	\N	t	2026-09-28 11:38:04.155035+07	2026-09-28 11:38:04.163769+07
7fb3d2bf-d9eb-4e03-b57c-b29f44fe54bf	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	step_up_required	\N	\N	192.168.1.20	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	3.00000	\N	t	2026-09-28 11:38:06.476055+07	2026-09-28 11:38:06.476686+07
07b58ba6-c48e-4102-8e2c-5acbbad14840	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	blocked	\N	\N	203.0.113.77	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	3.00000	\N	t	2026-09-28 11:38:07.676111+07	2026-09-28 11:38:07.67722+07
f3fafeba-3d66-4872-af2d-81fb96198293	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	blocked	\N	\N	203.0.113.77	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	3.00000	\N	t	2026-09-28 11:38:08.623057+07	2026-09-28 11:38:08.621174+07
d9cf62ea-433a-4e47-a447-6264606dda17	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	blocked	\N	\N	203.0.113.77	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	3.00000	\N	t	2026-09-28 11:38:09.340281+07	2026-09-28 11:38:09.34112+07
aacc32df-435b-4b89-8c96-05c8a8ba0fe4	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	blocked	\N	\N	203.0.113.77	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	3.00000	\N	t	2026-09-28 11:38:10.02707+07	2026-09-28 11:38:10.055395+07
0c43f728-1db7-4cb8-a0b8-d9af8113c2bc	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	blocked	\N	\N	203.0.113.77	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	3.00000	\N	t	2026-09-28 11:38:10.554105+07	2026-09-28 11:38:10.554936+07
122a6e1d-1e08-42ca-b288-0588c89fc1ff	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	step_up_required	\N	\N	192.168.1.20	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	\N	\N	t	2026-09-28 12:03:04.834466+07	2026-09-28 12:03:04.830904+07
b011f7dd-5502-4fdd-9132-5ebbc65c4678	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	step_up_required	\N	\N	192.168.1.20	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	\N	\N	t	2026-09-28 12:03:08.726591+07	2026-09-28 12:03:08.7243+07
47a878b0-a5d2-4192-a20e-e14db85ae489	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	step_up_required	\N	\N	192.168.1.20	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	\N	\N	t	2026-09-28 12:03:09.40251+07	2026-09-28 12:03:09.403391+07
79f77e63-9826-4703-a661-f73f4bc62460	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	step_up_required	\N	\N	192.168.1.20	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	\N	\N	t	2026-09-28 12:03:10.178956+07	2026-09-28 12:03:10.17732+07
5a1d751d-677b-44d9-a1e4-802e6c1736e3	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	step_up_required	\N	\N	192.168.1.20	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	\N	\N	t	2026-09-28 12:03:10.792424+07	2026-09-28 12:03:10.790634+07
e8e3cd88-6128-4fef-9873-f0119956b775	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	step_up_required	\N	\N	192.168.1.20	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	\N	\N	t	2026-09-28 12:03:11.459746+07	2026-09-28 12:03:11.457705+07
1ac9ed32-0321-4d40-983f-94975807041b	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	blocked	\N	\N	203.0.113.77	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	US	Unknown	\N	\N	\N	t	2026-09-28 12:03:12.508732+07	2026-09-28 12:03:12.507157+07
eef59848-c028-4c0c-b45c-4e824ff22301	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	passkey	success	\N	\N	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	VN	Hai Phong	\N	\N	\N	t	2026-09-28 12:03:13.865498+07	2026-09-28 12:03:13.864249+07
49ad7ee8-1249-4d24-ac81-ae3042999838	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-01 10:35:09.36795+07	2026-10-01 10:35:09.259744+07
b8c0f3ba-b88b-4c18-b2ce-56eca99fefb6	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-01 10:38:09.179892+07	2026-10-01 10:38:09.152934+07
2c7a5a9a-ea92-4491-abfe-69752ea73d84	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-01 10:38:52.162747+07	2026-10-01 10:38:52.133438+07
8bd7285e-69e7-45f5-9a0d-a377682b053b	6c37b733-4143-4e07-b111-c5d3a475abfa	test8	passkey	success	68c85171-6282-4296-917f-a548380aa32d	37eaaffb-a8a5-46e0-95af-aaa89069d804	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-01 11:27:26.833963+07	2026-10-01 11:27:26.716249+07
819dff58-6c76-44eb-86e3-8b55bbf08602	6c37b733-4143-4e07-b111-c5d3a475abfa	test8	passkey	success	68c85171-6282-4296-917f-a548380aa32d	37eaaffb-a8a5-46e0-95af-aaa89069d804	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-01 11:28:03.891447+07	2026-10-01 11:28:03.855723+07
2ceb7f1e-44c5-4ce9-9216-5c76de4568dd	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-01 11:28:40.040159+07	2026-10-01 11:28:40.032366+07
beae70d9-55ce-4521-a551-f4f5fb8ce76a	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-01 11:39:30.254748+07	2026-10-01 11:39:30.183085+07
0b1a7983-72a2-481f-be60-f2f32775d475	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 09:38:31.108037+07	2026-10-02 09:38:30.983037+07
4b9259f2-98cb-4aee-acb7-29359bc921be	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 09:39:30.025233+07	2026-10-02 09:39:29.996608+07
ad3f7cb9-795c-4b27-b4ab-0072509074ee	6c37b733-4143-4e07-b111-c5d3a475abfa	test8	passkey	success	68c85171-6282-4296-917f-a548380aa32d	37eaaffb-a8a5-46e0-95af-aaa89069d804	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 09:39:43.747897+07	2026-10-02 09:39:43.724413+07
f9defbc7-281e-41a6-84b7-61c44cd7e7c9	a15177d9-f5f6-48dc-9b72-08519550d909	test9	passkey	success	0814b3ad-a0ef-4cae-9b1e-0822644204ad	c6bbb01a-4a5e-415c-9c1f-21d409242490	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 09:41:26.010998+07	2026-10-02 09:41:25.983852+07
ada42804-597f-4676-b64b-f5f27ba6e736	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 09:41:37.756752+07	2026-10-02 09:41:37.727946+07
12a62277-3ce6-4c40-8fed-070d287e9b04	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 09:43:13.915274+07	2026-10-02 09:43:13.881877+07
8c878fde-eeef-42b2-961d-0bbbdf0e8d9e	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 10:48:31.020393+07	2026-10-02 10:48:30.892148+07
da7af56f-9d2d-4502-8d14-38950b42d15d	6c37b733-4143-4e07-b111-c5d3a475abfa	test8	passkey	success	68c85171-6282-4296-917f-a548380aa32d	37eaaffb-a8a5-46e0-95af-aaa89069d804	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 10:49:44.418123+07	2026-10-02 10:49:44.38156+07
296e789e-3208-41d8-8f2a-6921061a6a12	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 10:50:01.098002+07	2026-10-02 10:50:01.063764+07
23994a8c-65c3-411e-99b1-cf1e653f6711	6c37b733-4143-4e07-b111-c5d3a475abfa	test8	passkey	success	68c85171-6282-4296-917f-a548380aa32d	37eaaffb-a8a5-46e0-95af-aaa89069d804	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-02 10:54:01.838117+07	2026-10-02 10:54:01.813818+07
3a734e13-f110-493b-b460-899c4d51b376	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-03 08:16:10.417838+07	2026-10-03 08:16:10.327064+07
b6fec52b-835e-4306-bfa6-e9bb181763b7	6c37b733-4143-4e07-b111-c5d3a475abfa	test8	passkey	success	68c85171-6282-4296-917f-a548380aa32d	37eaaffb-a8a5-46e0-95af-aaa89069d804	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-03 08:23:45.083433+07	2026-10-03 08:23:45.036965+07
26084a16-e05c-4807-8f90-0bd4411b6a3e	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-03 08:29:05.235413+07	2026-10-03 08:29:05.226725+07
39548a77-05ff-41e6-95c7-24ce8bc449ea	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-03 08:54:08.700827+07	2026-10-03 08:54:08.581355+07
d8c762e7-c789-4716-a823-9ec109e1f2fa	6c37b733-4143-4e07-b111-c5d3a475abfa	test8	passkey	success	68c85171-6282-4296-917f-a548380aa32d	37eaaffb-a8a5-46e0-95af-aaa89069d804	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-03 08:54:47.549283+07	2026-10-03 08:54:47.519737+07
161b2aa0-a01c-4185-9617-fb6f4dd52564	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-26 17:33:19.780101+07	2026-10-26 17:33:19.609126+07
b1693d69-e4d2-4dac-b0ba-ea65ebfe6ef9	a47a952d-3093-430d-adc1-fbd773f48d88	admin	passkey	success	9f66da17-a45d-416d-8ff5-fb34f7a47c06	ef98f582-a10c-434c-a132-c7f8bfb06eba	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	\N	\N	\N	\N	\N	f	2026-10-28 11:35:07.462891+07	2026-10-28 11:35:07.336951+07
\.


--
-- Data for Name: recovery_codes; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.recovery_codes (id, user_id, code_hash, used_at, created_at) FROM stdin;
18bf95a7-7cd3-465c-84ba-b8c950eb45a2	a47a952d-3093-430d-adc1-fbd773f48d88	86519d11f6cde7b371dca54ba7c6a9f6ce91f72e8202f415b1caaef7c3f7e67d	\N	2026-09-28 11:26:21.688918+07
5d05dc7e-988c-4a27-9847-29e8c4b53a80	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	2014c3ce186734b0097152e3053078b21afa34f62641e72b568e9831b8a0e0f3	\N	2026-09-28 11:26:21.688918+07
1fe082be-4e8e-4401-a9d6-2c6a24e26e82	c4d0e481-76fa-4254-a071-84ffa8a6a008	f9132733ee6b5f5d53f33d4e156fe78a6752b725420f8eae8fb7fc8be5e9b2e6	\N	2026-09-28 12:01:13.966507+07
1933d934-3405-4e6d-a78a-f69cf67e39d3	e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	baf8007888c3264fb27c3519492bfdb456dcced3ad7c3d9c8a96d5e5fe332176	\N	2026-09-28 12:05:12.3243+07
faf817f5-bff1-4375-ac49-753ea2870372	87978408-6849-4f97-86b1-626d17ad191f	63f5cf6fd154485bf95c09971e1cdf1afa2ec4311d7163fbee563e91d0ed579a	\N	2026-10-01 10:19:50.762698+07
64db3bbf-d44b-48e1-a632-10d46877cf24	9b5ebb1c-9874-421e-acea-482665208363	0613c2aceb107b8ce2ca06b9b3ebc687678303d0558195b3989926d906551787	\N	2026-10-01 10:20:16.700559+07
c638bea8-8a2c-4f0f-99a6-62451ccc4c2f	6c37b733-4143-4e07-b111-c5d3a475abfa	8e568910c4832f63b6a4ff0bef45587426ce09b95294463afcffa38b9a89b220	\N	2026-10-01 11:27:06.205714+07
8e14c516-a792-4606-974d-d12d058ef1b4	a15177d9-f5f6-48dc-9b72-08519550d909	691c2a847bca8e9dd5ac31fa7bf447e764f4bfc705ce0dd16cfad7dbdc829ad1	\N	2026-10-02 09:40:57.684383+07
\.


--
-- Data for Name: risk_assessments; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.risk_assessments (id, login_attempt_id, model_id, policy_id, risk_score, risk_level, decision, features, explanation, latency_ms, created_at) FROM stdin;
41ffec43-8bf5-4a7e-a17f-8031aa766f5a	479efafb-9e90-47d7-a0db-61cd4c03304b	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.9400	high	deny	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unknown", "device_id": null, "longitude": 3.0, "ip_address": "203.0.113.77", "login_time": "2026-09-28T04:38:04.163769+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Unrecognized custom context uses the predefined high risk demo scenario."}	\N	2026-09-28 11:38:04.155035+07
186bad9f-7321-462f-bc69-572138fde9ee	7fb3d2bf-d9eb-4e03-b57c-b29f44fe54bf	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.6100	medium	step_up	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unusual location", "device_id": null, "longitude": 3.0, "ip_address": "192.168.1.20", "login_time": "2026-09-28T04:38:06.476686+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "This address matches the predefined additional verification demo scenario."}	\N	2026-09-28 11:38:06.476055+07
d9932c2c-ffa3-4280-ba2a-cb35c887fe88	07b58ba6-c48e-4102-8e2c-5acbbad14840	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.9400	high	deny	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unknown", "device_id": null, "longitude": 3.0, "ip_address": "203.0.113.77", "login_time": "2026-09-28T04:38:07.677220+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Unrecognized custom context uses the predefined high risk demo scenario."}	\N	2026-09-28 11:38:07.676111+07
07966d14-224f-46ae-9bb6-7f5c83c4ff09	f3fafeba-3d66-4872-af2d-81fb96198293	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.9400	high	deny	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unknown", "device_id": null, "longitude": 3.0, "ip_address": "203.0.113.77", "login_time": "2026-09-28T04:38:08.621174+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Unrecognized custom context uses the predefined high risk demo scenario."}	\N	2026-09-28 11:38:08.623057+07
7c9e8deb-3a4a-4a39-bfd7-2803cc9c3e45	d9cf62ea-433a-4e47-a447-6264606dda17	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.9400	high	deny	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unknown", "device_id": null, "longitude": 3.0, "ip_address": "203.0.113.77", "login_time": "2026-09-28T04:38:09.341120+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Unrecognized custom context uses the predefined high risk demo scenario."}	\N	2026-09-28 11:38:09.340281+07
f2182214-29c6-4be1-b387-00490ffd53e4	aacc32df-435b-4b89-8c96-05c8a8ba0fe4	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.9400	high	deny	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unknown", "device_id": null, "longitude": 3.0, "ip_address": "203.0.113.77", "login_time": "2026-09-28T04:38:10.055395+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Unrecognized custom context uses the predefined high risk demo scenario."}	\N	2026-09-28 11:38:10.02707+07
fb62d1a0-24e8-4c82-90dc-75489ddc45e5	0c43f728-1db7-4cb8-a0b8-d9af8113c2bc	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.9400	high	deny	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unknown", "device_id": null, "longitude": 3.0, "ip_address": "203.0.113.77", "login_time": "2026-09-28T04:38:10.554936+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Unrecognized custom context uses the predefined high risk demo scenario."}	\N	2026-09-28 11:38:10.554105+07
bdb03d4f-78b9-41c3-9d2a-10918aca5a27	122a6e1d-1e08-42ca-b288-0588c89fc1ff	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.6100	medium	step_up	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unusual location", "device_id": null, "longitude": null, "ip_address": "192.168.1.20", "login_time": "2026-09-28T05:03:04.830904+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "This address matches the predefined additional verification demo scenario."}	\N	2026-09-28 12:03:04.834466+07
cb38f1d2-efa3-4d57-a20b-c8501061b5d2	b011f7dd-5502-4fdd-9132-5ebbc65c4678	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.6100	medium	step_up	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unusual location", "device_id": null, "longitude": null, "ip_address": "192.168.1.20", "login_time": "2026-09-28T05:03:08.724300+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "This address matches the predefined additional verification demo scenario."}	\N	2026-09-28 12:03:08.726591+07
3f963127-f7c0-41db-bbe3-037268f0498f	47a878b0-a5d2-4192-a20e-e14db85ae489	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.6100	medium	step_up	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unusual location", "device_id": null, "longitude": null, "ip_address": "192.168.1.20", "login_time": "2026-09-28T05:03:09.403391+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "This address matches the predefined additional verification demo scenario."}	\N	2026-09-28 12:03:09.40251+07
60d22c95-79cb-43f7-a953-faf322b82a49	79f77e63-9826-4703-a661-f73f4bc62460	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.6100	medium	step_up	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unusual location", "device_id": null, "longitude": null, "ip_address": "192.168.1.20", "login_time": "2026-09-28T05:03:10.177320+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "This address matches the predefined additional verification demo scenario."}	\N	2026-09-28 12:03:10.178956+07
4d3fae26-f831-4951-8bb9-8bb2d2757183	5a1d751d-677b-44d9-a1e4-802e6c1736e3	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.6100	medium	step_up	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unusual location", "device_id": null, "longitude": null, "ip_address": "192.168.1.20", "login_time": "2026-09-28T05:03:10.790634+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "This address matches the predefined additional verification demo scenario."}	\N	2026-09-28 12:03:10.792424+07
b6425594-94a3-4ac7-afd4-4736797ed498	e8e3cd88-6128-4fef-9873-f0119956b775	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.6100	medium	step_up	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unusual location", "device_id": null, "longitude": null, "ip_address": "192.168.1.20", "login_time": "2026-09-28T05:03:11.457705+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "This address matches the predefined additional verification demo scenario."}	\N	2026-09-28 12:03:11.459746+07
edd9c995-0de1-419f-bd6d-2ece7566219d	1ac9ed32-0321-4d40-983f-94975807041b	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.9400	high	deny	{"city": "Unknown", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Unknown", "device_id": null, "longitude": null, "ip_address": "203.0.113.77", "login_time": "2026-09-28T05:03:12.507157+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "US", "is_simulated": true, "known_device": false, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Unrecognized custom context uses the predefined high risk demo scenario."}	\N	2026-09-28 12:03:12.508732+07
6780626d-5c36-4757-9f4b-6171312b0c2c	eef59848-c028-4c0c-b45c-4e824ff22301	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"city": "Hai Phong", "user_id": "75886ec4-bb5b-4ce8-96bc-23c522a20e9e", "latitude": null, "location": "Local network", "device_id": null, "longitude": null, "ip_address": "127.0.0.1", "login_time": "2026-09-28T05:03:13.864249+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "country_code": "VN", "is_simulated": true, "known_device": true, "credential_id": null, "previous_country": "VN", "previous_latitude": null, "previous_longitude": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-09-28 12:03:13.865498+07
35b7f72f-bb9e-4198-94ce-407c6d301ee7	49ad7ee8-1249-4d24-ac81-ae3042999838	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-01T03:35:09.259744+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-01 10:35:09.36795+07
466df5d3-d0af-4d24-8bc9-7d6df85a95a9	b8c0f3ba-b88b-4c18-b2ce-56eca99fefb6	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-01T03:38:09.152934+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-01 10:38:09.179892+07
f963f787-bb31-4b0f-9b97-b4a7b4b8353a	2c7a5a9a-ea92-4491-abfe-69752ea73d84	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-01T03:38:52.133438+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-01 10:38:52.162747+07
846d961b-775f-4b1e-84bd-c2e9c895bf64	8bd7285e-69e7-45f5-9a0d-a377682b053b	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "6c37b733-4143-4e07-b111-c5d3a475abfa", "location": null, "device_id": "37eaaffb-a8a5-46e0-95af-aaa89069d804", "ip_address": "127.0.0.1", "login_time": "2026-10-01T04:27:26.716249+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-01 11:27:26.833963+07
2e747b74-9a17-4461-957b-b582dd7e948d	819dff58-6c76-44eb-86e3-8b55bbf08602	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "6c37b733-4143-4e07-b111-c5d3a475abfa", "location": null, "device_id": "37eaaffb-a8a5-46e0-95af-aaa89069d804", "ip_address": "127.0.0.1", "login_time": "2026-10-01T04:28:03.855723+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-01 11:28:03.891447+07
2b764804-ec3a-41ed-9797-ffbfc6269c70	2ceb7f1e-44c5-4ce9-9216-5c76de4568dd	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-01T04:28:40.032366+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-01 11:28:40.040159+07
926fffe9-8cff-40de-bb33-a82ab555f1e0	beae70d9-55ce-4521-a551-f4f5fb8ce76a	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-01T04:39:30.183085+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-01 11:39:30.254748+07
27b213fe-82b2-4162-ad1e-76a2c15af851	0b1a7983-72a2-481f-be60-f2f32775d475	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-02T02:38:30.983037+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 09:38:31.108037+07
f2f8ccde-22ad-43f3-b284-056c7b1ab85f	4b9259f2-98cb-4aee-acb7-29359bc921be	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-02T02:39:29.996608+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 09:39:30.025233+07
5fa83e68-d18d-4750-9ff3-f5bff4829cbb	ad3f7cb9-795c-4b27-b4ab-0072509074ee	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "6c37b733-4143-4e07-b111-c5d3a475abfa", "location": null, "device_id": "37eaaffb-a8a5-46e0-95af-aaa89069d804", "ip_address": "127.0.0.1", "login_time": "2026-10-02T02:39:43.724413+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 09:39:43.747897+07
8ac316ef-f057-4336-aa33-b14694312726	f9defbc7-281e-41a6-84b7-61c44cd7e7c9	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a15177d9-f5f6-48dc-9b72-08519550d909", "location": null, "device_id": "c6bbb01a-4a5e-415c-9c1f-21d409242490", "ip_address": "127.0.0.1", "login_time": "2026-10-02T02:41:25.983852+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "SGsMYNhy2FKmak33RA26rCBIk4jtzaSyH3kEl--WxVY", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 09:41:26.010998+07
0170c571-2510-457f-b4ef-9d35280f6a48	ada42804-597f-4676-b64b-f5f27ba6e736	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-02T02:41:37.727946+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 09:41:37.756752+07
26fde35e-9c1b-45f0-8825-05ac6bdda155	12a62277-3ce6-4c40-8fed-070d287e9b04	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-02T02:43:13.881877+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 09:43:13.915274+07
c8d9b379-e860-42a7-a582-60c4fc5d6c1a	8c878fde-eeef-42b2-961d-0bbbdf0e8d9e	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-02T03:48:30.892148+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 10:48:31.020393+07
0670d776-4c91-43b5-b806-19fcf8842677	da7af56f-9d2d-4502-8d14-38950b42d15d	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "6c37b733-4143-4e07-b111-c5d3a475abfa", "location": null, "device_id": "37eaaffb-a8a5-46e0-95af-aaa89069d804", "ip_address": "127.0.0.1", "login_time": "2026-10-02T03:49:44.381560+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 10:49:44.418123+07
95a2427e-81d8-408c-b700-6dc97642946f	296e789e-3208-41d8-8f2a-6921061a6a12	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-02T03:50:01.063764+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 10:50:01.098002+07
2c8a6619-4c6a-4008-9079-1c8936343d8b	23994a8c-65c3-411e-99b1-cf1e653f6711	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "6c37b733-4143-4e07-b111-c5d3a475abfa", "location": null, "device_id": "37eaaffb-a8a5-46e0-95af-aaa89069d804", "ip_address": "127.0.0.1", "login_time": "2026-10-02T03:54:01.813818+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-02 10:54:01.838117+07
5f3d8924-6897-4d5a-a57f-87d50491667c	3a734e13-f110-493b-b460-899c4d51b376	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-03T01:16:10.327064+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-03 08:16:10.417838+07
8b100803-aa0e-4707-98ed-f3d3053ee6bc	b6fec52b-835e-4306-bfa6-e9bb181763b7	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "6c37b733-4143-4e07-b111-c5d3a475abfa", "location": null, "device_id": "37eaaffb-a8a5-46e0-95af-aaa89069d804", "ip_address": "127.0.0.1", "login_time": "2026-10-03T01:23:45.036965+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-03 08:23:45.083433+07
7194e6fe-161e-476c-bf63-58da09b84981	26084a16-e05c-4807-8f90-0bd4411b6a3e	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-03T01:29:05.226725+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-03 08:29:05.235413+07
0cfd08ac-db3a-4467-a215-cb900f361ce0	39548a77-05ff-41e6-95c7-24ce8bc449ea	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-03T01:54:08.581355+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-03 08:54:08.700827+07
7bd60a7f-b9c2-44f4-8404-0ce557bd437e	d8c762e7-c789-4716-a823-9ec109e1f2fa	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "6c37b733-4143-4e07-b111-c5d3a475abfa", "location": null, "device_id": "37eaaffb-a8a5-46e0-95af-aaa89069d804", "ip_address": "127.0.0.1", "login_time": "2026-10-03T01:54:47.519737+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "tu3QYengtMqsNBfYa03rEL4nIlsJkuBswkO1Tf9sONU", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-03 08:54:47.549283+07
fea71570-d86f-4d29-9f76-e11ce1e7c4e5	161b2aa0-a01c-4185-9617-fb6f4dd52564	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-26T10:33:19.609126+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-26 17:33:19.780101+07
1f1f477e-c79b-44f6-8bf9-7ed75fd62648	b1693d69-e4d2-4dac-b0ba-ea65ebfe6ef9	47306660-d721-4bc6-af96-bb584fd67f3b	73658b03-ff4a-4826-bc74-58e43b66d153	0.1200	low	allow	{"user_id": "a47a952d-3093-430d-adc1-fbd773f48d88", "location": null, "device_id": "ef98f582-a10c-434c-a132-c7f8bfb06eba", "ip_address": "127.0.0.1", "login_time": "2026-10-28T04:35:07.336951+00:00", "user_agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36", "credential_id": "lrrWzF4Qy5uJUVNAw17qr64zuB2cbGicBdENI6bJWXo", "demo_scenario": null}	{"engine": "MOCK AI", "summary": "Localhost matches the predefined low risk demo scenario."}	\N	2026-10-28 11:35:07.462891+07
\.


--
-- Data for Name: risk_feedback; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.risk_feedback (id, risk_assessment_id, labeled_by, label, note, created_at) FROM stdin;
\.


--
-- Data for Name: risk_policies; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.risk_policies (id, name, allow_threshold, deny_threshold, max_failed_attempts, lockout_minutes, step_up_methods, otp_ttl_seconds, session_ttl_minutes, blocked_countries, is_active, updated_by, created_at, updated_at) FROM stdin;
73658b03-ff4a-4826-bc74-58e43b66d153	Default Demo Policy	0.300	0.700	5	15	{email_otp}	300	480	{}	t	\N	2026-09-28 11:26:21.688918+07	2026-09-28 11:26:21.688918+07
\.


--
-- Data for Name: security_alerts; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.security_alerts (id, user_id, risk_assessment_id, type, severity, message, is_read, created_at, resolved_at) FROM stdin;
d44afdfb-725a-4885-9c53-cf18e1dbcb1b	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	41ffec43-8bf5-4a7e-a17f-8031aa766f5a	high_risk_login	critical	A high-risk tester simulation was blocked.	f	2026-09-28 11:38:04.155035+07	\N
2b3efb7f-1cb2-44bb-9f9c-5f61d09ee766	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	d9932c2c-ffa3-4280-ba2a-cb35c887fe88	high_risk_login	critical	A high-risk tester simulation was blocked.	f	2026-09-28 11:38:07.676111+07	\N
9ed7e2c2-e4e8-4583-9df0-a420f433ac4a	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	07966d14-224f-46ae-9bb6-7f5c83c4ff09	high_risk_login	critical	A high-risk tester simulation was blocked.	f	2026-09-28 11:38:08.623057+07	\N
deb4a17a-bfcc-48ea-a49d-2553054ecee0	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	7c9e8deb-3a4a-4a39-bfd7-2803cc9c3e45	high_risk_login	critical	A high-risk tester simulation was blocked.	f	2026-09-28 11:38:09.340281+07	\N
36076401-b307-4eb0-8826-22bbb6ab58ab	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	f2182214-29c6-4be1-b387-00490ffd53e4	high_risk_login	critical	A high-risk tester simulation was blocked.	f	2026-09-28 11:38:10.02707+07	\N
6d4e6d17-0c2e-4c1f-8158-1c1b6d16a761	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	fb62d1a0-24e8-4c82-90dc-75489ddc45e5	high_risk_login	critical	A high-risk tester simulation was blocked.	f	2026-09-28 11:38:10.554105+07	\N
f19fefff-bcb2-49f5-9b41-93663d5ca886	75886ec4-bb5b-4ce8-96bc-23c522a20e9e	edd9c995-0de1-419f-bd6d-2ece7566219d	high_risk_login	critical	A high-risk tester simulation was blocked.	f	2026-09-28 12:03:12.508732+07	\N
\.


--
-- Data for Name: sessions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.sessions (id, user_id, login_attempt_id, device_id, credential_id, refresh_token_hash, ip_address, user_agent, risk_level, step_up_completed, created_at, last_active_at, expires_at, revoked_at, revoked_reason) FROM stdin;
9b910a37-7fc4-4610-a15c-8e04accbd513	a47a952d-3093-430d-adc1-fbd773f48d88	49ad7ee8-1249-4d24-ac81-ae3042999838	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	6365488df5e555eac1506f65e673ad9ce27bc4b3b24d71b6984222f858455be0	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-01 10:35:09.36795+07	2026-10-01 10:35:09.36795+07	2026-10-01 18:35:09.407673+07	2026-10-01 10:36:17.083857+07	user_logout
0c0e8f44-9ec8-4402-8281-c7d4dfe3349b	a47a952d-3093-430d-adc1-fbd773f48d88	b8c0f3ba-b88b-4c18-b2ce-56eca99fefb6	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	afe2e87e2a5711b93738aa91ef2eb597c81105c18d355d422781f4760267e3da	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-01 10:38:09.179892+07	2026-10-01 10:38:09.179892+07	2026-10-01 18:38:09.185612+07	2026-10-01 10:38:31.78083+07	user_logout
538595c6-bc5d-48b0-b4ac-6e6df224eccc	a47a952d-3093-430d-adc1-fbd773f48d88	2c7a5a9a-ea92-4491-abfe-69752ea73d84	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	5a19afabeb4bbb06857f9bd66b5fd965417e05857952146f4110537e8b6e30d5	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-01 10:38:52.162747+07	2026-10-01 10:38:52.162747+07	2026-10-01 18:38:52.17458+07	2026-10-01 11:26:50.305723+07	user_logout
6346dd6f-9933-438b-ac93-2aff947e4669	6c37b733-4143-4e07-b111-c5d3a475abfa	8bd7285e-69e7-45f5-9a0d-a377682b053b	37eaaffb-a8a5-46e0-95af-aaa89069d804	68c85171-6282-4296-917f-a548380aa32d	8a2350cdb5af53f6c9083ee03a9d35b9ef97c1bb72dc92bd6a08846c9da3185d	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-01 11:27:26.833963+07	2026-10-01 11:27:26.833963+07	2026-10-01 19:27:26.861446+07	\N	\N
e7e13a0a-9847-41e4-b6d8-0a9a86c60ff8	6c37b733-4143-4e07-b111-c5d3a475abfa	819dff58-6c76-44eb-86e3-8b55bbf08602	37eaaffb-a8a5-46e0-95af-aaa89069d804	68c85171-6282-4296-917f-a548380aa32d	fcefd0231a23ecc2cca82a29b235e207f68954fb9937db3f6362b322168203e4	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-01 11:28:03.891447+07	2026-10-01 11:28:03.891447+07	2026-10-01 19:28:03.900974+07	2026-10-01 11:28:16.584834+07	user_logout
311f8c85-efd0-49a8-9858-162bc76be361	a47a952d-3093-430d-adc1-fbd773f48d88	2ceb7f1e-44c5-4ce9-9216-5c76de4568dd	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	abd372118eb87e0d05d6e835ba416115da6f6f153a7a00d076ea0bc096b9f294	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-01 11:28:40.040159+07	2026-10-01 11:28:40.040159+07	2026-10-01 19:28:40.047893+07	2026-10-01 11:39:09.473216+07	user_logout
1371c51c-e3ce-4b86-a4ef-7d256e6c9cdc	a47a952d-3093-430d-adc1-fbd773f48d88	beae70d9-55ce-4521-a551-f4f5fb8ce76a	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	12ff703432b226127e9cb7cda5f3eaa834ad522996c6e530794369f112dedf8b	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-01 11:39:30.254748+07	2026-10-01 11:39:30.254748+07	2026-10-01 19:39:30.301397+07	\N	\N
8402b5ad-be70-4613-be6e-f6bd7b1198f0	a47a952d-3093-430d-adc1-fbd773f48d88	0b1a7983-72a2-481f-be60-f2f32775d475	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	003f2864e92713cb4608b5ec2432b9148aa3e6d00881a364e2fbb2c7e6a82d99	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 09:38:31.108037+07	2026-10-02 09:38:31.108037+07	2026-10-02 17:38:31.147043+07	2026-10-02 09:39:14.7372+07	user_logout
e5f0ac88-d89b-4966-8bbc-b2adf49a4c64	a47a952d-3093-430d-adc1-fbd773f48d88	4b9259f2-98cb-4aee-acb7-29359bc921be	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	b3159664cced94fc86bb0cf8def6958af169c9b5297afdf3892f24e6bdd007f6	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 09:39:30.025233+07	2026-10-02 09:39:30.025233+07	2026-10-02 17:39:30.029554+07	2026-10-02 09:39:32.367854+07	user_logout
2a479d7e-06bd-4c78-8024-6746c4f68e62	6c37b733-4143-4e07-b111-c5d3a475abfa	ad3f7cb9-795c-4b27-b4ab-0072509074ee	37eaaffb-a8a5-46e0-95af-aaa89069d804	68c85171-6282-4296-917f-a548380aa32d	20c6061823658766ef9f0f58b4651a4ebb4940d6f77e324d190039b668cf41eb	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 09:39:43.747897+07	2026-10-02 09:39:43.747897+07	2026-10-02 17:39:43.755343+07	\N	\N
66af5bb3-0892-4ea0-a833-568af3e0ce4a	a15177d9-f5f6-48dc-9b72-08519550d909	f9defbc7-281e-41a6-84b7-61c44cd7e7c9	c6bbb01a-4a5e-415c-9c1f-21d409242490	0814b3ad-a0ef-4cae-9b1e-0822644204ad	da6b3bbd119edf86f5ec25f87a1302594c6ce28fb08c1b64bf25f458049dfbb8	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 09:41:26.010998+07	2026-10-02 09:41:26.010998+07	2026-10-02 17:41:26.015973+07	2026-10-02 09:41:29.608357+07	user_logout
0f55e1be-aa04-4ffc-80a7-e1963d381918	a47a952d-3093-430d-adc1-fbd773f48d88	ada42804-597f-4676-b64b-f5f27ba6e736	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	75c2faee2843eb8af465ee7562aa743dc032d20b711938e337d4d2548aacc35d	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 09:41:37.756752+07	2026-10-02 09:41:37.756752+07	2026-10-02 17:41:37.758246+07	2026-10-02 09:41:57.396133+07	user_logout
8e232b74-296e-4dbb-a008-86437b11a692	a47a952d-3093-430d-adc1-fbd773f48d88	12a62277-3ce6-4c40-8fed-070d287e9b04	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	51ff3755bebfae6963e60141fa7f2bd1e64db49f328e627c8b50b45a96dd0a46	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 09:43:13.915274+07	2026-10-02 09:43:13.915274+07	2026-10-02 17:43:13.920537+07	\N	\N
7ff51132-9e92-44f1-a086-fea7c00d85e6	a47a952d-3093-430d-adc1-fbd773f48d88	8c878fde-eeef-42b2-961d-0bbbdf0e8d9e	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	fd0e08891ca159a5f91d7ef16f0481d39870befd7a61817abe30c7822026bc7b	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 10:48:31.020393+07	2026-10-02 10:48:31.020393+07	2026-10-02 18:48:31.057651+07	2026-10-02 10:49:08.887126+07	user_logout
6d5fbdcd-ffce-4d78-a242-ae20d903d42c	6c37b733-4143-4e07-b111-c5d3a475abfa	da7af56f-9d2d-4502-8d14-38950b42d15d	37eaaffb-a8a5-46e0-95af-aaa89069d804	68c85171-6282-4296-917f-a548380aa32d	b3fe8a1406eaa5fa826bd1e5f012bc7abd8167b797e65265f5642a448f19dbae	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 10:49:44.418123+07	2026-10-02 10:49:44.418123+07	2026-10-02 18:49:44.422025+07	2026-10-02 10:49:54.421053+07	user_logout
12aab494-3e5e-4894-b17b-4f1df71f72b6	a47a952d-3093-430d-adc1-fbd773f48d88	296e789e-3208-41d8-8f2a-6921061a6a12	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	0a03f1aadab0c920c31cd0aed30492c34bff310258d291c23ddf299bd6d7318f	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 10:50:01.098002+07	2026-10-02 10:50:01.098002+07	2026-10-02 18:50:01.094967+07	2026-10-02 10:53:47.525062+07	user_logout
210613c0-57a4-4a70-91d0-eab8c6a55f85	6c37b733-4143-4e07-b111-c5d3a475abfa	23994a8c-65c3-411e-99b1-cf1e653f6711	37eaaffb-a8a5-46e0-95af-aaa89069d804	68c85171-6282-4296-917f-a548380aa32d	264d46f58dac8fb7fb973bc93b81946c169b07ae375c4b39a3052acf6e2affd7	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-02 10:54:01.838117+07	2026-10-02 10:54:01.838117+07	2026-10-02 18:54:01.855063+07	\N	\N
891eafd7-0378-45d0-978e-0c6d237dbf28	a47a952d-3093-430d-adc1-fbd773f48d88	3a734e13-f110-493b-b460-899c4d51b376	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	16c904d58015b04b68e7b5e2ec232116c344733e1e1bd09864ca93726a2bffbd	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-03 08:16:10.417838+07	2026-10-03 08:16:10.417838+07	2026-10-03 16:16:10.481986+07	2026-10-03 08:16:43.098855+07	user_logout
2e198836-01d9-4763-8160-42356742c737	6c37b733-4143-4e07-b111-c5d3a475abfa	b6fec52b-835e-4306-bfa6-e9bb181763b7	37eaaffb-a8a5-46e0-95af-aaa89069d804	68c85171-6282-4296-917f-a548380aa32d	c548095edfd3cce3cbeffd8e19633d3f3e50aba43eb29e5b863758cbc98efc46	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-03 08:23:45.083433+07	2026-10-03 08:23:45.083433+07	2026-10-03 16:23:45.085306+07	2026-10-03 08:24:03.172377+07	user_logout
1ca99d13-ac0f-4b4f-9131-b04779ca5e06	a47a952d-3093-430d-adc1-fbd773f48d88	26084a16-e05c-4807-8f90-0bd4411b6a3e	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	150adbcb2ff8a57516d4acf6ff63f3818ba43313b8de20a78aa711fee3009c9e	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-03 08:29:05.235413+07	2026-10-03 08:29:05.235413+07	2026-10-03 16:29:05.283221+07	2026-10-03 08:29:31.506719+07	user_logout
bcb5ec11-61b1-4339-846e-74af3ddd0fa8	a47a952d-3093-430d-adc1-fbd773f48d88	39548a77-05ff-41e6-95c7-24ce8bc449ea	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	03b06ddbc8ab8826fa67982d36e2b6636532dd7b80a287d1645f482c73d74809	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-03 08:54:08.700827+07	2026-10-03 08:54:08.700827+07	2026-10-03 16:54:08.736077+07	2026-10-03 08:54:36.173352+07	user_logout
cf896a3f-4326-499e-ace7-e6caa1c5425c	6c37b733-4143-4e07-b111-c5d3a475abfa	d8c762e7-c789-4716-a823-9ec109e1f2fa	37eaaffb-a8a5-46e0-95af-aaa89069d804	68c85171-6282-4296-917f-a548380aa32d	8c01c9c54b0d4d4ab0d76d85836a12b9b8331e53649d0d74f01c5b2931ce4156	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-03 08:54:47.549283+07	2026-10-03 08:54:47.549283+07	2026-10-03 16:54:47.562183+07	2026-10-03 08:55:55.457664+07	user_logout
e5e3f03d-d51b-4668-b724-5f71604fea6b	a47a952d-3093-430d-adc1-fbd773f48d88	161b2aa0-a01c-4185-9617-fb6f4dd52564	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	2ed83c62b4da568b1fab8be1b1e9da75fd173d6b289f4abce3d9aa187e98436c	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-26 17:33:19.780101+07	2026-10-26 17:33:19.780101+07	2026-10-27 01:33:19.876381+07	2026-10-26 17:33:32.545889+07	user_logout
c1c540cd-4fa6-4620-9999-3c981211ead1	a47a952d-3093-430d-adc1-fbd773f48d88	b1693d69-e4d2-4dac-b0ba-ea65ebfe6ef9	ef98f582-a10c-434c-a132-c7f8bfb06eba	9f66da17-a45d-416d-8ff5-fb34f7a47c06	453e7807831df064e14d6e70e1445e4a9631f9ed1db2f2f5e0153c49b738eeb8	127.0.0.1	Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36	low	f	2026-10-28 11:35:07.462891+07	2026-10-28 11:35:07.462891+07	2026-10-28 19:35:07.522293+07	\N	\N
\.


--
-- Data for Name: step_up_challenges; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.step_up_challenges (id, login_attempt_id, user_id, method, code_hash, attempts, max_attempts, status, created_at, expires_at, verified_at) FROM stdin;
\.


--
-- Data for Name: user_behavior_profiles; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.user_behavior_profiles (user_id, usual_countries, usual_login_hours, total_success, total_failed, avg_logins_per_day, last_login_country, last_login_lat, last_login_lon, last_login_at, updated_at) FROM stdin;
\.


--
-- Data for Name: users; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.users (id, username, email, display_name, webauthn_user_id, role, status, email_verified, failed_attempts, locked_until, last_login_at, created_at, updated_at) FROM stdin;
75886ec4-bb5b-4ce8-96bc-23c522a20e9e	demo	demo@example.com	Demo User	\\xd42ad235945d699b5e0c3ad8f5e0f1a6ebf2ac5305a991658d17ce32bad35870	user	active	f	0	\N	\N	2026-09-28 11:26:21.688918+07	2026-09-28 11:26:21.688918+07
c4d0e481-76fa-4254-a071-84ffa8a6a008	test2	leminh18012005@gmail.com	minh le	\\x1e47272097dbc8d69f7a09b3e94efe365f05ae3f2263cfda25fad7a065d27610	user	pending	f	0	\N	\N	2026-09-28 12:01:13.966507+07	2026-09-28 12:01:13.966507+07
87978408-6849-4f97-86b1-626d17ad191f	test6	leminh1801332005@gmail.com	minh le	\\xe71d96897cc38798d46cbe5916cd3cc5fe9ee0a61b7fd462386e9dcbedb6f422	user	pending	f	0	\N	\N	2026-10-01 10:19:50.762698+07	2026-10-01 10:19:50.762698+07
9b5ebb1c-9874-421e-acea-482665208363	test7	leminh1801200522@gmail.com	minh le	\\xe9e3adecdb64c860a08a6cc054f6815d1b0724921d15c0e8a86feaf707fb00f8	user	pending	f	0	\N	\N	2026-10-01 10:20:16.700559+07	2026-10-01 10:20:16.700559+07
e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	test3	leminhminh18012005@gmail.com	minh le	\\x6abb499267fceb9a5664b97f5e81516c150513d850dd7a858683a61addb57a1b	user	active	f	0	\N	\N	2026-09-28 12:05:12.3243+07	2026-09-28 12:05:12.3243+07
a15177d9-f5f6-48dc-9b72-08519550d909	test9	leminh1338012005@gmail.com	minh le	\\x8954fb70e9d802d9c4d4e2b2bb133394c8c793618a6dea8200b818fa16db4250	user	disabled	f	0	\N	2026-10-02 09:41:25.983852+07	2026-10-02 09:40:57.684383+07	2026-10-02 09:40:57.684383+07
6c37b733-4143-4e07-b111-c5d3a475abfa	test8	leminh1801233005@gmail.com	minh le	\\x3ad650fc4302403ffae024c8a5862b8b39ff0799bcea83bf416ba8ed0f21df82	user	active	f	0	\N	2026-10-03 08:54:47.519737+07	2026-10-01 11:27:06.205714+07	2026-10-01 11:27:06.205714+07
a47a952d-3093-430d-adc1-fbd773f48d88	admin	admin@example.com	System Administrator	\\xe95a8ffa513c6faf35122d0d9e79e5395e2e1101f3309ca4cec7e668c2d1f3f4	admin	active	f	0	\N	2026-10-28 11:35:07.336951+07	2026-09-28 11:26:21.688918+07	2026-09-28 11:26:21.688918+07
\.


--
-- Data for Name: webauthn_challenges; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.webauthn_challenges (id, user_id, challenge, type, ip_address, created_at, expires_at, used_at) FROM stdin;
d079d516-8493-4512-8617-b8c19a62e469	c4d0e481-76fa-4254-a071-84ffa8a6a008	f8gACaztqs8GeF_lIk_rVui50qZHHIEISpCeUu0Xrqc	registration	127.0.0.1	2026-09-28 12:01:14.084603+07	2026-09-28 12:06:14.105235+07	\N
6e42e5d5-86eb-4773-b72b-09474042623a	c4d0e481-76fa-4254-a071-84ffa8a6a008	3O3T5oVFykkKgFyk7gs0wgTOuuRVeq-W0ytbYQ9-eTc	registration	127.0.0.1	2026-09-28 12:01:29.176265+07	2026-09-28 12:06:29.174563+07	\N
44d161fe-05b5-459b-98a5-531d60818838	c4d0e481-76fa-4254-a071-84ffa8a6a008	itNFYAYjW09zvfj-mYlqMOaT0LfViYqqODtK1VdzN3I	registration	127.0.0.1	2026-09-28 12:01:46.419969+07	2026-09-28 12:06:46.417329+07	\N
7f3b725c-1432-4385-90ba-d9f047394b79	c4d0e481-76fa-4254-a071-84ffa8a6a008	Fwt2kVHDeA5HMvvMsAANGhYLzNj2v-75qGZoCZBPw0k	registration	127.0.0.1	2026-09-28 12:01:57.879066+07	2026-09-28 12:06:57.881011+07	\N
926da00b-7a92-4cdc-b0fd-bf37ebe1c078	c4d0e481-76fa-4254-a071-84ffa8a6a008	02556A5Lm6UkG0E_jKP9J0iJx509Ou2rUClBv-votpk	registration	127.0.0.1	2026-09-28 12:02:18.536007+07	2026-09-28 12:07:18.53733+07	2026-09-28 12:02:33.863692+07
8b69c34b-ce9f-4e19-9d83-835c0d72f5bf	c4d0e481-76fa-4254-a071-84ffa8a6a008	7aI-Z_KzPjqNmLr1dbHQVJPu1mOGuWJd2vaTzk55oGg	registration	127.0.0.1	2026-09-28 12:02:36.986273+07	2026-09-28 12:07:36.988313+07	\N
00e0222e-5e18-4bc2-898a-9b897aa9c2df	c4d0e481-76fa-4254-a071-84ffa8a6a008	gYkN3WSfPNwiCtL-xRZ-U5-nUjgI3YESY4Y5KifaduE	registration	127.0.0.1	2026-09-28 12:02:51.968433+07	2026-09-28 12:07:51.966919+07	\N
cc366fa1-fd0f-4c62-95d1-134fe9603fd3	c4d0e481-76fa-4254-a071-84ffa8a6a008	UoZparHmqDhBdFkWUAuAzWMkA1h6Vfch4KnV-NRtBAI	registration	127.0.0.1	2026-09-28 12:03:22.224977+07	2026-09-28 12:08:22.226774+07	2026-09-28 12:03:36.613193+07
42f9af2d-2c0e-46e0-bdae-6dbbf0febb47	c4d0e481-76fa-4254-a071-84ffa8a6a008	wp3i-BnPoZBn6zkCArbgwjhW9M6f6yuGOiEcKpgicWQ	registration	127.0.0.1	2026-09-28 12:03:39.87188+07	2026-09-28 12:08:39.869502+07	\N
8e7b1cf7-180c-44fc-a05c-754e74ecbb54	e9a27b7d-de5d-4610-90b5-a8cfa16fe3ef	S4jqISNdb4EbhLXbsgBIyVk5uGZki6qe_2MXgag-iFw	registration	127.0.0.1	2026-09-28 12:05:12.354904+07	2026-09-28 12:10:12.357033+07	2026-09-28 12:05:29.491447+07
9785e310-c02e-4847-9489-b56dde9920f6	9b5ebb1c-9874-421e-acea-482665208363	UsrNpMZ5yXIvtUerI71xMdiMq6Xh-7qlGRAzX9MLEFA	registration	127.0.0.1	2026-10-01 10:20:16.746392+07	2026-10-01 10:25:16.763003+07	2026-10-01 10:20:40.04428+07
715ac2f5-b11e-4e9e-80e4-d32f28de520b	a47a952d-3093-430d-adc1-fbd773f48d88	fGF6BFTgzsbheNJVip2x_3ypwffmxdGYdsBfByS3Zhw	registration	127.0.0.1	2026-10-01 10:23:07.629948+07	2026-10-01 10:28:07.633528+07	2026-10-01 10:23:14.835628+07
db16be4b-faf9-4279-9eaa-f1c3cf60cd39	a47a952d-3093-430d-adc1-fbd773f48d88	xKsK6INQr_pfLWoUidcweZSSmbELyrqzk4YtgrddBzo	registration	127.0.0.1	2026-10-01 10:23:18.022973+07	2026-10-01 10:28:18.025528+07	2026-10-01 10:23:24.39058+07
4fccd90a-8d62-4a75-8b2b-6de95c579b82	a47a952d-3093-430d-adc1-fbd773f48d88	dhwgT2l6XwFxhEt8RTrOvqAgUkiUnN91wJPdWUxkaD4	registration	127.0.0.1	2026-10-01 10:29:24.051513+07	2026-10-01 10:34:24.083958+07	2026-10-01 10:29:30.45393+07
06828149-cd93-4a12-8efb-3adc195c8bdf	a47a952d-3093-430d-adc1-fbd773f48d88	Fp7pJzFK_WYA5IijtAKtyc3XYhNeCyfgEvb9Uho7K2I	registration	127.0.0.1	2026-10-01 10:34:37.792628+07	2026-10-01 10:39:37.795387+07	2026-10-01 10:34:45.754198+07
6d3b1ba1-b537-4744-90f5-63081a291ead	a47a952d-3093-430d-adc1-fbd773f48d88	0R5DKY1LmdQ7RHH7J2Yqf6U6sM4Dbicsn0WvRrw7CaI	authentication	127.0.0.1	2026-10-01 10:35:04.100563+07	2026-10-01 10:40:04.128783+07	2026-10-01 10:35:09.259744+07
2a6c8a5f-d154-49b1-a27a-f95d29e6fa3f	a47a952d-3093-430d-adc1-fbd773f48d88	Oh5qzlTz_8ScvfeJo37_X9jy5cI78Piohh1ulDfwV58	authentication	127.0.0.1	2026-10-01 10:38:03.217781+07	2026-10-01 10:43:03.219351+07	2026-10-01 10:38:09.152934+07
ec98915a-82db-4177-8b75-786ebd169195	a47a952d-3093-430d-adc1-fbd773f48d88	fw4CPFgbDUBIaCWHdJeYKvXdtbh-ts2j_zUwrONrG_w	authentication	127.0.0.1	2026-10-01 10:38:47.051486+07	2026-10-01 10:43:47.05309+07	2026-10-01 10:38:52.133438+07
ebcbd9ac-4120-41ae-8a0f-0d4dc5d7e751	6c37b733-4143-4e07-b111-c5d3a475abfa	RxzFA_hKIajPDVRiATRDMTGd4iVlnrXLmGeKaA0_LOE	registration	127.0.0.1	2026-10-01 11:27:06.577726+07	2026-10-01 11:32:06.606562+07	2026-10-01 11:27:17.181374+07
bf05f1e4-4dd6-43ab-a8c9-2aac9cfbce51	6c37b733-4143-4e07-b111-c5d3a475abfa	efMcgwAbe8z1VHoBAt4MTg9OYhm85Bbss1elwoimDK4	authentication	127.0.0.1	2026-10-01 11:27:22.566465+07	2026-10-01 11:32:22.595937+07	2026-10-01 11:27:26.716249+07
64308055-a581-4bf6-80c2-30cffeae7324	6c37b733-4143-4e07-b111-c5d3a475abfa	Vmf0Q8Wy6WQmT6aWQ8hZ06pYbruh6ynQZP-i4dJRbow	registration	127.0.0.1	2026-10-01 11:27:34.557778+07	2026-10-01 11:32:34.564889+07	\N
6a181d26-e42f-4b86-a01c-754ac67325ee	6c37b733-4143-4e07-b111-c5d3a475abfa	t0bYys1NAfQrsUxHgPcc82GTtwfFXCn_973L-LfRq1w	authentication	127.0.0.1	2026-10-01 11:27:58.766912+07	2026-10-01 11:32:58.76914+07	2026-10-01 11:28:03.855723+07
29615556-0b9e-4586-a98e-209f497b7a04	a47a952d-3093-430d-adc1-fbd773f48d88	4OLEYBYXvIwVvBRsAvNc6ZIbJqneIW_q9dVCB2k3reM	authentication	127.0.0.1	2026-10-01 11:28:35.777878+07	2026-10-01 11:33:35.78106+07	2026-10-01 11:28:40.032366+07
d4a2087d-d29a-45d1-9bd2-911d055f999a	a47a952d-3093-430d-adc1-fbd773f48d88	1VsLa7iHn343Bu1G1Bs5f64UV09DvR9_rFGPzFsHBv4	authentication	127.0.0.1	2026-10-01 11:39:24.231362+07	2026-10-01 11:44:24.245175+07	2026-10-01 11:39:30.183085+07
f820ee01-1373-4fdb-bd84-f8a4ed2e72cf	a47a952d-3093-430d-adc1-fbd773f48d88	-ddaeiRlnigY17LeLX_vGSZbgDvFLLlqZtRGgAGgDek	authentication	127.0.0.1	2026-10-02 09:38:23.253394+07	2026-10-02 09:43:23.298726+07	2026-10-02 09:38:30.983037+07
347eb6c6-548b-423d-b4ed-2c5e4a4adec3	a47a952d-3093-430d-adc1-fbd773f48d88	r2C81d_-463mu_iUMDLl4Iq-I7s5eV3KKTzF6Z1jlfM	authentication	127.0.0.1	2026-10-02 09:39:17.208347+07	2026-10-02 09:44:17.208797+07	2026-10-02 09:39:29.996608+07
711da635-7246-4b94-a32c-b746d43fad46	6c37b733-4143-4e07-b111-c5d3a475abfa	DOy_9klI255b4Nn7-mBs4zoXlC6d__-ipevyVOQhlxc	authentication	127.0.0.1	2026-10-02 09:39:38.701887+07	2026-10-02 09:44:38.699288+07	2026-10-02 09:39:43.724413+07
b8eeb332-d1bc-44b7-a189-4df5f9879400	a15177d9-f5f6-48dc-9b72-08519550d909	OOkd-0XHTajhrCw2lJ3oqSQJGf8agtsNO02jXqxqdhg	registration	127.0.0.1	2026-10-02 09:40:57.714764+07	2026-10-02 09:45:57.712195+07	2026-10-02 09:41:09.131256+07
a5e45b6d-b885-425a-b4a6-388fcd30318a	a15177d9-f5f6-48dc-9b72-08519550d909	VtFbp8CC9M0U8kOaTlEpyI_U1kdSfFVqJq_mVIoEO_Q	authentication	127.0.0.1	2026-10-02 09:41:21.239084+07	2026-10-02 09:46:21.240428+07	2026-10-02 09:41:25.983852+07
4b6c6a1f-0c8b-4dab-9b09-40b0eb56f2d3	a47a952d-3093-430d-adc1-fbd773f48d88	jJX57-UA-NFcjMmkcQShONyb8K23ixcUfSrmxmKxRsQ	authentication	127.0.0.1	2026-10-02 09:41:33.398867+07	2026-10-02 09:46:33.395949+07	2026-10-02 09:41:37.727946+07
e4bd1c32-0d64-4d05-813d-ec2dac386cce	a47a952d-3093-430d-adc1-fbd773f48d88	9fNh8bhrowGhFa27IBgMAUUdYdDmaRgqUk8gdJ2Tn8k	authentication	127.0.0.1	2026-10-02 09:43:07.71689+07	2026-10-02 09:48:07.718046+07	2026-10-02 09:43:13.881877+07
bd9d1696-9aa4-4142-a4f9-61f9d06eefb3	a47a952d-3093-430d-adc1-fbd773f48d88	B3gspeL0sfw5xCaPbLpVtOxP2SMtafXu846qiT0YTP0	authentication	127.0.0.1	2026-10-02 10:48:25.766268+07	2026-10-02 10:53:25.841966+07	2026-10-02 10:48:30.892148+07
e6cdb0dc-8c78-423e-afe8-355ecd5b1495	6c37b733-4143-4e07-b111-c5d3a475abfa	xt9tFPhPZMDfXTEvWhAOo_QfxaI_HKH_xaKSvLr7P-0	authentication	127.0.0.1	2026-10-02 10:49:40.712707+07	2026-10-02 10:54:40.715146+07	2026-10-02 10:49:44.38156+07
58080099-2b63-44ef-8a81-4b4d54df6a17	a47a952d-3093-430d-adc1-fbd773f48d88	xC9k4DCjKUsVIuARz9uKvRbi3t9tDNswLkDOBiBKgfY	authentication	127.0.0.1	2026-10-02 10:49:57.32954+07	2026-10-02 10:54:57.331526+07	2026-10-02 10:50:01.063764+07
acce6d9d-b54d-4454-9e72-e7bd42e326c9	6c37b733-4143-4e07-b111-c5d3a475abfa	aMCrogeEgavArqDvzB7XH2EmwTzPyxdeeiWDgqVxNgw	authentication	127.0.0.1	2026-10-02 10:53:54.413724+07	2026-10-02 10:58:54.414448+07	2026-10-02 10:54:01.813818+07
a8dd600f-2561-420d-ae33-39b73a143f67	a47a952d-3093-430d-adc1-fbd773f48d88	q3p6VOWbtPNpQA2obz1TCbbvk1_ixwk5QG2qXiEMzNQ	authentication	127.0.0.1	2026-10-03 08:16:00.824611+07	2026-10-03 08:21:00.872361+07	2026-10-03 08:16:10.327064+07
0dd7f39f-5552-46e9-8a2a-a56ebf642545	6c37b733-4143-4e07-b111-c5d3a475abfa	SkBf56--neH-fcJB8lOjLuphQc5rOj-3hW58Wt76Lhs	authentication	127.0.0.1	2026-10-03 08:23:40.315259+07	2026-10-03 08:28:40.380646+07	2026-10-03 08:23:45.036965+07
91708a7c-4bed-4b6c-ac7f-8c9d18d3f03f	a47a952d-3093-430d-adc1-fbd773f48d88	pqJt0zoVVdhLpAY1tZNa332vUhF3sHB-uEtS2LqlowQ	authentication	127.0.0.1	2026-10-03 08:28:58.364278+07	2026-10-03 08:33:58.370886+07	2026-10-03 08:29:05.226725+07
48590dfb-2f67-4774-bb81-dcea34279dfe	a47a952d-3093-430d-adc1-fbd773f48d88	S3TolddSL8R9WtfxJ5Hk_H-R7OoNMJYwuscFGlbNrg8	authentication	127.0.0.1	2026-10-03 08:53:56.17368+07	2026-10-03 08:58:56.207642+07	2026-10-03 08:54:08.581355+07
1b25bccd-71ce-4d48-8f60-08dd756f9db5	6c37b733-4143-4e07-b111-c5d3a475abfa	rsv5LIceEMJuoLJxBR84YMRbT02foPB7b-MOz-sm9I4	authentication	127.0.0.1	2026-10-03 08:54:42.264282+07	2026-10-03 08:59:42.267541+07	2026-10-03 08:54:47.519737+07
d548f160-1004-4030-9c3c-389cd5004d3e	a47a952d-3093-430d-adc1-fbd773f48d88	15c5Lhw08TQrx609UI-U0fOzLKYnYtojL-DvDsbA9Q0	authentication	127.0.0.1	2026-10-26 17:33:11.98815+07	2026-10-26 17:38:12.093615+07	2026-10-26 17:33:19.609126+07
4a0bb2ff-4b6c-4eee-a748-cddc2e50729a	a47a952d-3093-430d-adc1-fbd773f48d88	4nokq1z6FzcJ3hC8aaq7Yfnv8fp6R7Us8awtD9ey0Kw	authentication	127.0.0.1	2026-10-28 11:35:00.863131+07	2026-10-28 11:40:00.905105+07	2026-10-28 11:35:07.336951+07
\.


--
-- Name: audit_logs_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.audit_logs_id_seq', 141, true);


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

\unrestrict r58khMR4VHD0qcDCRwxa4FYjoWh5asnxrRaB4WKPBECVO28on8PePcZaonAmmEs

