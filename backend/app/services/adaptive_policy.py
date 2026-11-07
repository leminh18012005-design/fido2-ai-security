from dataclasses import dataclass


@dataclass(frozen=True)
class AdaptiveDecision:
    action: str
    revoke_device_sessions: bool
    triggers: tuple[str, ...]


def decide_adaptive_response(
    *,
    trust_score: int,
    login_risk_score: float,
    current_action: str,
    min_device_trust_score: int,
    low_trust_action: str,
    high_login_risk_threshold: float,
    high_risk_action: str,
) -> AdaptiveDecision:
    """Backend policy is authoritative; Gemini contributes a risk score only."""
    triggers: list[str] = []
    actions: list[str] = []
    if login_risk_score >= high_login_risk_threshold:
        triggers.append("high_login_risk")
        actions.append(high_risk_action)
    if trust_score < min_device_trust_score:
        triggers.append("low_device_trust")
        actions.append(low_trust_action)

    if not actions:
        return AdaptiveDecision(current_action, False, ())
    revoke = "revoke_sessions" in actions
    high_risk_override = "high_login_risk" in triggers and high_risk_action in {"step_up", "revoke_sessions"}
    if "block" in actions or (current_action == "BLOCK" and not high_risk_override) or revoke:
        action = "BLOCK"
    elif "step_up" in actions or current_action == "STEP_UP":
        action = "STEP_UP"
    else:
        action = current_action
    return AdaptiveDecision(action, revoke, tuple(triggers))
