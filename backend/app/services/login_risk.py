"""Shared server-side evidence and Gemini/V4.1 assessment for login routes."""
from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy.orm import Session

from app.models.entities import Device, LoginAttempt, User
from app.services.risk_features import extract_risk_features
from app.services.risk_snapshot import build_login_snapshot
from app.services.gemini_risk_assessor import assess_risk


def assess_login(db: Session, *, user: User, device: Device, attempt: LoginAttempt,
                 now: datetime, authentication_method: str,
                 challenge_duration_seconds: int | None = None, locale: str = "vi") -> dict[str, Any]:
    snapshot = build_login_snapshot(db, user=user, device=device, attempt=attempt, now=now)
    features = extract_risk_features(snapshot, now=now)

    def fallback() -> dict[str, Any]:
        from app.services.login_risk_v2 import evaluate_login_risk_v2
        evaluation, _policy, _integration = evaluate_login_risk_v2(
            db, user=user, device=device, attempt=attempt, now=now,
            authentication_method=authentication_method,
            challenge_duration_seconds=challenge_duration_seconds,
        )
        return evaluation

    result = assess_risk(features, fallback=fallback, locale=locale)
    result["features"] = features
    result["feature_version"] = "risk-features-v1"
    if result.get("decision_source") == "LLM_FALLBACK":
        result["engine"] = "V4.1 FALLBACK"
        fallback_assessment = result.get("fallback_assessment") or {}
        result["reasons"] = [
            {"signal": str(factor.get("rule_id", "V4_RULE")),
             "effect": "increases_risk",
             "explanation": str(factor.get("description") or factor.get("reason") or factor.get("rule_id") or "V4.1 fallback rule")[:500]}
            for factor in fallback_assessment.get("factors", []) if isinstance(factor, dict)
        ][:10]
    else:
        result["engine"] = "GEMINI RISK ASSESSMENT"
    return result


def user_explanation(result: dict[str, Any], locale: str = "vi") -> str:
    score = result.get("risk_score")
    decision = result.get("decision")
    reasons = result.get("reasons") or []
    missing = result.get("missing_data") or []
    if locale.startswith("vi"):
        decision_text = {"ALLOW": "Cho phép đăng nhập", "STEP_UP": "Cần xác minh Passkey bổ sung", "BLOCK": "Từ chối đăng nhập"}.get(decision, "Không thể xác định")
        lines = [f"Đánh giá rủi ro bằng Gemini: {decision_text}.", f"Chỉ số tham khảo: {score}/100 (không phải xác suất và không chứng minh nguyên nhân)."]
        for item in reasons:
            lines.append(f"{item.get('signal')}: {item.get('explanation')}")
        if missing:
            lines.append("Thiếu dữ liệu: " + ", ".join(str(item) for item in missing) + ". Thiếu dữ liệu không đồng nghĩa an toàn hay nguy hiểm.")
        if result.get("decision_source") == "LLM_FALLBACK":
            lines.append(f"Gemini không khả dụng; quyết định dùng bộ luật V4.1 dự phòng ({result.get('fallback_reason')}).")
        return "\n".join(lines)
    decision_text = {"ALLOW": "Login allowed", "STEP_UP": "Additional Passkey verification required", "BLOCK": "Login denied"}.get(decision, "Undetermined")
    lines = [f"Gemini risk assessment: {decision_text}.", f"Indicative score: {score}/100 (not a probability and not proof of cause)."]
    lines.extend(f"{item.get('signal')}: {item.get('explanation')}" for item in reasons)
    if missing:
        lines.append("Missing data: " + ", ".join(str(item) for item in missing) + ". Missing data is neither safe nor dangerous by itself.")
    if result.get("decision_source") == "LLM_FALLBACK":
        lines.append(f"Gemini was unavailable; the V4.1 fallback decided ({result.get('fallback_reason')}).")
    return "\n".join(lines)
