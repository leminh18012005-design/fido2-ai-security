"""Insert minimal demo metadata into an already initialized group database.

This script never creates tables and never creates fake WebAuthn credentials.
"""

import sys
import secrets
from pathlib import Path
from uuid import uuid4

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from sqlalchemy import select

from app.database import SessionLocal
from app.models.entities import AIModel, RecoveryCode, RiskPolicy, User
from app.security import hash_secret


def ensure_user(db, username: str, email: str, display_name: str, role: str) -> str | None:
    row = db.scalar(select(User).where((User.username == username) | (User.email == email)))
    if row is not None:
        if row.username != username or row.email != email or row.role != role:
            raise RuntimeError(
                f"An existing account conflicts with seed user {username!r}. "
                "Review that row manually; seed did not modify it."
            )
        return None
    user = User(
        id=uuid4(),
        username=username,
        email=email,
        display_name=display_name,
        webauthn_user_id=secrets.token_bytes(32),
        role=role,
        status="active",
    )
    recovery_code = secrets.token_urlsafe(18)
    db.add(user)
    # Flush the referenced user before adding its recovery code. These models
    # intentionally have no ORM relationship, so the unit of work cannot infer
    # this insert order from the foreign key alone.
    db.flush()
    db.add(RecoveryCode(id=uuid4(), user_id=user.id, code_hash=hash_secret(recovery_code)))
    return recovery_code


def seed() -> None:
    recovery_codes = {}
    with SessionLocal() as db:
        for username, email, display_name, role in (
            ("admin", "admin@example.com", "System Administrator", "admin"),
            ("demo", "demo@example.com", "Demo User", "user"),
        ):
            code = ensure_user(db, username, email, display_name, role)
            if code:
                recovery_codes[username] = code

        policy = db.scalar(select(RiskPolicy).where(RiskPolicy.name == "Default Demo Policy"))
        if policy is None:
            db.add(
                RiskPolicy(
                    id=uuid4(),
                    name="Default Demo Policy",
                    allow_threshold=0.300,
                    deny_threshold=0.700,
                    step_up_methods=["email_otp"],
                    is_active=True,
                )
            )

        model = db.scalar(
            select(AIModel).where(AIModel.name == "DEMO / MOCK AI", AIModel.version == "1.0")
        )
        if model is None:
            db.add(
                AIModel(
                    id=uuid4(),
                    name="DEMO / MOCK AI",
                    version="1.0",
                    algorithm="deterministic-demo-rules",
                    artifact_path="mock://risk-engine",
                    feature_schema={"fields": ["ip_address", "user_agent", "location", "login_time"]},
                    metrics={"is_mock": True},
                    status="active",
                )
            )

        db.commit()
    print("Seed complete. Admin and demo accounts have no passkeys yet; register real passkeys in the UI.")
    for username, code in recovery_codes.items():
        print(f"One-time recovery code for {username}: {code}")


if __name__ == "__main__":
    seed()
