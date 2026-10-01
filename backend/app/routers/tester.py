from datetime import datetime, timezone
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.entities import AIModel, AuditLog, Device, LoginAttempt, RiskAssessment, RiskPolicy, SecurityAlert, User
from app.schemas.tester import SimulationRequest, SimulationResponse
from app.services.risk_engine import get_risk_engine
from app.utils.request import client_ip

router = APIRouter(prefix="/tester", tags=["tester"])


@router.post("/simulate", response_model=SimulationResponse, summary="Simulate LOW, MEDIUM or HIGH risk")
def simulate_login(payload: SimulationRequest, request: Request, db: Session = Depends(get_db)) -> SimulationResponse:
    if not get_settings().mock_ai_enabled:
        raise HTTPException(status_code=404, detail="Demo simulation is disabled")
    user = db.scalar(select(User).where(User.username == payload.username))
    if user is None:
        raise HTTPException(status_code=404, detail="Demo user was not found; run the seed script first")
    if payload.device_id is not None and db.scalar(select(Device.id).where(Device.id == payload.device_id, Device.user_id == user.id)) is None:
        raise HTTPException(status_code=404, detail="Device was not found for this user")

    scenario_ip = {
        "LOW": "127.0.0.1",
        "MEDIUM": "192.168.1.20",
        "HIGH": "203.0.113.77",
    }.get(payload.scenario)
    ip_address = str(payload.ip_address) if payload.scenario == "CUSTOM" else scenario_ip
    if payload.scenario == "CUSTOM" and ip_address is None:
        raise HTTPException(status_code=422, detail="Custom scenario requires an IP address")
    now = payload.login_time or datetime.now(timezone.utc)
    attempt = LoginAttempt(
        id=uuid4(),
        user_id=user.id,
        username_input=user.username,
        method="passkey",
        status="pending",
        device_id=payload.device_id,
        ip_address=ip_address or client_ip(request),
        user_agent=payload.user_agent,
        country_code=payload.country_code,
        city=payload.city,
        latitude=payload.latitude,
        longitude=payload.longitude,
        is_simulated=True,
    )
    db.add(attempt)
    db.flush()

    context: dict[str, object] = {
        "user_id": str(user.id),
        "credential_id": None,
        "device_id": str(payload.device_id) if payload.device_id else None,
        "ip_address": attempt.ip_address,
        "user_agent": attempt.user_agent,
        "location": payload.location or payload.city,
        "country_code": payload.country_code,
        "city": payload.city,
        "latitude": float(payload.latitude) if payload.latitude is not None else None,
        "longitude": float(payload.longitude) if payload.longitude is not None else None,
        "known_device": payload.known_device,
        "previous_country": payload.previous_country,
        "previous_latitude": float(payload.previous_latitude) if payload.previous_latitude is not None else None,
        "previous_longitude": float(payload.previous_longitude) if payload.previous_longitude is not None else None,
        "login_time": now.isoformat(),
        "is_simulated": True,
    }
    result = get_risk_engine(mock_enabled=True).evaluate(context)
    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    active_policy_id = db.scalar(select(RiskPolicy.id).where(RiskPolicy.is_active.is_(True)).limit(1))
    attempt.status = {"ALLOW": "success", "STEP_UP": "step_up_required", "BLOCK": "blocked"}[result.action]
    attempt.completed_at = now
    assessment = RiskAssessment(
        id=uuid4(),
        login_attempt_id=attempt.id,
        model_id=active_model_id,
        policy_id=active_policy_id,
        risk_score=result.score,
        risk_level=result.level.lower(),
        decision={"ALLOW": "allow", "STEP_UP": "step_up", "BLOCK": "deny"}[result.action],
        features=context,
        explanation={"summary": result.explanation, "engine": "MOCK AI"},
    )
    db.add(assessment)
    if result.action == "BLOCK":
        db.add(
            SecurityAlert(
                id=uuid4(),
                user_id=user.id,
                risk_assessment_id=assessment.id,
                type="high_risk_login",
                severity="critical",
                message="A high-risk tester simulation was blocked.",
            )
        )
    db.add(
        AuditLog(
            actor_id=user.id,
            action="tester_risk_simulated",
            entity_type="login_attempt",
            entity_id=str(attempt.id),
            ip_address=client_ip(request),
            details={"scenario": payload.scenario},
        )
    )
    db.commit()
    return SimulationResponse(
        login_attempt_id=str(attempt.id),
        risk_score=result.score,
        risk_level=result.level,  # type: ignore[arg-type]
        action=result.action,  # type: ignore[arg-type]
        explanation=result.explanation,
    )
