from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.entities import Notification
from app.security import AuthenticatedUser, get_current_auth, require_admin

router = APIRouter(prefix="/notifications", tags=["notifications"])


class BulkDeleteRequest(BaseModel):
    ids: list[UUID] = Field(min_length=1, max_length=100)


def _delete_notifications(db: Session, user_id: UUID, ids: list[UUID]):
    unique_ids = set(ids)
    deleted = db.query(Notification).filter(
        Notification.user_id == user_id, Notification.id.in_(unique_ids)
    ).delete(synchronize_session=False)
    db.commit()
    return {"success": True, "deleted_count": deleted}


@router.delete("")
def delete_notifications(payload: BulkDeleteRequest, auth: AuthenticatedUser = Depends(get_current_auth),
                         db: Session = Depends(get_db)):
    return _delete_notifications(db, auth.user.id, payload.ids)


@router.delete("/admin")
def delete_admin_notifications(payload: BulkDeleteRequest, auth: AuthenticatedUser = Depends(require_admin),
                               db: Session = Depends(get_db)):
    return _delete_notifications(db, auth.user.id, payload.ids)


def _page(db: Session, user_id: UUID, filter: str, limit: int, offset: int, *, admin: bool = False):
    base = select(Notification).where(Notification.user_id == user_id)
    count_query = select(func.count()).select_from(Notification).where(Notification.user_id == user_id)
    if filter in {"unread", "read"}:
        read_state = filter == "read"
        base = base.where(Notification.is_read.is_(read_state))
        count_query = count_query.where(Notification.is_read.is_(read_state))
    total = db.scalar(count_query) or 0
    rows = db.scalars(base.order_by(Notification.created_at.desc(), Notification.id.desc()).limit(limit).offset(offset)).all()
    items = []
    for row in rows:
        item = {"id": str(row.id), "title": row.title, "message": row.message,
                "notification_type": row.notification_type, "severity": row.severity,
                "is_read": row.is_read, "created_at": row.created_at, "read_at": row.read_at}
        if admin:
            item["related_event_id"] = str(row.related_event_id) if row.related_event_id else None
            item["target"] = "/admin/security-alerts" if row.notification_type.startswith("ADMIN_") else None
        items.append(item)
    return {"items": items, "total": total, "unread_count": unread_count(db, user_id),
            "limit": limit, "offset": offset}


def unread_count(db: Session, user_id: UUID) -> int:
    return db.scalar(select(func.count()).select_from(Notification).where(
        Notification.user_id == user_id, Notification.is_read.is_(False))) or 0


@router.get("")
def list_notifications(filter: str = Query("all", pattern="^(all|unread|read)$"),
                       limit: int = Query(20, ge=1, le=100), offset: int = Query(0, ge=0),
                       auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    return _page(db, auth.user.id, filter, limit, offset)


@router.get("/admin")
def list_admin_notifications(filter: str = Query("all", pattern="^(all|unread|read)$"),
                             limit: int = Query(20, ge=1, le=100), offset: int = Query(0, ge=0),
                             auth: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)):
    return _page(db, auth.user.id, filter, limit, offset, admin=True)


@router.get("/admin/unread-count")
def get_admin_unread_count(auth: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)):
    return {"unread_count": unread_count(db, auth.user.id)}


@router.get("/unread-count")
def get_unread_count(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    return {"unread_count": unread_count(db, auth.user.id)}


@router.post("/read-all")
@router.patch("/read-all")
def mark_all_read(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    return _mark_all(db, auth.user.id)


@router.post("/admin/read-all")
@router.patch("/admin/read-all")
def mark_all_admin_read(auth: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)):
    return _mark_all(db, auth.user.id)


def _mark_all(db: Session, user_id: UUID):
    db.query(Notification).filter(Notification.user_id == user_id, Notification.is_read.is_(False)).update(
        {"is_read": True, "read_at": datetime.now(timezone.utc)}, synchronize_session=False)
    db.commit()
    return {"success": True, "unread_count": 0}


@router.patch("/admin/{notification_id}/read")
def mark_admin_read(notification_id: UUID, auth: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)):
    return _mark_one(notification_id, auth.user.id, db)


@router.patch("/{notification_id}/read")
def mark_read(notification_id: UUID, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    return _mark_one(notification_id, auth.user.id, db)


def _mark_one(notification_id: UUID, user_id: UUID, db: Session):
    row = db.scalar(select(Notification).where(
        Notification.id == notification_id, Notification.user_id == user_id))
    if row is None:
        raise HTTPException(status_code=404, detail="Notification was not found")
    if not row.is_read:
        row.is_read = True
        row.read_at = datetime.now(timezone.utc)
        db.commit()
    return {"success": True, "unread_count": unread_count(db, user_id)}
