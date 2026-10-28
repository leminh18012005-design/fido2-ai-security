from io import BytesIO
import sys
from pathlib import Path

import pytest
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.schemas.account import PasswordLoginRequest, PasswordRegisterRequest, ProfileUpdateRequest
from app.services.avatar_storage import InvalidAvatar, _decode_and_sanitize
from app.services.passwords import hash_password, password_policy_error, verify_password


def test_argon2_password_round_trip_and_mismatch() -> None:
    encoded = hash_password("LongEnough!Example123")
    assert encoded.startswith("$argon2id$")
    assert verify_password(encoded, "LongEnough!Example123")[0]
    assert not verify_password(encoded, "wrong-password")[0]


def test_password_policy_and_register_confirm() -> None:
    assert password_policy_error("short")
    assert password_policy_error("            ")
    with pytest.raises(ValueError):
        PasswordRegisterRequest(username="valid.name", email="person@example.com", display_name="Person", password="LongEnough!Example123", confirm_password="OtherLong!Example123")


def test_password_login_accepts_username_or_email_identifier_and_legacy_email_key() -> None:
    by_username = PasswordLoginRequest(identifier="  minh.nguyen  ", password="secret")
    by_email = PasswordLoginRequest(email="person@example.com", password="secret")
    assert by_username.identifier == "minh.nguyen"
    assert by_email.identifier == "person@example.com"


def test_profile_rejects_future_birth_date() -> None:
    with pytest.raises(ValueError):
        ProfileUpdateRequest(birth_date="2999-01-01")


def test_avatar_reencoded_and_invalid_data_rejected() -> None:
    buffer = BytesIO()
    Image.new("RGB", (4, 4), color="red").save(buffer, format="PNG")
    result = _decode_and_sanitize(buffer.getvalue())
    with Image.open(BytesIO(result)) as sanitized:
        assert sanitized.format == "WEBP"
    with pytest.raises(InvalidAvatar):
        _decode_and_sanitize(b"not an image")
