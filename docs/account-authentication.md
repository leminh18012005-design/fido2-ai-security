# Account authentication and profile setup

This change adds password authentication, Google OpenID Connect, profile fields, avatar uploads, and HttpOnly session cookies alongside the existing passkey flow. It does not alter or backfill existing users, credentials, or sessions.

## Database migration

The account APIs require `user_account_extensions` and return `503 ACCOUNT_MIGRATION_REQUIRED` until migration `database/migrations/20261028_01_account_auth_profile.sql` has been applied. Existing passkey APIs remain available before then.

Before applying it, confirm the PostgreSQL database name and host, make a backup, and review the SQL. From PowerShell in the project root, apply it only to the intended development database:

```powershell
psql -h localhost -U postgres -d fidofinal_db -v ON_ERROR_STOP=1 -f .\database\migrations\20261028_01_account_auth_profile.sql
```

Do not run this against production without a reviewed backup and deployment plan. The down migration keeps account extension data by renaming the table to an archive; PostgreSQL enum values are intentionally retained.

## Passwords

Registration and password login use `/auth/password/register` and `/auth/password/login`. Registration creates the account but does not create a session or sign the user in; the user must sign in separately. Login accepts a username or email in the `identifier` field (the legacy `email` key remains accepted). Passwords are Argon2id hashes, with a 12–128 character policy. Five consecutive failures for an existing account lock it for 15 minutes. Login sessions use the existing `sessions` table and support both the legacy bearer token and the HttpOnly cookie.

Once the account migration is applied, existing Passkey-only and Google-only accounts receive `requires_password_setup: true` from account/session responses until they set a password in Profile → Security. The frontend redirects them to Profile, shows a red warning, and disables other navigation. The backend also blocks authenticated feature endpoints during this state while permitting `/auth/me`, Profile, password setup, and logout.

The app has no configured mail delivery service. Password registration does not claim that verification mail was sent, and password reset is not implemented. Users with an existing passkey can set their first password from the authenticated profile page; accounts that already have a password must provide the current password to change it.

## Google OAuth

Set these backend environment variables after creating a Google OAuth Web client:

```dotenv
GOOGLE_CLIENT_ID=your-client-id
GOOGLE_CLIENT_SECRET=your-client-secret
GOOGLE_REDIRECT_URI=https://api.example.com/auth/google/callback
FRONTEND_URL=https://app.example.com
```

Add the exact callback URL to the Google OAuth client’s authorized redirect URIs. Never add the client secret to frontend variables. Google uses OIDC scopes `openid email profile`; the backend validates the returned OIDC identity and keys the provider link by `sub`. An existing account with the same email is not auto-linked: sign into that account and explicitly link Google from Profile.

For local development, use the matching localhost values in `backend/.env.example`. Google’s real sign-in cannot be exercised until valid credentials and an exact redirect URI are configured.

## HTTPS, passkeys and cookies on mobile

WebAuthn verifies the configured `RP_ID` and `ORIGIN`; do not loosen either check to make a phone work. For a deployed site, set `RP_ID` to the site host (for example `app.example.com`), `ORIGIN` to the exact browser origin, `CORS_ORIGINS` to the frontend origin, and `GOOGLE_REDIRECT_URI` to the exact API callback. Use HTTPS and set `AUTH_COOKIE_SECURE=true`. If frontend and API are cross-site, use `AUTH_COOKIE_SAMESITE=none` together with Secure and configure credentialed CORS for the exact frontend origin.

Phones cannot use a developer’s computer `localhost`: use a trusted HTTPS development domain reachable by the phone. Android/iOS browser and authenticator behavior has not been tested on physical devices in this change.

## Avatar storage

Uploads are limited by `AVATAR_MAX_SIZE_BYTES` (default 5 MiB), accept JPEG/PNG/WebP image content, reject animated images, enforce pixel limits, and decode/re-encode sanitized WebP files. Files are stored under `backend/uploads/avatars` by default (gitignored), while only a generated key is stored in PostgreSQL. This local filesystem storage is not shared across multiple API instances and may be ephemeral on some hosting platforms; use durable shared object storage before deploying multiple instances.

## Run locally

From the repository root:

```powershell
cd backend
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m uvicorn app.main:app --reload
```

In another terminal:

```powershell
cd frontend
npm install
npm run dev
```

The frontend reads `VITE_API_BASE_URL` and defaults to `http://localhost:8000`.
