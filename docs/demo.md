# Demo scenarios

The mock risk engine exposes LOW, MEDIUM and HIGH outcomes, clearly labeled `DEMO / MOCK AI`.

1. Register a user in the frontend and complete the browser authenticator prompt. The credential row stores only the public key.
2. Sign in with the registered username and passkey. Choose Automatic or LOW. The mock returns LOW / ALLOW, then creates a session.
3. Sign out, sign in again with the passkey and select MEDIUM. The mock returns STEP_UP; the UI shows the demo OTP. Enter it to create the session.
4. Sign out, sign in with the passkey and select HIGH. The mock blocks the attempt and records a security alert and audit entry without creating a session for that attempt.
5. Open `/tester/simulation` to record additional simulated contexts. These simulation-only records never create sessions.

The login scenario override is available only with `MOCK_AI_ENABLED=true`. Override login attempts are marked `is_simulated=true`. The browser passkey prompts require the database schema to be imported and a database-backed account to have been created first.

## Gemini risk analysis

Mock mode remains enabled by default. To enable Gemini for verified login risk analysis, set `MOCK_AI_ENABLED=false`, `GEMINI_API_KEY`, and optionally `GEMINI_MODEL` in `backend/.env`, then restart the backend. Keep the key server-side; never place it in frontend environment variables or commit it.

The backend sends Gemini only minimized signals: whether the device is known, failed login count in the last ten minutes, UTC login hour, and Passkey challenge duration. It does not send username, email, raw IP, user-agent, credential ID, token, or Passkey material. Google receives those minimized signals for analysis. Failed Passkey signatures and unknown credentials are recorded as failed attempts; repeated failures create a brute-force alert.

Gemini returns a risk score and warning text; the backend uses the active risk policy thresholds to choose ALLOW, STEP_UP, or BLOCK. HIGH creates a critical alert and blocks login. MEDIUM creates a warning and pauses login pending administrator review; the admin can approve the device in the dashboard, after which the user must retry Passkey login. LOW allows login. A long challenge duration is a weak signal and must not alone be treated as proof of fraud. If Gemini is unavailable or returns invalid data, the backend fails closed with `503 RISK_EVALUATION_UNAVAILABLE` and does not create a session. Mock tester simulations are disabled when Gemini mode is enabled.
