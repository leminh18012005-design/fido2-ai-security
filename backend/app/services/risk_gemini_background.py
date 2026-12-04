"""Persist advisory Gemini analysis after a login risk snapshot is committed."""

from __future__ import annotations

import logging
from typing import Any
from uuid import UUID

from fastapi import BackgroundTasks
from app.config import get_settings
from app.database import SessionLocal
from app.models.entities import RiskAssessment
from app.services.gemini_anomaly import GeminiAnomalyAnalyst, GeminiAnomalyError

logger = logging.getLogger(__name__)


def schedule_gemini_analysis(
    background_tasks: BackgroundTasks, assessment_id: UUID, task: dict[str, Any] | None
) -> None:
    if not task or task.get("enabled") is not True:
        return
    background_tasks.add_task(
        analyze_assessment_in_background,
        assessment_id,
        dict(task.get("signals") or {}),
        str(task.get("model") or ""),
        int(task.get("timeout_seconds") or 4),
        float(task.get("min_confidence") or 0.35),
    )


def analyze_assessment_in_background(
    assessment_id: UUID,
    signals: dict[str, Any],
    model: str,
    timeout_seconds: int,
    min_confidence: float,
) -> None:
    """Analyze only allow-listed, normalized signals; never alter score or action."""
    settings = get_settings()
    api_key = settings.gemini_api_key.get_secret_value().strip() if settings.gemini_api_key else ""
    status = "UNAVAILABLE"
    result: dict[str, Any] = {}
    if api_key:
        try:
            analysis = GeminiAnomalyAnalyst(
                api_key, model, timeout_seconds=timeout_seconds, min_confidence=min_confidence
            )(signals, 0)
            status = "SUCCESS"
            result = {
                "ai_anomaly_detected": analysis.anomaly_detected,
                "ai_severity": analysis.anomaly_level,
                "ai_supporting_evidence_ids": list(analysis.supporting_evidence_ids),
                "ai_explanation": analysis.reasoning,
                "ai_reasoning": analysis.reasoning,
                "ai_confidence": analysis.confidence,
                "ai_recommendation": analysis.recommendation,
                "ai_signals": list(analysis.signals),
            }
        except GeminiAnomalyError as exc:
            status = exc.status
            result = {"ai_error": exc.error_code}
        except Exception:
            logger.exception("Unexpected Gemini risk explanation failure")
            status = "UNAVAILABLE"
            result = {"ai_error": "AI_ANALYSIS_UNAVAILABLE"}
    else:
        result = {"ai_error": "GEMINI_API_KEY_MISSING"}

    db = SessionLocal()
    try:
        assessment = db.get(RiskAssessment, assessment_id)
        if assessment is None:
            return
        explanation = dict(assessment.explanation or {})
        risk_result = dict(explanation.get("risk_engine_v2") or {})
        # These fields are advisory-only and are intentionally the only result
        # of this background task. Score, category scores, decisions and action
        # fields in the committed assessment are never modified.
        risk_result.update(result)
        risk_result.update({
            "ai_status": status,
            "ai_points": 0,
            "ai_suggested_points": 0,
            "ai_score_enabled": False,
        })
        explanation["risk_engine_v2"] = risk_result
        assessment.explanation = explanation
        features = dict(assessment.features or {})
        feature_result = dict(features.get("risk_engine_v2") or {})
        feature_result.update({key: value for key, value in result.items() if key.startswith("ai_")})
        feature_result.update({"ai_status": status, "ai_points": 0, "ai_suggested_points": 0})
        features["risk_engine_v2"] = feature_result
        assessment.features = features
        db.commit()
    except Exception:
        db.rollback()
        logger.exception("Could not persist Gemini risk explanation")
    finally:
        db.close()
