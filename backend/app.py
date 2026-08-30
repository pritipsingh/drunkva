"""Drunkva - Strava, but for the pub.

Log a night out the way you would log a run: start a session, add drinks as you go,
hop between venues, finish it, and let the coach tell you what it thought. Your
friends leave cheers and abuse in the feed.

Run it:
    ./run.sh

Then the iOS client talks to http://<your-mac>:7799. Interactive API docs live at
http://localhost:7799/docs.

The BAC readout is a toy. See config.SAFETY_NOTE.
"""

import os
from contextlib import asynccontextmanager
from typing import Any, AsyncIterator, Dict, List, Optional

import coach
import db
import media
import uvicorn
from config import (
    BADGES,
    CATEGORIES,
    CHALLENGE_BY_ID,
    PORT,
    PRESETS,
    SAFETY_NOTE,
    sober_in_hours,
)
from fastapi import Body, FastAPI, File, Header, HTTPException, Query, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field


@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
    db.init_db()
    media.ensure_dir()
    # Opt-in only. An empty database is the correct state for a real account -
    # set DRUNKVA_SEED=1 if you want the demo cast back.
    if os.getenv("DRUNKVA_SEED", "0") == "1":
        import seed

        seed.seed_if_empty()
    yield


app = FastAPI(
    title="Drunkva",
    description="Strava, but for the pub. The BAC numbers are entertainment.",
    version="1.0.0",
    lifespan=lifespan,
)

# Uploaded photos are served straight off disk.
media.ensure_dir()
app.mount("/media", StaticFiles(directory=media.MEDIA_DIR), name="media")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


# --- Viewer resolution --------------------------------------------------------


def _bearer(authorization: Optional[str]) -> Optional[str]:
    """Pull the token out of an `Authorization: Bearer <token>` header."""
    if not authorization:
        return None
    parts = authorization.split(None, 1)
    if len(parts) != 2 or parts[0].lower() != "bearer":
        return None
    return parts[1].strip()


def _viewer(authorization: Optional[str]) -> Optional[Dict[str, Any]]:
    """Who is calling, or None for an anonymous read."""
    token = _bearer(authorization)
    return db.user_by_token(token) if token else None


def _require_viewer(authorization: Optional[str]) -> Dict[str, Any]:
    user = _viewer(authorization)
    if not user:
        raise HTTPException(
            status_code=401,
            detail="Sign in first. Send Authorization: Bearer <your token>.",
        )
    return user


def _require_owner(session_id: str, viewer: Dict[str, Any]) -> None:
    """Only the athlete who logged a session may change it."""
    owner = db.session_owner_id(session_id)
    if owner is None:
        raise HTTPException(status_code=404, detail="No such session")
    if owner != viewer["id"]:
        raise HTTPException(status_code=403, detail="That is not your session")


def _require_self(handle: str, viewer: Dict[str, Any]) -> None:
    if viewer["handle"] != handle:
        raise HTTPException(status_code=403, detail="That is not your profile")


def _public_user(user: Dict[str, Any]) -> Dict[str, Any]:
    """Strip the credential before anything goes out over the wire."""
    safe = {k: v for k, v in user.items() if k not in ("token", "photo")}
    safe["photo_url"] = f"/media/{user['photo']}" if user.get("photo") else None
    return safe


def _require_session(session_id: str, viewer_id: Optional[str] = None) -> Dict[str, Any]:
    session = db.build_session(session_id, viewer_id)
    if not session:
        raise HTTPException(status_code=404, detail="No such session")
    return session


# --- Payloads -----------------------------------------------------------------


class UserIn(BaseModel):
    handle: str
    display_name: str
    avatar: str = "\U0001f37b"
    bio: str = ""
    city: str = ""
    body_weight_kg: float = 75.0
    sex: str = "unspecified"


class UserPatch(BaseModel):
    display_name: Optional[str] = None
    avatar: Optional[str] = None
    bio: Optional[str] = None
    city: Optional[str] = None
    body_weight_kg: Optional[float] = None
    sex: Optional[str] = None


class SessionIn(BaseModel):
    title: str = "Evening Session"
    note: str = ""
    vibe: str = "\U0001f37b"
    city: str = ""
    started_at: Optional[str] = None
    visibility: str = "everyone"


