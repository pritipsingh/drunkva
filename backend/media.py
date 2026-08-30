"""Photo storage for Drunkva.

Strava lets you hang photos off an activity and a face off your profile. Same here:
a session can carry a few pictures from the night, and an athlete can replace the
emoji avatar with a real face.

Files land in `media/` next to the database. Everything is downsized and re-encoded
on the way in, so a 12MP phone photo does not become a 12MP payload in the feed, and
whatever odd metadata the original carried is dropped in the process.
"""

import io
import uuid
from pathlib import Path
from typing import Any, Dict, Optional, Tuple

from config import APP_DIR
from PIL import Image, ImageOps

MEDIA_DIR = Path(APP_DIR) / "media"

# Feed photos are displayed at most a phone-width wide; avatars are small circles.
MAX_EDGE = {"session": 1600, "avatar": 512}
# The share card wants something taller than it is wide, so keep generous headroom.
JPEG_QUALITY = 88
MAX_UPLOAD_BYTES = 25 * 1024 * 1024

ALLOWED_MIME = {"image/jpeg", "image/png", "image/heic", "image/heif", "image/webp"}


class MediaError(ValueError):
    """Raised for anything the caller did wrong, so routes can map it to a 400."""


def ensure_dir() -> None:
    MEDIA_DIR.mkdir(parents=True, exist_ok=True)


def store_image(raw: bytes, kind: str = "session") -> Dict[str, Any]:
    """Validate, downsize and write an upload. Returns the media record fields.

    `kind` picks the size budget: "session" for feed photos, "avatar" for faces.
    """
    if not raw:
        raise MediaError("Empty upload")
    if len(raw) > MAX_UPLOAD_BYTES:
        raise MediaError("That image is too large")

    try:
        image = Image.open(io.BytesIO(raw))
        image.load()
    except Exception as exc:  # noqa: BLE001 - Pillow raises a zoo of exceptions
        raise MediaError("That file is not an image we can read") from exc

    # Honour the EXIF orientation flag, then drop EXIF entirely. Phone photos carry
    # GPS and timestamps, and none of that needs to travel to other people's feeds.
    image = ImageOps.exif_transpose(image)
    if image.mode not in ("RGB", "L"):
        image = image.convert("RGB")

    limit = MAX_EDGE.get(kind, MAX_EDGE["session"])
    image.thumbnail((limit, limit), Image.LANCZOS)

    if kind == "avatar":
        image = ImageOps.fit(image, (limit, limit), Image.LANCZOS)

    ensure_dir()
    name = f"{uuid.uuid4().hex}.jpg"
    clean = Image.new("RGB", image.size)
    clean.paste(image)
    clean.save(MEDIA_DIR / name, "JPEG", quality=JPEG_QUALITY, optimize=True)

    return {
        "filename": name,
        "width": clean.width,
        "height": clean.height,
        "url": f"/media/{name}",
    }


def delete_image(filename: Optional[str]) -> None:
    """Remove a stored file. Missing files are not an error."""
    if not filename:
        return
    # Defend against a stored name ever being something like "../db".
    target = (MEDIA_DIR / Path(filename).name).resolve()
    if MEDIA_DIR.resolve() not in target.parents:
        return
    target.unlink(missing_ok=True)


def guess_kind(content_type: Optional[str]) -> None:
    if content_type and content_type.split(";")[0].strip().lower() not in ALLOWED_MIME:
        raise MediaError(f"Unsupported image type: {content_type}")
