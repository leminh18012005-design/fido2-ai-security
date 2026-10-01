# Demo scenarios

The mock risk engine exposes LOW, MEDIUM and HIGH outcomes, clearly labeled `DEMO / MOCK AI`.

1. Register a user in the frontend and complete the browser authenticator prompt. The credential row stores only the public key.
2. Sign in with the registered username and passkey. Choose Automatic or LOW. The mock returns LOW / ALLOW, then creates a session.
3. Sign out, sign in again with the passkey and select MEDIUM. The mock returns STEP_UP; the UI shows the demo OTP. Enter it to create the session.
4. Sign out, sign in with the passkey and select HIGH. The mock blocks the attempt and records a security alert and audit entry without creating a session for that attempt.
5. Open `/tester/simulation` to record additional simulated contexts. These simulation-only records never create sessions.

The login scenario override is available only with `MOCK_AI_ENABLED=true`. Override login attempts are marked `is_simulated=true`. The browser passkey prompts require the database schema to be imported and a database-backed account to have been created first.
