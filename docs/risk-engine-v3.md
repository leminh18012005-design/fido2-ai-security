# Risk Engine V3 rollout

Risk Engine V3 is a deterministic, evidence-based login scorer. `AUTHENTICATION` has a zero-point cap; WebAuthn signature, challenge, credential, and account-status failures are enforced by the independent Security Gate.

## Default scoring policy

| Category | Cap |
| --- | ---: |
| Authentication / Security Gate | 0 |
| Device Trust | 20 |
| Network & IP | 25 |
| Location | 15 |
| Behavior | 20 |
| Session Context | 15 |
| Gemini advisory | 5 reserved; currently contributes 0 |

The rule thresholds default to 0–19 ALLOW, 20–39 MONITOR, 40–79 STEP_UP, and 80–95 BLOCK only when at least two independent high-confidence evidence groups support the decision. In `OBSERVE` mode, the backend records the recommended action but executes ALLOW for non-Security-Gate cases. `MONITOR` is always a successful login plus audit. `ENFORCE` applies STEP_UP/BLOCK decisions.

The final score is the direct sum of awarded deterministic rule points after category caps. The maximum is 95 points because Security Gate is 0 and Gemini is advisory-only. The API returns the actual score and `score_max: 95`; it does not rescale scores.

Legacy `risk-v2.*` policy JSON is adapted to V3 in memory when read. The application does not write that adapted policy to the live database. Saving it in the admin UI creates a versioned policy-history record through the existing API. No schema change or database migration is required.

## Evidence providers

- Device recognition is an account-scoped User-Agent fingerprint, meaning “known browser” rather than physical device identity. A version-only User-Agent change on the same detected browser/OS family scores the minor-change rule (+5) instead of also scoring a new browser (+10). This heuristic does not attest hardware and remains a limitation.
- Client IP is normalized for IPv4/IPv6. Forwarded IP headers are accepted only when the connecting peer belongs to `TRUSTED_PROXY_CIDRS`.
- GeoIP is optional and backend-only. Set `GEOIP_MMDB_PATH` to a local MaxMind-compatible MMDB database. Location is binary: a matching trusted normalized location scores 0; a different resolved location scores 15. First resolvable login scores 0 and can create the initial baseline only after accepted Passkey authentication. Unknown, unavailable, and error evidence score 0 while reducing evidence coverage. No country/city change, GPS, distance, or impossible-travel score is calculated. Raw coordinates are discarded; only a one-way hash of a coarse location cell and a display label are retained.
- A new location is never trusted simply because OBSERVE allowed the login. It becomes trusted only after successful Passkey authentication, a passed Security Gate, and an accepted policy decision; when STEP-UP is required, that Passkey step-up must complete. Failed, blocked, password-only, and suspicious OBSERVE logins do not update the trusted-location baseline.
- The admin security-policy page reports MMDB file/provider status and recent location evidence. Until a valid MMDB file is installed and lookup tested, location evidence is unavailable and no GeoIP function should be claimed as operational.
- Network reputation is optional. `NETWORK_INTEL_URL` and `NETWORK_INTEL_API_KEY` must both be set. The backend sends a POST JSON body `{ "ip": "<public-ip>" }` with a Bearer token and accepts a bounded JSON response containing optional `vpn_or_proxy` (boolean), `asn` (integer), `reputation` (`good|neutral|bad|malicious`), `threat_confirmed` (boolean), and `confidence` (0..1). Provider confidence must meet `NETWORK_INTEL_MIN_CONFIDENCE` before the result can score. Response size is capped at 4 KiB and timeout is capped at five seconds. No provider is called for a private/non-global address.
- Failure count is derived from recorded login attempts. A burst of three or more successful logins in the prior 10 minutes also emits a +5 behavior rule; authentication rate limiting remains a separate control.
- A personal UTC-hour baseline uses at least 20 successful, non-simulated, accepted Passkey assessments from the prior 60 days. The most frequent hours covering 90% of these samples form the normal window; an outside hour adds +5. Under-sampled history does not score. This is a first conservative baseline, not a trained behavioral model.
- Session context currently counts the account's active, unexpired, unrevoked sessions; more than five adds +5. Missing/error queries do not score. Session age, rotation, and reuse are not currently evaluated.
- Gemini receives normalized signals and returns `anomaly_detected`, `severity`, `explanation`, `supporting_evidence_ids`, `confidence`, and `recommendation`. Only IDs supplied with the request are accepted. It contributes exactly 0 points and cannot change the action.
- Network provider results are cached for 60 seconds (bounded to 512 entries), retried once on transient failures, and limited by a process-local token bucket (burst 10, refill 5 requests/second). Endpoint validation requires HTTPS and rejects obvious local/private literal targets. DNS rebinding and redirects are not explicitly pinned/filtered, so configure only a trusted provider endpoint; this adapter is not a general-purpose URL fetcher.
- On successful STEP-UP, the stored assessment is updated to actual `ALLOW`; a failed/expired STEP-UP records actual `BLOCK` and an audit event. Recommended action remains separately visible.

## Environment and rollout

Copy the optional names from `backend/.env.example` into the backend environment as needed. Do not put provider tokens in frontend variables or commit them. Keep the admin policy `engine_mode` in `OBSERVE` while reviewing category coverage and recommendation outcomes; change to `ENFORCE` only via the admin policy after review. Security Gate remains active in either mode.

No database DDL is included or executed. Existing session tables and `RiskAssessment` JSONB contain the data needed for these signals and actual-action updates.

Configure `GEOIP_MMDB_PATH` with an absolute path to a MaxMind-compatible City MMDB file that provides a location centroid. A country-only database can identify a country label but cannot produce binary location evidence and is therefore treated as UNKNOWN with 0 points. The backend requires the `geoip2` dependency (`pip install -r backend/requirements.txt`). Restart the API after setting the path. The database remains local to the backend; lookups do not call an external GeoIP service. Confirm operation by checking the admin Location section and testing a public IPv4 and IPv6 address. Private IPs intentionally show unavailable, and unknown/unavailable evidence is not treated as safe.
