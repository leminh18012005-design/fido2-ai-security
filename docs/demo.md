# Risk Engine V4 demo

Passkey and password login use the same backend Risk Engine V4 after authentication succeeds. The existing WebAuthn Security Gate remains unchanged and can reject invalid signatures, expired/replayed challenges, or unavailable accounts before scoring.

1. Configure the backend environment and start FastAPI and the Vite frontend.
2. Register a user and Passkey, or use an existing account.
3. Sign in. The backend scores deterministic evidence, saves the score and decision, then queues an optional Gemini explanation as a background task.
4. Review the score, category totals, triggered rule IDs, evidence coverage, and decision. User screens do not expose Gemini reasoning; administrators can view it after the background task finishes.
5. In the admin policy page, review the fixed V4 weights, category caps, and thresholds. Policy changes are audited. `OBSERVE` remains the default and valid non-hard-block logins continue to be allowed.

## V4 scoring rules

| Group | Maximum | Rules |
| --- | ---: | --- |
| A · Device | 20 | Bot +10; new device +15; unfamiliar browser/OS +8 |
| B · Network/IP | 25 | Blacklist +25; Tor +20; VPN/datacenter +12; new IP +5 |
| C · Location | 15 | New location +15; known/unknown/unavailable +0 |
| D · Behavior | 25 | Multiple accounts per IP +20; at least 3 failures +12; unusual frequency +6; unusual hour +4 |
| E · Account | 10 | Credential-leak reference signal +10; recent recovery +6 |

Each group is clamped to its maximum. The total is their direct sum, at most 95: 0–29 ALLOW, 30–64 STEP_UP, and 65–95 BLOCK as the recommendation. In `OBSERVE`, the recommendation is recorded while a valid login is allowed; hard rules still block. The hard rules are a locked account and a blacklisted IP combined with a new location.

Gemini is optional and asynchronous. It receives only normalized signals selected by the backend, contributes zero points, and cannot change the saved score or decision. Its result is available only in administrator views. If the key/provider is unavailable, scoring and login continue without waiting for Gemini.

Signals that need external sources remain unknown until configured. In particular, IP blacklist/Tor/VPN evidence needs a network intelligence provider, and the credential-leak rule has no provider in this repository. GeoIP needs a valid local MMDB file configured through `GEOIP_MMDB_PATH`.
