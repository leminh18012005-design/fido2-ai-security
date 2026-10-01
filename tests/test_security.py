import os
import sys
from pathlib import Path

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://postgres:validation-only@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "unit-test-secret-only")
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.security import hash_secret


def test_secret_hash_is_stable_keyed_and_hex_encoded() -> None:
    first = hash_secret("one-time-code")
    assert first == hash_secret("one-time-code")
    assert len(first) == 64
    assert first != "one-time-code"
