# Risk Engine V4 demo

Passkey and password login use Gemini as the primary V4.1 scorer after authentication succeeds. The WebAuthn Security Gate rejects invalid signatures, expired/replayed challenges, or unavailable credentials before scoring. OBSERVE is the default: score bands are recommendations, while Security Gate failures, locked accounts, and the combination of a confirmed blacklisted IP plus a new location remain hard blocks.

1. Configure the backend environment, including `GEMINI_API_KEY`, and start FastAPI and the Vite frontend.
2. Register a user and Passkey, or use an existing account.
3. Sign in. Gemini evaluates the observed evidence and returns its rule selections, group scores, total, recommendation, and rationale. The backend validates the result against the fixed policy before saving it.
4. Review the Gemini score, group totals, triggered rule IDs, evidence coverage, recommendation, actual outcome, and scoring rationale in Security Center and the login result. The admin policy page shows the fixed weights and OBSERVE mode.

If Gemini is unavailable or its scoring response is invalid, login is blocked and no fallback score is generated. The UI shows that scoring failed.

## V4.1 scoring rules

| Group | Maximum | Rules |
| --- | ---: | --- |
| A · Device | 20 | Bot +10; new device +15; unfamiliar browser/OS +8 |
| B · Network/IP | 25 | Blacklist +25; Tor +20; VPN/datacenter +12; high failed-IP velocity +20; multiple distinct accounts per IP +20; new IP +5 |
| C · Location | 15 | New location +15; known/unknown/unavailable +0 |
| D · Behavior | 25 | Multiple accounts with recent failures per IP +20; at least 3 failures +12; 3 successful Passkey logins in 10 minutes +6; unusual hour +4 |
| E · Account | 15 | Credential-leak reference signal +10; recent recovery +6 |

Gemini selects supported rules and scores the observed evidence. The backend validates that rules are evidenced, group totals match fixed weights and caps, and the action matches the score band. Bands 0–29 ALLOW, 30–64 STEP_UP, and 65–100 BLOCK are recommendations in OBSERVE mode; the actual result is ALLOW unless a hard block applies. Security Gate failures, locked accounts, and a confirmed blacklisted IP combined with a new location are hard blocks. Multi-account signals are split between network fan-out and accounts with recent failures, so they cannot double-count the same IP activity.

Signals that need external sources remain unknown until configured. In particular, IP blacklist/Tor/VPN evidence needs a network intelligence provider, and the credential-leak rule has no provider in this repository. GeoIP needs a valid local MMDB file configured through `GEOIP_MMDB_PATH`.
