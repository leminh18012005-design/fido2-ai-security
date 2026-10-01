"""SQLAlchemy mappings for the group's existing PostgreSQL schema."""

from sqlalchemy import Enum as SAEnum

from app.database import Base


def db_enum(name: str, *values: str) -> SAEnum:
    """Use existing PostgreSQL enum types; never create enum types from Python."""
    return SAEnum(*values, name=name, create_type=False, native_enum=True)


__all__ = ["Base", "db_enum"]
