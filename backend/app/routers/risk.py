from datetime import datetime, timezone
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.entities import AIModel, LoginAttempt, RiskAssessment, RiskPolicy
from app.schemas.risk import RiskEvaluationRequest, RiskEvaluationResponse
from app.services.risk_engine import get_risk_engine

router = APIRouter(prefix="/risk", tags=["risk"])

ACTION_TO_DB = {"ALLOW": "allow", "STEP_UP": "step_up", "BLOCK": "deny"}
ACTION_TO_ATTEMPT_STATUS = {
    "ALLOW": "success",
    "STEP_UP": "step_up_required",
    "BLOCK": "blocked",
}


@router.post(
    "/evaluate",
    response_model=RiskEvaluationResponse,
    summary="Evaluate a verified login attempt",
    description="Evaluates an existing login attempt. This endpoint never creates a session.",
)
def evaluate_risk(payload: RiskEvaluationRequest, db: Session = Depends(get_db)) -> RiskEvaluationResponse:
    attempt = db.get(LoginAttempt, payload.login_attempt_id)
    if attempt is None or attempt.user_id != payload.user_id:
        raise HTTPException(status_code=404, detail="Login attempt was not found for this user")
    if attempt.completed_at is not None:
        raise HTTPException(status_code=409, detail="Login attempt has already been evaluated")

    settings = get_settings()
    context: dict[str, object] = {
        "user_id": str(payload.user_id),
        "credential_id": payload.credential_id,
        "device_id": str(payload.device_id) if payload.device_id else None,
        "ip_address": str(payload.ip_address),
        "user_agent": payload.user_agent,
        "location": payload.location,
        "login_time": payload.login_time.isoformat(),
    }
    result = get_risk_engine(settings.mock_ai_enabled).evaluate(context)
    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    active_policy_id = db.scalar(select(RiskPolicy.id).where(RiskPolicy.is_active.is_(True)).limit(1))

    attempt.status = ACTION_TO_ATTEMPT_STATUS[result.action]
    attempt.completed_at = datetime.now(timezone.utc)
    db.add(
        RiskAssessment(
            id=uuid4(),
            login_attempt_id=attempt.id,
            model_id=active_model_id,
            policy_id=active_policy_id,
            risk_score=result.score,
            risk_level=result.level.lower(),
            decision=ACTION_TO_DB[result.action],
            features=context,
            explanation={"summary": result.explanation, "engine": "MOCK AI"},
        )
    )
    db.commit()

    return RiskEvaluationResponse(
        risk_score=result.score,
        risk_level=result.level,  # type: ignore[arg-type]
        action=result.action,  # type: ignore[arg-type]
        explanation=result.explanation,
    )
