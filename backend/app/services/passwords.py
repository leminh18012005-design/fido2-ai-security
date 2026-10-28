from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError, VerifyMismatchError

_hasher = PasswordHasher()
# A process-local dummy hash keeps unknown-user password checks comparable to
# wrong-password checks without storing or logging a usable password.
_dummy_hash = _hasher.hash("not-a-real-account-password")


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(encoded_hash: str | None, password: str) -> tuple[bool, bool]:
    """Return (matches, needs_rehash), verifying a dummy hash for unknown users."""
    candidate_hash = encoded_hash or _dummy_hash
    try:
        matches = _hasher.verify(candidate_hash, password)
    except (VerifyMismatchError, VerificationError, InvalidHashError):
        return False, False
    if encoded_hash is None:
        return False, False
    return bool(matches), _hasher.check_needs_rehash(encoded_hash)


def password_policy_error(password: str) -> str | None:
    if len(password) < 12:
        return "Mật khẩu cần có ít nhất 12 ký tự."
    if len(password) > 128:
        return "Mật khẩu không được dài quá 128 ký tự."
    if not password.strip():
        return "Mật khẩu không được chỉ chứa khoảng trắng."
    return None