class SessionPatch(BaseModel):
    title: Optional[str] = None
    note: Optional[str] = None
    vibe: Optional[str] = None
    city: Optional[str] = None
    visibility: Optional[str] = None
    ended_at: Optional[str] = None


class DrinkIn(BaseModel):
    name: str
    category: str = "beer"
    volume_ml: float = Field(default=330, gt=0)
    abv: float = Field(default=5.0, ge=0, le=96)
    venue: Optional[str] = None
    price: Optional[float] = None
    rating: Optional[int] = Field(default=None, ge=1, le=5)
    logged_at: Optional[str] = None


class CommentIn(BaseModel):
    body: str


class CrewIn(BaseModel):
    name: str
    emoji: str = "\U0001f465"
    description: str = ""
    city: str = ""


# --- Meta ---------------------------------------------------------------------


@app.get("/api/health")
async def health() -> Dict[str, Any]:
    return {
        "ok": True,
        "app": "Drunkva",
        "coach_live": coach.available(),
        "safety_note": SAFETY_NOTE,
    }


@app.get("/api/catalog")
async def catalog() -> Dict[str, Any]:
    """Everything the client needs to render drink pickers without hardcoding."""
    return {
        "categories": CATEGORIES,
        "presets": PRESETS,
        "badges": BADGES,
        "safety_note": SAFETY_NOTE,
    }


# --- Users --------------------------------------------------------------------


@app.post("/api/auth/signup")
async def signup(payload: UserIn) -> Dict[str, Any]:
    """Create an athlete and hand back its bearer token.

    The token is the credential. It is shown exactly once, here - after this the
    server will never return it again, so the client must store it.
    """
    handle = payload.handle.strip().lower()
    if not handle or not handle.replace("_", "").replace("-", "").isalnum():
        raise HTTPException(status_code=400, detail="Handles are letters, numbers, - and _")
    if db.get_user(handle):
        raise HTTPException(status_code=409, detail="Handle taken")

    fields = payload.model_dump()
    fields["handle"] = handle
    user = db.create_user(**fields)
    return {"token": user["token"], "user": _public_user(user)}


@app.get("/api/auth/me")
async def whoami(authorization: Optional[str] = Header(default=None)) -> Dict[str, Any]:
    """Check a stored token still resolves. The client calls this on launch."""
    return _public_user(_require_viewer(authorization))


@app.post("/api/users")
async def create_user_legacy(payload: UserIn) -> Dict[str, Any]:
    """Deprecated alias for /api/auth/signup."""
    return await signup(payload)


@app.get("/api/users")
async def list_users(authorization: Optional[str] = Header(default=None)) -> List[Dict[str, Any]]:
    viewer = _viewer(authorization)
    following = set(db.following_ids(viewer["id"])) if viewer else set()
    users = db.list_users(exclude_handle=viewer["handle"] if viewer else None)
    shaped = []
    for user in users:
        safe = _public_user(user)
        safe["following"] = user["id"] in following
        shaped.append(safe)
    return shaped


