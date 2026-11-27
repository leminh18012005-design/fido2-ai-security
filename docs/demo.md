# Demo scenarios

Verified Passkey and password logins use the server-side Risk Engine V2. The tester simulation at `/tester/simulation` remains for exercising mock scenarios; simulated records never create sessions and are not used as real telemetry.

1. For a new, empty database, load `database/fidofinal.sql` once; then configure backend environment variables and start FastAPI and the Vite frontend.
2. Register a user and a Passkey. The credential record stores the public key; private key material stays with the authenticator.
3. Sign in with Passkey or password. The backend computes rule points, optionally requests Gemini anomaly points, persists a breakdown, and then applies the risk policy.
4. Inspect the resulting score, category totals, Rule IDs, AI status, config version, and decision in the login risk panel and login history.
5. As an administrator, open security policies to edit V2 thresholds, caps, rules, and AI settings. Each save creates policy history and an audit event.

## Risk Engine V2: deterministic rules + Gemini anomaly points

Set `GEMINI_API_KEY` and optionally `GEMINI_MODEL` in `backend/.env` to enable Gemini anomaly analysis. Keep the key server-side; never place it in frontend environment variables or commit it. If the key is missing, Risk Engine V2 still evaluates deterministic rules.

The backend sends Gemini only minimized signals: whether the device is known, failed login count in the configured window, UTC login hour, challenge duration when available, whether an IP was previously seen, and IP failure-velocity status. It does not send username, email, raw IP, user-agent, credential ID, token, or Passkey material. Google receives those minimized signals for anomaly analysis. Failed Passkey signatures and unknown credentials are recorded as failed attempts and hard-blocked; repeated failures are rate limited.

Gemini returns NORMAL/LOW/MEDIUM/HIGH, a bounded 0–5 contribution, confidence, signal names, and a short explanation; it has no per-signal weights and cannot decide login. The backend deterministically scores rule categories (caps 20/20/20/15/15/5, total 95) and adds the AI contribution (cap 5), then applies policy: 0–19 ALLOW, 20–39 MONITOR and allow with audit, 40–69 STEP_UP, 70–100 BLOCK. A verified hard-block signal always blocks. If Gemini is unavailable or returns invalid/low-confidence output, its points are zero and deterministic evaluation continues. VPN, reputation, location and other unavailable telemetry stay UNKNOWN instead of being guessed.
