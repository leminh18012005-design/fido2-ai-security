import re
import warnings
from io import BytesIO
from pathlib import Path
from uuid import uuid4

from PIL import Image, ImageOps, UnidentifiedImageError

from app.config import get_settings

ALLOWED_FORMATS = {"JPEG", "PNG", "WEBP"}
MAX_PIXELS = 20_000_000
_KEY_PATTERN = re.compile(r"^[0-9a-f]{32}\.webp$")


class InvalidAvatar(ValueError):
    pass


def storage_root() -> Path:
    configured = Path(get_settings().avatar_storage_dir)
    backend_root = Path(__file__).resolve().parents[2]
    return configured if configured.is_absolute() else backend_root / configured


def _decode_and_sanitize(raw: bytes) -> bytes:
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            with Image.open(BytesIO(raw)) as opened:
                if opened.format not in ALLOWED_FORMATS:
                    raise InvalidAvatar("Chỉ hỗ trợ ảnh JPEG, PNG hoặc WebP.")
                if getattr(opened, "n_frames", 1) != 1:
                    raise InvalidAvatar("Ảnh động không được hỗ trợ.")
                if opened.width * opened.height > MAX_PIXELS:
                    raise InvalidAvatar("Kích thước ảnh vượt giới hạn xử lý.")
                opened.verify()

            with Image.open(BytesIO(raw)) as opened:
                image = ImageOps.exif_transpose(opened)
                image.thumbnail((512, 512), Image.Resampling.LANCZOS)
                image = image.convert("RGB")
                output = BytesIO()
                image.save(output, format="WEBP", quality=84, method=5)
                return output.getvalue()
    except InvalidAvatar:
        raise
    except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError, Image.DecompressionBombWarning) as exc:
        raise InvalidAvatar("Tệp không phải ảnh hợp lệ hoặc không thể xử lý an toàn.") from exc


def save_avatar(raw: bytes) -> str:
    if not raw:
        raise InvalidAvatar("Hãy chọn một tệp ảnh trước.")
    if len(raw) > get_settings().avatar_max_size_bytes:
        raise InvalidAvatar("Ảnh vượt quá giới hạn dung lượng cho phép.")
    sanitized = _decode_and_sanitize(raw)
    key = f"{uuid4().hex}.webp"
    root = storage_root()
    root.mkdir(parents=True, exist_ok=True)
    destination = root / key
    temporary = root / f".{key}.tmp"
    try:
        temporary.write_bytes(sanitized)
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)
    return key


def avatar_path(key: str | None) -> Path | None:
    if not key or not _KEY_PATTERN.fullmatch(key):
        return None
    root = storage_root().resolve()
    path = (root / key).resolve()
    if path.parent != root:
        return None
    return path


def delete_avatar(key: str | None) -> None:
    path = avatar_path(key)
    if path is not None:
        path.unlink(missing_ok=True)
