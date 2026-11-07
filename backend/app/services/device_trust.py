from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models.entities import Credential, Device, DeviceTrustScore, LoginAttempt


def calculate_device_trust(db: Session, device: Device, now: datetime | None = None) -> dict[str, object]:
    """Explainable 0-100 heuristic. Missing evidence is neutral and lowers confidence."""
    now = now or datetime.now(timezone.utc)
    successes = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.user_id == device.user_id, LoginAttempt.device_id == device.id,
        LoginAttempt.status == "success", LoginAttempt.is_simulated.is_(False),
    )) or 0
    failures = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.user_id == device.user_id, LoginAttempt.device_id == device.id,
        LoginAttempt.status == "failed", LoginAttempt.is_simulated.is_(False),
    )) or 0
    active_credentials = db.scalar(select(func.count()).select_from(Credential).where(
        Credential.user_id == device.user_id, Credential.registered_device_id == device.id,
        Credential.status == "active",
    )) or 0
    age_days = max(0, (now - device.first_seen_at).days)
    # Weighted evidence: successful history 35%, active credential 25%, age 20%,
    # failure ratio 20%. Trusted labels are deliberately excluded from the score.
    success_value = min(successes / 5, 1) if successes else 0.5
    credential_value = 1.0 if active_credentials else 0.5
    age_value = min(age_days / 30, 1) if age_days else 0.5
    failure_value = max(0.0, 1 - failures / max(successes + failures, 1)) if successes + failures else 0.5
    values = [success_value, credential_value, age_value, failure_value]
    weights = [35, 25, 20, 20]
    score = round(sum(v * w for v, w in zip(values, weights)))
    if not successes and not failures and not active_credentials and age_days == 0:
        score = 50
    factors = {
        "successful_logins": {"weight": 35, "value": round(success_value, 3), "observed": successes, "explanation": "Repeated successful logins increase confidence; no history is neutral."},
        "active_passkeys": {"weight": 25, "value": round(credential_value, 3), "observed": active_credentials, "explanation": "An active passkey registered to this device provides evidence; missing data is neutral."},
        "device_age": {"weight": 20, "value": round(age_value, 3), "observed_days": age_days, "explanation": "A longer observed history adds confidence; new devices are neutral."},
        "failure_history": {"weight": 20, "value": round(failure_value, 3), "observed": failures, "explanation": "Failed attempts lower confidence relative to successful attempts."},
        "trusted_label": {"weight": 0, "value": None, "observed": device.is_trusted, "explanation": "Manual trust labels do not increase the score."},
    }
    confidence = round(min(1.0, 0.2 + min(successes, 5) * 0.1 + min(failures, 5) * 0.05 + (0.2 if active_credentials else 0) + min(age_days, 30) / 150), 3)
    level = "high" if score >= 80 else "moderate" if score >= 60 else "low" if score >= 40 else "critical"
    return {"score": score, "level": level, "confidence": confidence, "factors": factors}


def record_device_trust(db: Session, device: Device, now: datetime | None = None) -> dict[str, object]:
    result = calculate_device_trust(db, device, now)
    db.add(DeviceTrustScore(
        id=uuid4(), user_id=device.user_id, device_id=device.id,
        score=result["score"], level=result["level"], confidence=result["confidence"], factors=result["factors"],
    ))
    return result
