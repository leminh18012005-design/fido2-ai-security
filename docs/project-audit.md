# Project audit

Audit date: 2026-09-28.

## A. Workspace

The workspace initially contained an empty `README.md` and `database/fidofinal.sql`. It was not a Git repository. No application code was overwritten. The supplied SQL file remains unchanged.

## B. Environment

- Node.js 24.15.0, npm 11.12.1, Git 2.54.0.
- PostgreSQL service `postgresql-x64-18` is running; `psql` reports 18.6.
- The user reported Python 3.14.7, but the workspace execution shell could not resolve that installation. Validation used the bundled Python 3.12.14 runtime and a project `.venv`.
- The supplied local environment file was named `.evn`; it has been renamed to the `.env` filename the application reads. Its database URL and secrets were not printed. `.env` is gitignored.
- The configured connection to `fidofinal_db` succeeds. The database already had all 16 expected tables, so the DDL was not imported or modified.
- The database was empty of users and demo metadata before seeding. The idempotent seed now contains `admin` and `demo` users, hashed recovery codes, one active demo risk policy, and one active mock model. No passkeys were fabricated.

## C. Database

The entire 411-line DDL was reviewed. It declares 16 tables, 14 enum types, primary keys, foreign keys, uniqueness constraints and indexes. SQLAlchemy mappings currently match the DDL table and column names. The application does not auto-create or alter tables.

The API's `BLOCK` maps to the existing `risk_decision` enum value `deny`. Table and column names are preserved.

## D. Existing code

No backend or frontend existed. The project now has a FastAPI foundation, schema mappings, auth/risk/tester routes, a Vite React client, and documentation. See [database.md](database.md) for table notes.

## E. Dependencies

Backend packages are declared in `backend/requirements.txt`; test-only packages are in `backend/requirements-dev.txt`. Frontend packages are declared in `frontend/package.json`. The generated virtual environment and `node_modules` are local and ignored by Git.

## F. Architecture

React/Vite + `@simplewebauthn/browser` calls FastAPI. FastAPI maps to PostgreSQL using synchronous SQLAlchemy. WebAuthn verification uses `webauthn` 2.8.0. Gemini is the primary Risk Engine V4.1 scorer: it evaluates server-observed evidence against fixed rules, group caps, and score bands. The backend validates the model output and blocks on scoring failure without a fallback score. OBSERVE is the default; Security Gate failures, locked accounts, and a confirmed blacklisted IP combined with a new location remain hard blocks. Tester simulations remain separate from production login scoring.

## G. Verification and remaining work

- `/health` and `/health/database` both return `ok` with the configured local environment.
- The seed script was run twice. The second run completed without duplicating users, policy, or model.
- Python compilation succeeds; 12 backend tests pass; the Vite production build succeeds.
- The user interface loads locally and exposes sign-in, registration, first-time admin enrollment, and tester simulation.
- Passkey registration and login still require a real authenticator in the user's browser. No passkeys were created during setup.
- A server-side `GEMINI_API_KEY` is required for Gemini-primary scoring; if it is unavailable, login is blocked without a fallback score.
- The bundled Python 3.12.14 runtime was used for validation; Python 3.14.7 was reported by the user but was not the runtime used by the project virtual environment.
