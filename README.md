# FIDO2 + Passkey + AI Risk Assessment

A local full-stack prototype using React, FastAPI, PostgreSQL and browser WebAuthn. Risk assessment is explicitly marked as a mock until the team's real risk service is connected.

## Project layout

```text
backend/       FastAPI application and Python dependencies
frontend/      React + Vite + TypeScript client
database/      The group's PostgreSQL schema (source of truth)
docs/          Architecture, database, API and demo notes
tests/         Backend unit and contract checks
```

## Requirements

- Python 3.12+ (Python 3.14.7 was reported installed; the current Codex terminal cannot resolve its executable yet)
- Node.js and npm
- PostgreSQL 18 (service is running on this machine)
- Git
- A browser and authenticator supporting WebAuthn

## Database

The original schema is [database/fidofinal.sql](database/fidofinal.sql), and the file remains unchanged. On this machine, `backend/.env` connects to `fidofinal_db`; the database already contains all 16 tables and the API's database health check succeeds. The DDL was not re-imported. The demo/admin metadata seed has run.

For a fresh installation, only create and import the database after confirming the target database is empty. These commands do not drop existing data:

```powershell
cd backend
createdb -h localhost -U postgres fidofinal_db
psql -h localhost -U postgres -d fidofinal_db -v ON_ERROR_STOP=1 -f ..\database\fidofinal.sql
```

If `fidofinal_db` already exists, inspect its tables before importing. The supplied DDL is not an idempotent migration and should not be run over an existing schema.

The PostgreSQL service currently requires a password for local connections. Put the connection string in `backend/.env`; never commit that file. The expected format is shown in `backend/.env.example`.

## Backend setup

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
Copy-Item .env.example .env
```

For a fresh installation, edit `.env` with your PostgreSQL password, a long random `SESSION_SECRET`, and a unique `ADMIN_SETUP_TOKEN`, then start the API. The configured `.env` on this machine is local and gitignored; do not overwrite it with the example file.

```powershell
python -m uvicorn app.main:app --reload
```

After importing the supplied SQL into an empty local database, run the idempotent demo seed:

```powershell
python scripts/seed.py
```

It adds admin/demo account metadata, one hashed recovery code per newly created account, the mock policy and mock model metadata. It does not create a passkey or create database tables. Save any recovery codes printed by the seed command; they are shown only once. Register real passkeys through the app.

The current machine's bootstrap token is stored in `backend/.env`. For the seeded `admin` account, open **First-time local admin passkey setup** and enter that token. The API allows bootstrap only while the admin has no active passkey; later passkeys require an authenticated admin session. Sign up ordinary users from the Register tab. A real authenticator must complete passkey registration on the device/browser.

API docs: <http://localhost:8000/docs>. Health check: <http://localhost:8000/health>.

## Frontend setup

```powershell
cd frontend
npm install
npm run dev
```

Open <http://localhost:5173>. WebAuthn requires a secure context; localhost is supported by modern browsers.

## Implemented so far

- FastAPI health and database health routes, CORS limited to the Vite origin, and a shared JSON error format.
- SQLAlchemy mappings for all 16 existing database tables. The app does not run `create_all()` or change the schema.
- Passkey account creation, WebAuthn registration options/verification, login options/verification, challenge expiry and one-use checks, origin/RP ID checks, signature verification, sign-count update, and public-key-only storage.
- Replaceable `RiskEngine` interface and deterministic `DEMO / MOCK AI` low/medium/high responses.
- Login attempt/risk assessment persistence, OTP step-up, session creation only after ALLOW or successful OTP, and logout revocation.
- Recovery codes, passkey/device/session management, login history, alerts, and user dashboard APIs/UI.
- Role-protected admin dashboard, user status management, risk policy editing, audit logs, risk feedback and AI model metadata.
- Tester simulation endpoint/UI and LOW/MEDIUM/HIGH login demo override, both clearly labeled mock.
- Responsive sign-in/register/security pages using the browser's real `@simplewebauthn/browser` calls.
- Password sign-up/sign-in, account profile editing, and sanitized avatar uploads are implemented behind an additive database migration. Google OIDC endpoints are implemented and stay hidden in the UI until credentials are configured.
- Account/session setup, Google OAuth configuration, HTTPS/mobile passkey requirements, and avatar storage limitations are documented in [docs/account-authentication.md](docs/account-authentication.md).
- Optional idempotent metadata seed script. It never makes fake passkeys or creates tables.

Verified on this machine: PostgreSQL connection and database health, 16-table schema mapping, metadata seed and repeat seed, 12 backend tests, Python compilation, and frontend production build. Complete first-time passkey registration and browser authentication with a real authenticator from the app at <http://localhost:5173>. The risk engine is labeled `DEMO / MOCK AI` until the team's real risk service is connected.
