# Risk Engine V4 rollout

Gemini is the primary V4.1 login-risk scorer: it selects supported rules and returns the score, group totals, recommendation, and rationale from server-observed evidence. The backend validates model output against fixed rule points, group caps, and score bands; it does not calculate a fallback score. `AUTHENTICATION` has a zero-point cap; WebAuthn signature, challenge, credential, and account-status failures are enforced by the independent Security Gate.

## Default scoring policy

| Category | Cap |
| --- | ---: |
| Security Gate / Authentication | 0 |
| Device | 20 |
| Network & IP | 25 |
| Location | 15 |
| Behavior | 25 |
| Account | 15 |

The V4.1 thresholds are 0–29 ALLOW, 30–64 STEP_UP, and 65–100 BLOCK. OBSERVE is the default: the band action is a recommendation, while actual login outcome remains ALLOW unless a separate hard block applies.

The five scored category caps are DEVICE 20, NETWORK 25, LOCATION 15, BEHAVIOR 25, and ACCOUNT 15, for a maximum of 100. Gemini evaluates the server-observed evidence using the fixed V4.1 rule catalog and returns the selected rules, group scores, total, action band, and explanation. The server validates the output against rule evidence, points, group caps, and thresholds, but does not replace the Gemini score with a deterministic score. Security Gate adds no points. If Gemini is unavailable or returns invalid output, no fallback score is used and login is blocked; the UI reports that scoring failed.

V4.1 weights are fixed in `backend/app/risk_constants.py`: DEVICE bot +10, new device +15, unfamiliar browser/OS +8; NETWORK blacklist +25, Tor +20, VPN/datacenter +12, new IP +5, high failed-login velocity from one IP +20, and multi-account IP signals +20; LOCATION new +15; BEHAVIOR multiple-account failures from one IP +20, at least three failed attempts +12, unusual frequency +6, unusual hour +4; ACCOUNT credential-leak reference signal +10 and recent recovery +6. Each group is clamped before summing. Network and behavior multi-account signals are mutually exclusive to prevent double counting. Locked accounts and the combination of a confirmed blacklisted IP plus a new location are hard blocks; the blacklist rule also retains its +25 points. The older `SESSION` response group remains for compatibility with a zero-point cap and is excluded from the five scored groups.

Signals are evidence-driven. Bot evidence uses automation markers in the User-Agent; browser/OS novelty compares against saved successful-login history; multi-account IP fan-out uses distinct account IDs in the configured velocity window; recent recovery is read from a `recovery_code_used` audit event in the prior 24 hours. Network blacklist/Tor/VPN/datacenter signals require a configured provider to return those boolean fields at sufficient confidence. No credential-leak provider is present in this repository, so that rule remains unknown and scores zero unless a future trusted source supplies evidence.

Legacy `risk-v2.*` policy JSON is adapted to V4 in memory when read. The application does not write that adapted policy to the live database. Saving it in the admin UI creates a versioned policy-history record through the existing API. No schema change or database migration is required.

## Evidence providers

- Device recognition is an account-scoped User-Agent fingerprint, meaning “known browser” rather than physical device identity. A new device scores +15; unfamiliar browser/OS scores +8; bot markers score +10. The group is capped at 20. This heuristic does not attest hardware and remains a limitation.
- Client IP is normalized for IPv4/IPv6. Forwarded IP headers are accepted only when the connecting peer belongs to `TRUSTED_PROXY_CIDRS`.
- GeoIP is optional and backend-only. Set `GEOIP_MMDB_PATH` to a local MaxMind-compatible MMDB database. Location is binary: a matching trusted normalized location scores 0; a different resolved location scores 15. First resolvable login scores 0 and can create the initial baseline only after accepted Passkey authentication. Unknown, unavailable, and error evidence score 0 while reducing evidence coverage. No country/city change, GPS, distance, or impossible-travel score is calculated. Raw coordinates are discarded; only a one-way hash of a coarse location cell and a display label are retained.
- A new location is never trusted simply because an assessment was created. It becomes trusted only after successful Passkey authentication, a passed Security Gate, and an accepted policy decision; when STEP-UP is required, that Passkey step-up must complete. Failed, blocked, and password-only logins do not update the trusted-location baseline.
- The admin security-policy page reports MMDB file/provider status and recent location evidence. Until a valid MMDB file is installed and lookup tested, location evidence is unavailable and no GeoIP function should be claimed as operational.
- Network intelligence is optional. `NETWORK_INTEL_URL` and `NETWORK_INTEL_API_KEY` must both be set. The backend sends a POST JSON body `{ "ip": "<public-ip>" }` with a Bearer token and accepts optional `vpn_or_proxy`, `tor_exit`, `datacenter`, and `ip_blacklisted` booleans plus provider metadata such as `asn`, `reputation`, `threat_confirmed`, and `confidence` (0..1). Provider confidence must meet `NETWORK_INTEL_MIN_CONFIDENCE` before the result can score. Response size is capped at 4 KiB and timeout is capped at five seconds. No provider is called for a private/non-global address.
- Failed-login count is derived from recorded attempts; at least three in the configured window adds +12. Three or more successful Passkey logins in a rolling 10-minute window, including the current verified login, provide evidence for Gemini's unusual-frequency rule (+6). Authentication rate limiting remains a separate control.
- A personal UTC-hour baseline uses at least 20 successful, non-simulated, accepted Passkey assessments from the prior 60 days. The most frequent hours covering 90% of these samples form the normal window; an outside hour adds +4. Under-sampled history does not score. This is a first conservative baseline, not a trained behavioral model.
- Session context is retained only for compatibility and is not one of the five scored V4 groups.
- Gemini receives only normalized server-observed evidence, without raw IP addresses or credentials, before the assessment is saved. Its score is the primary score; server-side validation rejects unsupported rules, incorrect group totals, or actions inconsistent with the fixed bands. The signed-in user can see the Gemini score, group totals, triggered rules, recommendation, actual outcome, evidence coverage, and scoring rationale in Security Center. Provider failure does not fall back to a server score.
- Network provider results are cached for 60 seconds (bounded to 512 entries), retried once on transient failures, and limited by a process-local token bucket (burst 10, refill 5 requests/second). Endpoint validation requires HTTPS and rejects obvious local/private literal targets. DNS rebinding and redirects are not explicitly pinned/filtered, so configure only a trusted provider endpoint; this adapter is not a general-purpose URL fetcher.
- On successful STEP-UP, the stored assessment is updated to actual `ALLOW`; a failed/expired STEP-UP records actual `BLOCK` and an audit event. Recommended action remains separately visible.

## Environment and rollout

Copy the relevant names from `backend/.env.example` into the backend environment as needed. Do not put provider tokens in frontend variables or commit them. `GEMINI_API_KEY` is required for primary scoring. If Gemini is unavailable or returns invalid scoring output, login is blocked without a fallback score. Security Gate remains active independently.

No database DDL is included or executed. Existing session tables and `RiskAssessment` JSONB contain the data needed for these signals and actual-action updates.

Configure `GEOIP_MMDB_PATH` with an absolute path to a MaxMind-compatible City MMDB file that provides a location centroid. A country-only database can identify a country label but cannot produce binary location evidence and is therefore treated as UNKNOWN with 0 points. The backend requires the `geoip2` dependency (`pip install -r backend/requirements.txt`). Restart the API after setting the path. The database remains local to the backend; lookups do not call an external GeoIP service. Confirm operation by checking the admin Location section and testing a public IPv4 and IPv6 address. Private IPs intentionally show unavailable, and unknown/unavailable evidence is not treated as safe.