@app.get("/api/users/{handle}")
async def get_user(
    handle: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    user = db.get_user(handle)
    if not user:
        raise HTTPException(status_code=404, detail="No such athlete")
    viewer = _viewer(authorization)
    return {
        **_public_user(user),
        "stats": db.user_stats(user["id"]),
        "badges": db.compute_badges(user["id"]),
        "following": bool(viewer and user["id"] in db.following_ids(viewer["id"])),
        "is_me": bool(viewer and viewer["id"] == user["id"]),
    }


@app.patch("/api/users/{handle}")
async def patch_user(
    handle: str,
    payload: UserPatch,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    _require_self(handle, _require_viewer(authorization))
    user = db.update_user(handle, payload.model_dump())
    if not user:
        raise HTTPException(status_code=404, detail="No such athlete")
    return _public_user(user)


@app.get("/api/users/{handle}/sessions")
async def user_sessions(handle: str) -> List[Dict[str, Any]]:
    user = db.get_user(handle)
    if not user:
        raise HTTPException(status_code=404, detail="No such athlete")
    return db.user_sessions(user["id"])


@app.post("/api/users/{handle}/follow")
async def follow_user(
    handle: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    target = db.get_user(handle)
    if not target:
        raise HTTPException(status_code=404, detail="No such athlete")
    db.follow(viewer["id"], target["id"])
    return {"following": True}


@app.delete("/api/users/{handle}/follow")
async def unfollow_user(
    handle: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    target = db.get_user(handle)
    if not target:
        raise HTTPException(status_code=404, detail="No such athlete")
    db.unfollow(viewer["id"], target["id"])
    return {"following": False}


# --- Feed ---------------------------------------------------------------------


@app.get("/api/feed")
async def get_feed(
    scope: str = Query(default="following", pattern="^(following|everyone|mine)$"),
    limit: int = Query(default=40, ge=1, le=200),
    authorization: Optional[str] = Header(default=None),
) -> List[Dict[str, Any]]:
    viewer = _viewer(authorization)
    return db.feed(viewer["id"] if viewer else None, scope, limit)


# --- Sessions -----------------------------------------------------------------


@app.post("/api/sessions")
async def start_session(
    payload: SessionIn, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    session_id = db.create_session(
        viewer["id"],
        title=payload.title,
        note=payload.note,
        vibe=payload.vibe,
        city=payload.city or viewer.get("city", ""),
        started_at=payload.started_at,
        visibility=payload.visibility,
    )
    return _require_session(session_id, viewer["id"])


@app.get("/api/sessions/{session_id}")
async def get_session(
    session_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _viewer(authorization)
    return _require_session(session_id, viewer["id"] if viewer else None)


@app.patch("/api/sessions/{session_id}")
async def patch_session(
    session_id: str,
    payload: SessionPatch,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_owner(session_id, viewer)
    db.update_session(session_id, payload.model_dump())
    return _require_session(session_id, viewer["id"])


@app.post("/api/sessions/{session_id}/finish")
async def finish_session(
    session_id: str,
    ended_at: Optional[str] = Body(default=None, embed=True),
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_owner(session_id, viewer)
    db.update_session(session_id, {"ended_at": ended_at or db.now_iso()})
    return _require_session(session_id, viewer["id"])


@app.delete("/api/sessions/{session_id}")
async def remove_session(
    session_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_owner(session_id, viewer)
    for photo in db.session_photos(session_id):
        media.delete_image(photo["filename"])
    db.delete_session(session_id)
    return {"deleted": True}


@app.post("/api/sessions/{session_id}/drinks")
async def log_drink(
    session_id: str,
    payload: DrinkIn,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_owner(session_id, viewer)
    session = _require_session(session_id)
    db.add_drink(
        session_id,
        name=payload.name,
        category=payload.category,
        volume_ml=payload.volume_ml,
        abv=payload.abv,
        venue_name=payload.venue,
        city=session.get("city", ""),
        price=payload.price,
        rating=payload.rating,
        logged_at=payload.logged_at,
    )
    return _require_session(session_id, viewer["id"])


@app.delete("/api/sessions/{session_id}/drinks/{drink_id}")
async def unlog_drink(
    session_id: str,
    drink_id: str,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_owner(session_id, viewer)
    db.remove_drink(drink_id)
    return _require_session(session_id, viewer["id"])


# --- Photos -------------------------------------------------------------------


async def _read_upload(upload: UploadFile, kind: str) -> Dict[str, Any]:
    """Shared validate-and-store step for both photo endpoints."""
    try:
        media.guess_kind(upload.content_type)
        raw = await upload.read()
        return media.store_image(raw, kind)
    except media.MediaError as exc:
        raise HTTPException(status_code=400, detail=str(exc))


@app.post("/api/sessions/{session_id}/photos")
async def upload_session_photo(
    session_id: str,
    file: UploadFile = File(...),
    caption: str = Query(default=""),
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    """Hang a photo from the night off a session."""
    viewer = _require_viewer(authorization)
    _require_owner(session_id, viewer)
    stored = await _read_upload(file, "session")
    db.add_session_photo(
        session_id,
        stored["filename"],
        stored["url"],
        stored["width"],
        stored["height"],
        caption[:200],
    )
    return _require_session(session_id, viewer["id"])


@app.delete("/api/sessions/{session_id}/photos/{photo_id}")
async def delete_session_photo(
    session_id: str,
    photo_id: str,
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_owner(session_id, viewer)
    filename = db.remove_photo(photo_id)
    if filename is None:
        raise HTTPException(status_code=404, detail="No such photo")
    media.delete_image(filename)
    return _require_session(session_id, viewer["id"])


@app.post("/api/users/{handle}/photo")
async def upload_athlete_photo(
    handle: str,
    file: UploadFile = File(...),
    authorization: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    """Replace the emoji avatar with a real face."""
    _require_self(handle, _require_viewer(authorization))
    if not db.get_user(handle):
        raise HTTPException(status_code=404, detail="No such athlete")
    stored = await _read_upload(file, "avatar")
    previous = db.set_user_photo(handle, stored["filename"])
    media.delete_image(previous)
    return {"photo_url": stored["url"], "width": stored["width"], "height": stored["height"]}


@app.delete("/api/users/{handle}/photo")
async def clear_athlete_photo(
    handle: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    _require_self(handle, _require_viewer(authorization))
    if not db.get_user(handle):
        raise HTTPException(status_code=404, detail="No such athlete")
    media.delete_image(db.set_user_photo(handle, None))
    return {"photo_url": None}


# --- Reactions ----------------------------------------------------------------


@app.post("/api/sessions/{session_id}/cheers")
async def add_cheer(
    session_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_session(session_id)
    db.cheer(session_id, viewer["id"])
    return _require_session(session_id, viewer["id"])


@app.delete("/api/sessions/{session_id}/cheers")
async def remove_cheer(
    session_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    _require_session(session_id)
    db.uncheer(session_id, viewer["id"])
    return _require_session(session_id, viewer["id"])


@app.get("/api/sessions/{session_id}/comments")
async def get_comments(session_id: str) -> List[Dict[str, Any]]:
    _require_session(session_id)
    return db.session_comments(session_id)


@app.post("/api/sessions/{session_id}/comments")
async def post_comment(
    session_id: str,
    payload: CommentIn,
    authorization: Optional[str] = Header(default=None),
) -> List[Dict[str, Any]]:
    viewer = _require_viewer(authorization)
    _require_session(session_id)
    body = payload.body.strip()
    if not body:
        raise HTTPException(status_code=400, detail="Empty comment")
    db.add_comment(session_id, viewer["id"], body[:400])
    return db.session_comments(session_id)


# --- The coach ----------------------------------------------------------------


@app.post("/api/sessions/{session_id}/coach")
async def coach_session(
    session_id: str,
    authorization: Optional[str] = Header(default=None),
    refresh: bool = Query(default=False),
) -> Dict[str, Any]:
    """Ask the coach what it made of a night. Cached on the session."""
    import json

    viewer = _viewer(authorization)
    session = _require_session(session_id, viewer["id"] if viewer else None)

    if session.get("coach_take") and not refresh:
        return json.loads(session["coach_take"])

    try:
        take = await coach.analyse_session_async(session)
    except Exception as exc:  # no key, no network, model hiccup
        take = coach.fallback_take(session)
        take["error"] = str(exc)[:200]

    db.update_session(session_id, {"coach_take": json.dumps(take)})
    return take


@app.post("/api/sessions/{session_id}/titles")
async def title_ideas(session_id: str) -> Dict[str, Any]:
    session = _require_session(session_id)
    try:
        titles = await coach.suggest_titles_async(session)
    except Exception:
        titles = coach.fallback_titles(session)
    return {"titles": titles}


@app.post("/api/sessions/{session_id}/banter")
async def banter(session_id: str, count: int = Query(default=3, ge=1, le=6)) -> Dict[str, Any]:
    """Comment suggestions, for when you cannot think of anything cutting."""
    session = _require_session(session_id)
    try:
        lines = await coach.write_comments_async(session, count)
    except Exception:
        lines = coach.fallback_comments(session, count)
    return {"lines": lines}


# --- Venues (segments) --------------------------------------------------------


@app.get("/api/venues")
async def venues() -> List[Dict[str, Any]]:
    return db.list_venues()


@app.get("/api/venues/{venue_id}")
async def venue_detail(venue_id: str) -> Dict[str, Any]:
    venue = db.get_venue(venue_id)
    if not venue:
        raise HTTPException(status_code=404, detail="No such venue")
    return {**venue, "leaderboard": db.venue_leaderboard(venue_id)}


# --- Leaderboards -------------------------------------------------------------


@app.get("/api/leaderboard")
async def leaderboard(
    period_days: int = Query(default=7, ge=1, le=365),
    metric: str = Query(default="units", pattern="^(units|sessions|venues|chaos)$"),
    limit: int = Query(default=25, ge=1, le=100),
) -> List[Dict[str, Any]]:
    return db.global_leaderboard(period_days, metric, limit)


# --- Crews (clubs) ------------------------------------------------------------


@app.get("/api/crews")
async def crews(authorization: Optional[str] = Header(default=None)) -> List[Dict[str, Any]]:
    viewer = _viewer(authorization)
    return db.list_crews(viewer["id"] if viewer else None)


@app.post("/api/crews")
async def make_crew(
    payload: CrewIn, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    crew = db.create_crew(payload.name, payload.emoji, payload.description, payload.city)
    db.join_crew(crew["id"], viewer["id"])
    return db.get_crew(crew["id"])  # type: ignore[return-value]


@app.get("/api/crews/{crew_id}")
async def crew_detail(crew_id: str) -> Dict[str, Any]:
    crew = db.get_crew(crew_id)
    if not crew:
        raise HTTPException(status_code=404, detail="No such crew")
    return crew


@app.post("/api/crews/{crew_id}/join")
async def crew_join(
    crew_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    if not db.get_crew(crew_id):
        raise HTTPException(status_code=404, detail="No such crew")
    db.join_crew(crew_id, viewer["id"])
    return db.get_crew(crew_id)  # type: ignore[return-value]


@app.delete("/api/crews/{crew_id}/join")
async def crew_leave(
    crew_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    if not db.get_crew(crew_id):
        raise HTTPException(status_code=404, detail="No such crew")
    db.leave_crew(crew_id, viewer["id"])
    return db.get_crew(crew_id)  # type: ignore[return-value]


# --- Challenges ---------------------------------------------------------------


@app.get("/api/challenges")
async def challenges(authorization: Optional[str] = Header(default=None)) -> List[Dict[str, Any]]:
    viewer = _viewer(authorization)
    return db.list_challenges(viewer["id"] if viewer else None)


@app.post("/api/challenges/{challenge_id}/join")
async def challenge_join(
    challenge_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    if challenge_id not in CHALLENGE_BY_ID:
        raise HTTPException(status_code=404, detail="No such challenge")
    db.join_challenge(challenge_id, viewer["id"])
    return {"joined": True}


@app.delete("/api/challenges/{challenge_id}/join")
async def challenge_leave(
    challenge_id: str, authorization: Optional[str] = Header(default=None)
) -> Dict[str, Any]:
    viewer = _require_viewer(authorization)
    db.leave_challenge(challenge_id, viewer["id"])
    return {"joined": False}


@app.get("/api/challenges/{challenge_id}/leaderboard")
async def challenge_board(challenge_id: str) -> List[Dict[str, Any]]:
    if challenge_id not in CHALLENGE_BY_ID:
        raise HTTPException(status_code=404, detail="No such challenge")
    return db.challenge_leaderboard(challenge_id)


# --- Safety -------------------------------------------------------------------


@app.get("/api/sessions/{session_id}/home-safe")
async def home_safe(session_id: str) -> Dict[str, Any]:
    """The one screen in here that is not a joke."""
    session = _require_session(session_id)
    bac = session["peak_bac"]
    return {
        "estimated_bac": bac,
        "hours_to_zero": sober_in_hours(bac),
        "safety_note": SAFETY_NOTE,
        "advice": [
            "Do not drive. Not now, not in an hour, not 'just round the corner'.",
            "Text one person where you are going.",
            "Water and something to eat before bed.",
        ],
    }


if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=PORT)
