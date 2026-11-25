# End-of-Day Code Review — FIDO2 AI Security System

**Review date:** 2026-11-15  
**Repository:** `D:\TTCS\PythonProject\fido2-ai-security`  
**Branch:** `main`  
**Review scope:** Read-only code/status review. No database or SMTP connection was made.

## 1. Git state

`git status --short` at review:

- Modified: `backend/.env.example`, `backend/app/main.py`, `backend/app/models/entities.py`, `backend/app/routers/account.py`, `auth.py`, `notifications.py`, `risk.py`, `security_center.py`, `user.py`, `backend/app/services/notifications.py`, `backend/app/services/risk_engine.py`.
- Untracked: `database/migrations/20261115_01_notifications.sql` and `.down.sql`.
- No deleted files reported.
- Branch is `main`; no commit/push performed.

The tracked diffs show Phase 1 work in account/auth/notification routes and notification service, plus the pre-existing `LocalRiskEngine` change and `.env.example` change. The latter contains local configuration material and was not reproduced here. The `main.py` and `entities.py` status marks currently have no textual diff (`git diff --name-only` excludes them); likely line-ending/index state, not confirmed. The only new migration currently present is the Notification migration. No Email Outbox worker/model/migration files are present now, despite those appearing in a prior turn’s report.

Checkpoint path exists: `D:\TTCS\backups\fido2-notification-phase14-outbox\`. It was not restored or modified.

`git diff --check`: **FAIL** due to a trailing blank line at EOF in `backend/app/routers/notifications.py`; left unchanged.

## 2. Architecture overview

- FastAPI app and routers: `backend/app/main.py`; routers include auth, account, risk, user, admin, Security Center and notifications.
- Persistence: synchronous SQLAlchemy `SessionLocal` in `backend/app/database.py`; `get_db()` yields a session then closes it. Routers perform explicit commits.
- Models: `backend/app/models/entities.py`, including `User`, `SecurityAlert`, `Notification`, `LoginAttempt`, credentials, sessions, risk assessment and device trust entities.
- Password auth: `backend/app/routers/account.py` (`/auth/password/register`, `/auth/password/login`).
- Passkey/FIDO2: `backend/app/routers/auth.py` (registration/login challenge and verification endpoints).
- Risk: `backend/app/services/risk_engine.py`, `backend/app/routers/risk.py`; local deterministic fallback exists in the dirty risk engine diff.
- Security Center: `backend/app/routers/security_center.py`.
- SMTP config: `backend/app/config.py`; currently disabled by default and configured through settings. No credentials are included in this report.
- `main.py` has no active lifespan worker in current source. `backend/app/services/email_outbox.py` does not exist.

## 3. Feature status

| Feature | Current code evidence | Status / dependency |
|---|---|---|
| Password registration/login | Account router, hash/password verification and explicit commits | Present in source; database-backed runtime not verified. SMTP alert integration is not durable. |
| Passkey registration/login | Auth router, WebAuthn challenge/assertion verification | Present in source; runtime/database not tested. |
| AI risk assessment | Risk router and risk engine, including local fallback in working diff | Present in source; integration/regression not tested in this review. |
| User/Admin dashboards | User/admin routers and React app | Present in source; no UI/API regression tests run. |
| Security Center / lockdown | Security Center router and persisted alert path | Present in source; database not verified. |
| SecurityAlert | Model and several creation sites in auth/account/risk/security_center/user | Creation sites route through `persist_security_alert()` in current diffs where audited; no transaction integration test. |
| Notification model/API | ORM model and `/notifications`, unread count, read-all, mark-read routes | Present in code; migration is untracked and not applied. API is recipient-scoped by authenticated user ID. |
| Notification bell/popup | No bell component found; headers use `HeaderRiskBadge` | Not implemented in frontend. |
| Email alerts | SMTP text/HTML helper and brute-force helper exist | SMTP delivery is not verified. Legacy BackgroundTasks helper remains, but current brute-force call paths and outbox delivery have not been verified end-to-end. |
| Email Outbox | No model, service, worker or outbox migration currently exists | Not implemented in current working tree. |
| i18n/light-dark | Existing i18next and theme styling | Existing app support present; notification UI strings not integrated because UI is absent. |

## 4. Notification and email review

Notification endpoints in `backend/app/routers/notifications.py` filter by `auth.user.id`; mark-read also checks both notification ID and owner. Admin does not gain implicit access to other users’ private notification rows. Read-all is scoped to the current user. This is code-level evidence, not an executed authorization test.

SecurityAlert mirror helper in `backend/app/services/notifications.py` inserts a notification with PostgreSQL `ON CONFLICT` targeting `(user_id, related_event_id)`. The corresponding unique index is declared in the untracked Notification migration. This requires that migration to be applied before those paths can work. Brute-force cooldown uses a PostgreSQL transaction advisory lock followed by a time-window query; it is not tested against PostgreSQL here.

Recipient email comes from the `User` record and email alerts require `email_verified`. Brute-force helper is the explicit `send_email=True` path found in source. High-risk alert callers use default `send_email=False`, so those alerts do not enqueue email in the current code.

No EmailOutbox model/table/worker exists in the current worktree. Therefore alert, notification and durable email intent are not currently stored as a three-record transaction. There is no `EMAIL_OUTBOX_ENABLED` setting found. Worker restart recovery, retry, lease, and `FOR UPDATE SKIP LOCKED` are not implemented in the current source.

### Reported error

`sqlalchemy.exc.ProgrammingError: relation "email_outbox" does not exist`

Current source has no outbox worker querying that relation, so this specific error is **not reproducible from the current worktree by source inspection**. The likely historical cause is a worker/model version querying the table before its migration was applied, but logs and database were not inspected, so the cause is **NOT VERIFIED**. The Notification table has the same deployment dependency: migration `20261115_01_notifications.sql` is not applied/verified here.

## 5. Frontend

- Login/register forms and User/Admin dashboard headers exist in `frontend/src/App.tsx`.
- User and Admin headers render `HeaderRiskBadge`, language switcher, theme switcher and sign-out control.
- No Notification bell/dropdown component or `/notifications` frontend integration was found.
- Light/Dark and Vietnamese/English foundations exist, but notification-specific states/translations do not.
- Frontend runtime behavior not verified.

## 6. Safe checks

- Python compile: **PASS** — `D:\TTCS\PythonProject\.venv\Scripts\python.exe -m compileall backend/app`.
- Frontend build: **NOT RUN to completion**. First invocation from repo root failed because `package.json` is under `frontend`. Rerun from `frontend` began Vite transform but tool session ended without a completion result; no PASS claim.
- Tests: **NOT RUN** — prior environment check found `pytest` absent from the project virtualenv. No test dependencies installed.
- `git diff --check`: **FAIL** — existing trailing blank line warning noted above.
- Database/migration checks, SMTP, API integration: **NOT RUN** per safety constraints.

## 7. Outstanding issues by severity

### Critical

- **Notification schema not verified/applied.** Notification endpoints and mirror inserts depend on the new table/index. Files: `database/migrations/20261115_01_notifications.sql`, `entities.py`, notification router/service. Apply only after identifying an isolated intended database and reviewing migration.

### High

- **Email Outbox absent.** Durable alert email delivery and restart recovery are not available in current source. Implement model, migration, transaction-aware enqueue, worker lifespan, lease/retry, and PostgreSQL tests.
- **Email delivery is not demonstrated.** SMTP configuration status and provider delivery are unverified. Avoid treating enqueue as send success.
- **No notification frontend.** Bell, popup, polling and localized content remain outstanding.

### Medium

- **No focused notification/outbox tests.** Ownership, IDOR, duplicate insertion, rollback, cooldown and SMTP failure remain unverified.
- **SecurityAlert mirror failures are best-effort.** Service logs and catches mirror exceptions; this can preserve the alert but omit its notification. Consider reconciliation/monitoring.
- **Migration/model schema parity and PostgreSQL locking not exercised.**
- **Frontend build/test result incomplete.** Rerun and capture process completion.

### Low

- `git diff --check` reports trailing blank line in notification router; leave it unless explicitly included in a later code change.
- No Admin monitoring API exists; current notifications remain private to each recipient, which preserves current authorization boundary.

## 8. Plan for tomorrow (one phase at a time)

1. **Stabilize current backend:** confirm worktree and checkpoint, run compile/import with explicitly supplied non-production test settings, inspect notification API contracts and focused tests.
2. **Resolve Notification schema readiness:** review migration/model parity; use only an isolated test database when approved. Do not apply to an unidentified database.
3. **Implement Outbox schema/service:** add model and migration, persist outbox intent in the same transaction as alert/notification, with unique idempotency key.
4. **Implement worker:** lifespan-controlled worker, short `SKIP LOCKED` claim transaction, SMTP outside transaction, lease recovery, bounded retry and graceful shutdown. Decide startup behavior if migrations are missing.
5. **Test Outbox:** rollback/commit, SMTP mock, retry/backoff/exhaustion, lease recovery, and PostgreSQL concurrent claim tests. Clearly separate mock tests from PostgreSQL verification.
6. **Complete alert integration and auth regression:** verify every alert creation point, brute-force cooldown race behavior, Password/Passkey login and risk endpoint ownership.
7. **Frontend Notification Center:** bell/popup, exactly two tabs, i18n, light/dark, authorization-aware polling.
8. **Full regression and handoff:** backend suite, frontend build, migration review and final Git diff; no push/commit unless separately requested.

## 9. Files to open first tomorrow

1. `backend/app/services/notifications.py`
2. `backend/app/routers/account.py` — password failure path and commit.
3. `backend/app/routers/auth.py` — Passkey failure and alert paths.
4. `backend/app/routers/risk.py` — owner authorization.
5. `backend/app/models/entities.py` — Notification and SecurityAlert models.
6. `backend/app/database.py` and `backend/app/main.py` — session/lifecycle.
7. `database/migrations/20261115_01_notifications.sql` and downgrade.
8. `backend/app/config.py` and `backend/.env.example` — inspect locally without printing secret values.
9. `frontend/src/App.tsx`, `frontend/src/i18n.ts`, `frontend/src/styles.css` — later UI phase.

## 10. PowerShell commands to continue

```powershell
Set-Location 'D:\TTCS\PythonProject\fido2-ai-security'
git status --short
git diff --stat
& 'D:\TTCS\PythonProject\.venv\Scripts\python.exe' -m compileall backend/app
Set-Location frontend
npm run build
```

Run tests only after pytest is available in the project virtualenv and test configuration is confirmed not to target a real database.

## 11. Safety record

No source code was edited, no migration was run, no database was contacted or changed, no email was sent, and no Git commit/push was made. Only this requested Markdown report is being added.
