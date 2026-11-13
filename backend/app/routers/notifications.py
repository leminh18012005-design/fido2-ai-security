from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.entities import Notification
from app.security import AuthenticatedUser, get_current_auth

router = APIRouter(prefix="/notifications", tags=["notifications"])


def unread_count(db: Session, user_id: UUID) -> int:
    return db.scalar(select(func.count()).select_from(Notification).where(
        Notification.user_id == user_id, Notification.is_read.is_(False))) or 0


@router.get("")
def list_notifications(filter: str = Query("all", pattern="^(all|unread)$"),
                       limit: int = Query(20, ge=1, le=100), offset: int = Query(0, ge=0),
                       auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    base = select(Notification).where(Notification.user_id == auth.user.id)
    count_query = select(func.count()).select_from(Notification).where(Notification.user_id == auth.user.id)
    if filter == "unread":
        base = base.where(Notification.is_read.is_(False))
        count_query = count_query.where(Notification.is_read.is_(False))
    total = db.scalar(count_query) or 0
    rows = db.scalars(base.order_by(Notification.created_at.desc()).limit(limit).offset(offset)).all()
    return {"items": [{"id": str(row.id), "title": row.title, "message": row.message,
            "notification_type": row.notification_type, "severity": row.severity,
            "is_read": row.is_read, "created_at": row.created_at, "read_at": row.read_at}
            for row in rows], "total": total, "unread_count": unread_count(db, auth.user.id),
            "limit": limit, "offset": offset}


@router.get("/unread-count")
def get_unread_count(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    return {"unread_count": unread_count(db, auth.user.id)}


@router.patch("/read-all")
def mark_all_read(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    db.query(Notification).filter(Notification.user_id == auth.user.id, Notification.is_read.is_(False)).update(
        {"is_read": True, "read_at": datetime.now(timezone.utc)}, synchronize_session=False)
    db.commit()
    return {"success": True, "unread_count": 0}


@router.patch("/{notification_id}/read")
def mark_read(notification_id: UUID, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    row = db.scalar(select(Notification).where(Notification.id == notification_id, Notification.user_id == auth.user.id))
    if row is None:
        raise HTTPException(status_code=404, detail="Notification was not found")
    row.is_read = True
    row.read_at = datetime.now(timezone.utc)
    db.commit()
    return {"success": True, "unread_count": unread_count(db, auth.user.id)}
