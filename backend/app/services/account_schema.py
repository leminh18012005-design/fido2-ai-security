from fastapi import HTTPException
from sqlalchemy import inspect
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session
from uuid import UUID

from app.models.entities import UserAccountExtension


def account_schema_ready(db: Session) -> bool:
    try:
        return inspect(db.get_bind()).has_table("user_account_extensions")
    except SQLAlchemyError:
        return False


def require_account_schema(db: Session) -> None:
    if not account_schema_ready(db):
        raise HTTPException(
            status_code=503,
            detail="ACCOUNT_MIGRATION_REQUIRED",
        )


def requires_password_setup(db: Session, user_id: UUID) -> bool:
    """Only enforce password setup when the additive account schema is present."""
    if not account_schema_ready(db):
        return False
    extension = db.get(UserAccountExtension, user_id)
    return extension is None or not extension.password_hash
