"""SQLite persistence for Drunkva.

One local file, no server process. The shape mirrors what a social fitness app
needs: people, the things they did, and everyone else reacting to it.

Swap to Postgres if this ever leaves a laptop.
"""

import json
import secrets
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, Iterator, List, Optional

from config import (
    BADGES,
    CATEGORY_BY_ID,
    CHALLENGE_BY_ID,
    CHALLENGES,
    DB_PATH,
    chaos_band,
    chaos_score,
    ethanol_grams,
    peak_bac,
    standard_drinks,
)

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id            TEXT PRIMARY KEY,
    handle        TEXT NOT NULL UNIQUE,
    display_name  TEXT NOT NULL,
    avatar        TEXT NOT NULL,
    bio           TEXT NOT NULL DEFAULT '',
    city          TEXT NOT NULL DEFAULT '',
    body_weight_kg REAL NOT NULL DEFAULT 75.0,
    sex           TEXT NOT NULL DEFAULT 'unspecified',
    token         TEXT UNIQUE,
    created_at    TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS follows (
    follower_id TEXT NOT NULL,
    followee_id TEXT NOT NULL,
    created_at  TEXT NOT NULL,
    PRIMARY KEY (follower_id, followee_id)
);

CREATE TABLE IF NOT EXISTS venues (
    id       TEXT PRIMARY KEY,
    name     TEXT NOT NULL,
    kind     TEXT NOT NULL DEFAULT 'bar',
    city     TEXT NOT NULL DEFAULT '',
    emoji    TEXT NOT NULL DEFAULT '',
    lat      REAL,
    lng      REAL
);

CREATE TABLE IF NOT EXISTS sessions (
    id           TEXT PRIMARY KEY,
    user_id      TEXT NOT NULL,
    title        TEXT NOT NULL,
    note         TEXT NOT NULL DEFAULT '',
    vibe         TEXT NOT NULL DEFAULT '',
    started_at   TEXT NOT NULL,
    ended_at     TEXT,
    city         TEXT NOT NULL DEFAULT '',
    visibility   TEXT NOT NULL DEFAULT 'everyone',
    coach_take   TEXT,
    created_at   TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS sessions_user ON sessions (user_id, started_at DESC);

CREATE TABLE IF NOT EXISTS drinks (
    id         TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    name       TEXT NOT NULL,
    category   TEXT NOT NULL,
    volume_ml  REAL NOT NULL,
    abv        REAL NOT NULL,
    units      REAL NOT NULL,
    grams      REAL NOT NULL,
    venue_id   TEXT,
    price      REAL,
    rating     INTEGER,
    logged_at  TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS drinks_session ON drinks (session_id, logged_at);

CREATE TABLE IF NOT EXISTS cheers (
    session_id TEXT NOT NULL,
    user_id    TEXT NOT NULL,
    created_at TEXT NOT NULL,
    PRIMARY KEY (session_id, user_id)
);

CREATE TABLE IF NOT EXISTS comments (
    id         TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    user_id    TEXT NOT NULL,
    body       TEXT NOT NULL,
    created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS comments_session ON comments (session_id, created_at);

CREATE TABLE IF NOT EXISTS crews (
    id          TEXT PRIMARY KEY,
    name        TEXT NOT NULL,
    emoji       TEXT NOT NULL DEFAULT '',
    description TEXT NOT NULL DEFAULT '',
    city        TEXT NOT NULL DEFAULT '',
    created_at  TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS crew_members (
    crew_id   TEXT NOT NULL,
    user_id   TEXT NOT NULL,
    joined_at TEXT NOT NULL,
    PRIMARY KEY (crew_id, user_id)
);

CREATE TABLE IF NOT EXISTS photos (
    id         TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    filename   TEXT NOT NULL,
    url        TEXT NOT NULL,
    width      INTEGER NOT NULL,
    height     INTEGER NOT NULL,
    caption    TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS photos_session ON photos (session_id, created_at);

CREATE TABLE IF NOT EXISTS challenge_entries (
    challenge_id TEXT NOT NULL,
    user_id      TEXT NOT NULL,
    joined_at    TEXT NOT NULL,
    PRIMARY KEY (challenge_id, user_id)
);
"""


def now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def parse_iso(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    dt = datetime.fromisoformat(value)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt


@contextmanager
def connect() -> Iterator[sqlite3.Connection]:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    try:
        yield conn
        conn.commit()
    finally:
        conn.close()


def init_db() -> None:
    with connect() as conn:
        conn.executescript(SCHEMA)
        # Added after the first release; existing databases need the column.
        columns = {r["name"] for r in conn.execute("PRAGMA table_info(users)")}
        if "photo" not in columns:
            conn.execute("ALTER TABLE users ADD COLUMN photo TEXT")
        if "token" not in columns:
            conn.execute("ALTER TABLE users ADD COLUMN token TEXT")
            conn.execute("CREATE UNIQUE INDEX IF NOT EXISTS users_token ON users (token)")


def new_id() -> str:
    return uuid.uuid4().hex[:12]


# --- Users --------------------------------------------------------------------


def new_token() -> str:
    """The bearer credential. Shown to its owner once, at sign-up."""
    return secrets.token_urlsafe(32)


def create_user(
    handle: str,
    display_name: str,
    avatar: str = "\U0001f37b",
    bio: str = "",
    city: str = "",
    body_weight_kg: float = 75.0,
    sex: str = "unspecified",
) -> Dict[str, Any]:
    user_id = new_id()
    token = new_token()
    with connect() as conn:
        conn.execute(
            """INSERT INTO users (id, handle, display_name, avatar, bio, city,
                                  body_weight_kg, sex, token, created_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (user_id, handle, display_name, avatar, bio, city, body_weight_kg, sex,
             token, now_iso()),
        )
    user = get_user(handle)
    return user  # type: ignore[return-value]


def user_by_token(token: str) -> Optional[Dict[str, Any]]:
    """Resolve a bearer token to its owner. Constant-time compare via the index."""
    if not token:
        return None
    with connect() as conn:
        row = conn.execute("SELECT * FROM users WHERE token = ?", (token,)).fetchone()
    return dict(row) if row else None


def session_owner_id(session_id: str) -> Optional[str]:
    with connect() as conn:
        row = conn.execute(
            "SELECT user_id FROM sessions WHERE id = ?", (session_id,)
        ).fetchone()
    return row["user_id"] if row else None


def wipe_everything() -> None:
    """Drop every row in every table. Media files are the caller's problem."""
    init_db()
    with connect() as conn:
        for table in (
            "drinks", "photos", "cheers", "comments", "sessions",
            "crew_members", "crews", "challenge_entries", "follows",
            "venues", "users",
        ):
            conn.execute(f"DELETE FROM {table}")


def get_user(handle: str) -> Optional[Dict[str, Any]]:
    with connect() as conn:
        row = conn.execute("SELECT * FROM users WHERE handle = ?", (handle,)).fetchone()
    return dict(row) if row else None


def get_user_by_id(user_id: str) -> Optional[Dict[str, Any]]:
    with connect() as conn:
        row = conn.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    return dict(row) if row else None


def update_user(handle: str, fields: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    allowed = {"display_name", "avatar", "bio", "city", "body_weight_kg", "sex"}
    updates = {k: v for k, v in fields.items() if k in allowed and v is not None}
    if updates:
        assignments = ", ".join(f"{k} = ?" for k in updates)
        with connect() as conn:
            conn.execute(
                f"UPDATE users SET {assignments} WHERE handle = ?",
                (*updates.values(), handle),
            )
    return get_user(handle)


def list_users(exclude_handle: Optional[str] = None) -> List[Dict[str, Any]]:
    with connect() as conn:
        rows = conn.execute("SELECT * FROM users ORDER BY display_name").fetchall()
    users = [dict(r) for r in rows]
    if exclude_handle:
        users = [u for u in users if u["handle"] != exclude_handle]
    return users


def follow(follower_id: str, followee_id: str) -> None:
    if follower_id == followee_id:
        return
    with connect() as conn:
        conn.execute(
            "INSERT OR IGNORE INTO follows (follower_id, followee_id, created_at) VALUES (?, ?, ?)",
            (follower_id, followee_id, now_iso()),
        )


def unfollow(follower_id: str, followee_id: str) -> None:
    with connect() as conn:
        conn.execute(
            "DELETE FROM follows WHERE follower_id = ? AND followee_id = ?",
            (follower_id, followee_id),
        )


def following_ids(user_id: str) -> List[str]:
    with connect() as conn:
        rows = conn.execute(
            "SELECT followee_id FROM follows WHERE follower_id = ?", (user_id,)
        ).fetchall()
    return [r["followee_id"] for r in rows]


def follower_ids(user_id: str) -> List[str]:
    with connect() as conn:
        rows = conn.execute(
            "SELECT follower_id FROM follows WHERE followee_id = ?", (user_id,)
        ).fetchall()
    return [r["follower_id"] for r in rows]


# --- Venues -------------------------------------------------------------------


def upsert_venue(
    name: str,
    kind: str = "bar",
    city: str = "",
    emoji: str = "",
    lat: Optional[float] = None,
    lng: Optional[float] = None,
) -> Dict[str, Any]:
    with connect() as conn:
        row = conn.execute(
            "SELECT * FROM venues WHERE lower(name) = lower(?)", (name,)
        ).fetchone()
        if row:
            return dict(row)
        venue_id = new_id()
        conn.execute(
            "INSERT INTO venues (id, name, kind, city, emoji, lat, lng) VALUES (?, ?, ?, ?, ?, ?, ?)",
            (venue_id, name, kind, city, emoji, lat, lng),
        )
        row = conn.execute("SELECT * FROM venues WHERE id = ?", (venue_id,)).fetchone()
    return dict(row)


def get_venue(venue_id: str) -> Optional[Dict[str, Any]]:
    with connect() as conn:
        row = conn.execute("SELECT * FROM venues WHERE id = ?", (venue_id,)).fetchone()
    return dict(row) if row else None


def list_venues() -> List[Dict[str, Any]]:
    with connect() as conn:
        rows = conn.execute(
            """SELECT v.*,
                      (SELECT COUNT(DISTINCT s.user_id)
                         FROM drinks d JOIN sessions s ON s.id = d.session_id
                        WHERE d.venue_id = v.id) AS visitors,
                      (SELECT COUNT(*) FROM drinks d WHERE d.venue_id = v.id) AS pours
                 FROM venues v
             ORDER BY pours DESC, v.name"""
        ).fetchall()
    return [dict(r) for r in rows]


def venue_leaderboard(venue_id: str, limit: int = 25) -> List[Dict[str, Any]]:
    """Who has put the most through a given venue. Strava's segment board."""
    with connect() as conn:
        rows = conn.execute(
            """SELECT u.handle, u.display_name, u.avatar,
                      ROUND(SUM(d.units), 2) AS units,
                      COUNT(d.id) AS pours,
                      COUNT(DISTINCT d.session_id) AS visits
                 FROM drinks d
                 JOIN sessions s ON s.id = d.session_id
                 JOIN users u ON u.id = s.user_id
                WHERE d.venue_id = ?
             GROUP BY u.id
             ORDER BY units DESC
                LIMIT ?""",
            (venue_id, limit),
        ).fetchall()
    return [dict(r) for r in rows]


# --- Sessions -----------------------------------------------------------------


def create_session(
    user_id: str,
    title: str,
    note: str = "",
    vibe: str = "",
    city: str = "",
    started_at: Optional[str] = None,
    visibility: str = "everyone",
) -> str:
    session_id = new_id()
    with connect() as conn:
        conn.execute(
            """INSERT INTO sessions (id, user_id, title, note, vibe, started_at,
                                     ended_at, city, visibility, coach_take, created_at)
               VALUES (?, ?, ?, ?, ?, ?, NULL, ?, ?, NULL, ?)""",
            (
                session_id,
                user_id,
                title,
                note,
                vibe,
                started_at or now_iso(),
                city,
                visibility,
                now_iso(),
            ),
        )
    return session_id


def update_session(session_id: str, fields: Dict[str, Any]) -> None:
    allowed = {"title", "note", "vibe", "ended_at", "city", "visibility", "coach_take"}
    updates = {k: v for k, v in fields.items() if k in allowed and v is not None}
    if not updates:
        return
    assignments = ", ".join(f"{k} = ?" for k in updates)
    with connect() as conn:
        conn.execute(
            f"UPDATE sessions SET {assignments} WHERE id = ?",
            (*updates.values(), session_id),
        )


def delete_session(session_id: str) -> None:
    with connect() as conn:
        conn.execute("DELETE FROM drinks WHERE session_id = ?", (session_id,))
        conn.execute("DELETE FROM cheers WHERE session_id = ?", (session_id,))
        conn.execute("DELETE FROM comments WHERE session_id = ?", (session_id,))
        conn.execute("DELETE FROM sessions WHERE id = ?", (session_id,))


def add_drink(
    session_id: str,
    name: str,
    category: str,
    volume_ml: float,
    abv: float,
    venue_name: Optional[str] = None,
    city: str = "",
    price: Optional[float] = None,
    rating: Optional[int] = None,
    logged_at: Optional[str] = None,
) -> Dict[str, Any]:
    venue_id = None
    if venue_name:
        venue = upsert_venue(venue_name, city=city, emoji=CATEGORY_BY_ID.get(category, {}).get("emoji", ""))
        venue_id = venue["id"]

    drink_id = new_id()
    units = standard_drinks(volume_ml, abv)
    grams = round(ethanol_grams(volume_ml, abv), 3)
    with connect() as conn:
        conn.execute(
            """INSERT INTO drinks (id, session_id, name, category, volume_ml, abv,
                                   units, grams, venue_id, price, rating, logged_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (
                drink_id,
                session_id,
                name,
                category,
                volume_ml,
                abv,
                units,
                grams,
                venue_id,
                price,
                rating,
                logged_at or now_iso(),
            ),
        )
        row = conn.execute("SELECT * FROM drinks WHERE id = ?", (drink_id,)).fetchone()
    return _shape_drink(dict(row))


def remove_drink(drink_id: str) -> None:
    with connect() as conn:
        conn.execute("DELETE FROM drinks WHERE id = ?", (drink_id,))


def _shape_drink(row: Dict[str, Any]) -> Dict[str, Any]:
    category = CATEGORY_BY_ID.get(row["category"], CATEGORY_BY_ID["beer"])
    venue = get_venue(row["venue_id"]) if row.get("venue_id") else None
    return {
        "id": row["id"],
        "session_id": row["session_id"],
        "name": row["name"],
        "category": row["category"],
        "emoji": category["emoji"],
        "tint": category["tint"],
        "volume_ml": row["volume_ml"],
        "abv": row["abv"],
        "units": row["units"],
        "grams": row["grams"],
        "venue": venue["name"] if venue else None,
        "venue_id": row.get("venue_id"),
        "price": row.get("price"),
        "rating": row.get("rating"),
        "logged_at": row["logged_at"],
    }


def session_drinks(session_id: str) -> List[Dict[str, Any]]:
    with connect() as conn:
        rows = conn.execute(
            "SELECT * FROM drinks WHERE session_id = ? ORDER BY logged_at", (session_id,)
        ).fetchall()
    return [_shape_drink(dict(r)) for r in rows]


def cheer(session_id: str, user_id: str) -> None:
    with connect() as conn:
        conn.execute(
            "INSERT OR IGNORE INTO cheers (session_id, user_id, created_at) VALUES (?, ?, ?)",
            (session_id, user_id, now_iso()),
        )


def uncheer(session_id: str, user_id: str) -> None:
    with connect() as conn:
        conn.execute(
            "DELETE FROM cheers WHERE session_id = ? AND user_id = ?", (session_id, user_id)
        )


def add_comment(session_id: str, user_id: str, body: str) -> Dict[str, Any]:
    comment_id = new_id()
    with connect() as conn:
        conn.execute(
            "INSERT INTO comments (id, session_id, user_id, body, created_at) VALUES (?, ?, ?, ?, ?)",
            (comment_id, session_id, user_id, body, now_iso()),
        )
    return session_comments(session_id)[-1]


def session_comments(session_id: str) -> List[Dict[str, Any]]:
    with connect() as conn:
        rows = conn.execute(
            """SELECT c.id, c.body, c.created_at, u.handle, u.display_name, u.avatar
                 FROM comments c JOIN users u ON u.id = c.user_id
                WHERE c.session_id = ?
             ORDER BY c.created_at""",
            (session_id,),
        ).fetchall()
    return [dict(r) for r in rows]


# --- Photos -------------------------------------------------------------------


def add_session_photo(
    session_id: str, filename: str, url: str, width: int, height: int, caption: str = ""
) -> Dict[str, Any]:
    photo_id = new_id()
    with connect() as conn:
        conn.execute(
            """INSERT INTO photos (id, session_id, filename, url, width, height,
                                   caption, created_at)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?)""",
            (photo_id, session_id, filename, url, width, height, caption, now_iso()),
        )
        row = conn.execute("SELECT * FROM photos WHERE id = ?", (photo_id,)).fetchone()
    return dict(row)


def session_photos(session_id: str) -> List[Dict[str, Any]]:
    with connect() as conn:
        rows = conn.execute(
            "SELECT * FROM photos WHERE session_id = ? ORDER BY created_at", (session_id,)
        ).fetchall()
    return [dict(r) for r in rows]


def get_photo(photo_id: str) -> Optional[Dict[str, Any]]:
    with connect() as conn:
        row = conn.execute("SELECT * FROM photos WHERE id = ?", (photo_id,)).fetchone()
    return dict(row) if row else None


def remove_photo(photo_id: str) -> Optional[str]:
    """Deletes the row and hands back the filename so the caller can unlink it."""
    photo = get_photo(photo_id)
    if not photo:
        return None
    with connect() as conn:
        conn.execute("DELETE FROM photos WHERE id = ?", (photo_id,))
    return photo["filename"]


def set_user_photo(handle: str, filename: Optional[str]) -> Optional[str]:
    """Sets (or clears) an athlete's photo. Returns the previous filename."""
    with connect() as conn:
        row = conn.execute("SELECT photo FROM users WHERE handle = ?", (handle,)).fetchone()
        previous = row["photo"] if row else None
        conn.execute("UPDATE users SET photo = ? WHERE handle = ?", (filename, handle))
    return previous


def _photo_url(user: Dict[str, Any]) -> Optional[str]:
    photo = user.get("photo")
    return f"/media/{photo}" if photo else None


# --- Session shaping ----------------------------------------------------------


def build_session(session_id: str, viewer_id: Optional[str] = None) -> Optional[Dict[str, Any]]:
    """A session with everything the feed card and detail screen need."""
    with connect() as conn:
        row = conn.execute("SELECT * FROM sessions WHERE id = ?", (session_id,)).fetchone()
        if not row:
            return None
        session = dict(row)
        cheer_rows = conn.execute(
            """SELECT u.handle, u.display_name, u.avatar
                 FROM cheers c JOIN users u ON u.id = c.user_id
                WHERE c.session_id = ? ORDER BY c.created_at DESC""",
            (session_id,),
        ).fetchall()
        comment_count = conn.execute(
            "SELECT COUNT(*) AS n FROM comments WHERE session_id = ?", (session_id,)
        ).fetchone()["n"]

    user = get_user_by_id(session["user_id"]) or {}
    drinks = session_drinks(session_id)

    started = parse_iso(session["started_at"])
    ended = parse_iso(session["ended_at"])
    reference_end = ended or datetime.now(timezone.utc)
    duration_minutes = 0.0
    if started:
        duration_minutes = max((reference_end - started).total_seconds() / 60.0, 0.0)

    alcoholic = [d for d in drinks if d["abv"] > 0]
    total_units = round(sum(d["units"] for d in drinks), 2)
    total_grams = sum(d["grams"] for d in drinks)
    total_spend = round(sum(d["price"] or 0.0 for d in drinks), 2)

    venue_ids = [d["venue_id"] for d in drinks if d["venue_id"]]
    venue_names: List[str] = []
    stops: List[Dict[str, Any]] = []
    for d in drinks:
        if d["venue"] and d["venue"] not in venue_names:
            venue_names.append(d["venue"])
            venue = get_venue(d["venue_id"]) if d["venue_id"] else None
            stops.append(
                {
                    "order": len(stops) + 1,
                    "id": d["venue_id"],
                    "name": d["venue"],
                    "kind": (venue or {}).get("kind", "bar"),
                    "lat": (venue or {}).get("lat"),
                    "lng": (venue or {}).get("lng"),
                    "arrived_at": d["logged_at"],
                    "pours": 0,
                }
            )
        for stop in stops:
            if stop["name"] == d["venue"]:
                stop["pours"] += 1

    shots = len([d for d in drinks if d["category"] == "shot"])
    waters = len([d for d in drinks if d["category"] in ("water", "soft")])

    latest_hour = None
    if drinks:
        last_dt = parse_iso(drinks[-1]["logged_at"])
        if last_dt:
            latest_hour = last_dt.hour

    bac = peak_bac(
        total_grams,
        duration_minutes / 60.0,
        user.get("body_weight_kg", 75.0),
        user.get("sex", "unspecified"),
    )
    score = chaos_score(total_units, duration_minutes, len(set(venue_ids)), latest_hour, shots, waters)

    ratings = [d["rating"] for d in drinks if d["rating"]]

    return {
        "id": session["id"],
        "title": session["title"],
        "note": session["note"],
        "vibe": session["vibe"] or "\U0001f37b",
        "started_at": session["started_at"],
        "ended_at": session["ended_at"],
        "is_live": session["ended_at"] is None,
        "city": session["city"],
        "visibility": session["visibility"],
        "coach_take": session["coach_take"],
        "user": {
            "handle": user.get("handle", ""),
            "display_name": user.get("display_name", ""),
            "avatar": user.get("avatar", "\U0001f37b"),
            "city": user.get("city", ""),
            "photo_url": _photo_url(user),
        },
        "photos": session_photos(session_id),
        "drinks": drinks,
        "drink_count": len(drinks),
        "alcoholic_count": len(alcoholic),
        "total_units": total_units,
        "total_volume_ml": round(sum(d["volume_ml"] for d in drinks), 1),
        "total_spend": total_spend,
        "duration_minutes": round(duration_minutes, 1),
        "pace_units_per_hour": round(total_units / max(duration_minutes / 60.0, 0.25), 2),
        "venues": venue_names,
        "venue_stops": stops,
        "venue_count": len(venue_names),
        "peak_bac": bac,
        "chaos_score": score,
        "chaos_band": chaos_band(score),
        "avg_rating": round(sum(ratings) / len(ratings), 1) if ratings else None,
        "cheers": [dict(r) for r in cheer_rows],
        "cheer_count": len(cheer_rows),
        "comment_count": comment_count,
        "viewer_cheered": any(
            r["handle"] == (get_user_by_id(viewer_id) or {}).get("handle")
            for r in cheer_rows
        )
        if viewer_id
        else False,
        "bac_curve": _bac_curve(drinks, started, user),
    }


def _bac_curve(
    drinks: List[Dict[str, Any]], started: Optional[datetime], user: Dict[str, Any]
) -> List[Dict[str, float]]:
    """Sampled BAC over the session, so the client can draw a squiggle."""
    if not drinks or not started:
        return []
    last = parse_iso(drinks[-1]["logged_at"]) or started
    end = max(last + timedelta(hours=2), started + timedelta(hours=1))
    span_minutes = (end - started).total_seconds() / 60.0
    steps = 40
    weight = user.get("body_weight_kg", 75.0)
    sex = user.get("sex", "unspecified")

    curve: List[Dict[str, float]] = []
    for i in range(steps + 1):
        t = started + timedelta(minutes=span_minutes * i / steps)
        consumed = sum(
            d["grams"] for d in drinks if (parse_iso(d["logged_at"]) or started) <= t
        )
        hours = (t - started).total_seconds() / 3600.0
        curve.append(
            {
                "minute": round(span_minutes * i / steps, 1),
                "bac": peak_bac(consumed, hours, weight, sex),
            }
        )
    return curve


# --- Feed ---------------------------------------------------------------------


def feed(viewer_id: Optional[str], scope: str = "following", limit: int = 40) -> List[Dict[str, Any]]:
    """scope: following | everyone | mine"""
    with connect() as conn:
        if scope == "mine" and viewer_id:
            rows = conn.execute(
                "SELECT id FROM sessions WHERE user_id = ? ORDER BY started_at DESC LIMIT ?",
                (viewer_id, limit),
            ).fetchall()
        elif scope == "following" and viewer_id:
            ids = following_ids(viewer_id) + [viewer_id]
            placeholders = ",".join("?" for _ in ids)
            rows = conn.execute(
                f"""SELECT id FROM sessions
                     WHERE user_id IN ({placeholders}) AND visibility != 'private'
                  ORDER BY started_at DESC LIMIT ?""",
                (*ids, limit),
            ).fetchall()
        else:
            rows = conn.execute(
                """SELECT id FROM sessions WHERE visibility = 'everyone'
                ORDER BY started_at DESC LIMIT ?""",
                (limit,),
            ).fetchall()

    sessions = [build_session(r["id"], viewer_id) for r in rows]
    return [s for s in sessions if s]


# --- Stats --------------------------------------------------------------------


def user_sessions(user_id: str) -> List[Dict[str, Any]]:
    with connect() as conn:
        rows = conn.execute(
            "SELECT id FROM sessions WHERE user_id = ? ORDER BY started_at DESC", (user_id,)
        ).fetchall()
    return [s for s in (build_session(r["id"]) for r in rows) if s]


def user_stats(user_id: str) -> Dict[str, Any]:
    sessions = user_sessions(user_id)
    now = datetime.now(timezone.utc)

    def within(days: int) -> List[Dict[str, Any]]:
        cutoff = now - timedelta(days=days)
        return [s for s in sessions if (parse_iso(s["started_at"]) or now) >= cutoff]

    week = within(7)
    month = within(30)
    year = within(365)

    all_drinks = [d for s in sessions for d in s["drinks"]]
    by_category: Dict[str, Dict[str, Any]] = {}
    for d in all_drinks:
        bucket = by_category.setdefault(
            d["category"], {"category": d["category"], "emoji": d["emoji"], "tint": d["tint"], "count": 0, "units": 0.0}
        )
        bucket["count"] += 1
        bucket["units"] = round(bucket["units"] + d["units"], 2)

    venues: Dict[str, int] = {}
    for d in all_drinks:
        if d["venue"]:
            venues[d["venue"]] = venues.get(d["venue"], 0) + 1

    cheers_received = sum(s["cheer_count"] for s in sessions)

    return {
        "sessions": len(sessions),
        "total_units": round(sum(s["total_units"] for s in sessions), 2),
        "total_drinks": len(all_drinks),
        "total_spend": round(sum(s["total_spend"] for s in sessions), 2),
        "cheers_received": cheers_received,
        "week": _period_summary(week),
        "month": _period_summary(month),
        "year": _period_summary(year),
        "by_category": sorted(by_category.values(), key=lambda b: -b["units"]),
        "top_venues": sorted(
            [{"name": k, "pours": v} for k, v in venues.items()], key=lambda v: -v["pours"]
        )[:8],
        "records": _personal_records(sessions),
        "week_grid": _week_grid(sessions),
        "week_streak": _week_streak(sessions),
        "followers": len(follower_ids(user_id)),
        "following": len(following_ids(user_id)),
    }


def _period_summary(sessions: List[Dict[str, Any]]) -> Dict[str, Any]:
    return {
        "sessions": len(sessions),
        "units": round(sum(s["total_units"] for s in sessions), 2),
        "drinks": sum(s["drink_count"] for s in sessions),
        "spend": round(sum(s["total_spend"] for s in sessions), 2),
        "venues": len({v for s in sessions for v in s["venues"]}),
        "avg_chaos": round(sum(s["chaos_score"] for s in sessions) / len(sessions), 1)
        if sessions
        else 0.0,
    }


def _personal_records(sessions: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Strava calls them PRs. Here they are Personal Rounds."""
    if not sessions:
        return []
    records = []

    biggest = max(sessions, key=lambda s: s["total_units"])
    records.append(
        {
            "id": "most_units",
            "label": "Biggest night",
            "emoji": "\U0001f30b",
            "value": f"{biggest['total_units']} units",
            "session_id": biggest["id"],
            "session_title": biggest["title"],
        }
    )

    longest = max(sessions, key=lambda s: s["duration_minutes"])
    records.append(
        {
            "id": "longest",
            "label": "Longest session",
            "emoji": "\U000023f1",
            "value": f"{int(longest['duration_minutes'] // 60)}h {int(longest['duration_minutes'] % 60)}m",
            "session_id": longest["id"],
            "session_title": longest["title"],
        }
    )

    crawl = max(sessions, key=lambda s: s["venue_count"])
    records.append(
        {
            "id": "most_venues",
            "label": "Longest crawl",
            "emoji": "\U0001f5fa",
            "value": f"{crawl['venue_count']} venues",
            "session_id": crawl["id"],
            "session_title": crawl["title"],
        }
    )

    chaos = max(sessions, key=lambda s: s["chaos_score"])
    records.append(
        {
            "id": "max_chaos",
            "label": "Peak chaos",
            "emoji": "\U0001f300",
            "value": f"{chaos['chaos_score']}/100",
            "session_id": chaos["id"],
            "session_title": chaos["title"],
        }
    )

    priciest = max(sessions, key=lambda s: s["total_spend"])
    if priciest["total_spend"] > 0:
        records.append(
            {
                "id": "most_spend",
                "label": "Heaviest bill",
                "emoji": "\U0001f4b8",
                "value": f"{priciest['total_spend']:.2f}",
                "session_id": priciest["id"],
                "session_title": priciest["title"],
            }
        )

    return records


def _week_grid(sessions: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    """Twelve weeks of units, for the little bar chart on the profile."""
    now = datetime.now(timezone.utc)
    grid = []
    for offset in range(11, -1, -1):
        start = now - timedelta(days=now.weekday() + offset * 7)
        start = start.replace(hour=0, minute=0, second=0, microsecond=0)
        end = start + timedelta(days=7)
        in_week = [
            s
            for s in sessions
            if start <= (parse_iso(s["started_at"]) or now) < end
        ]
        grid.append(
            {
                "week_start": start.date().isoformat(),
                "units": round(sum(s["total_units"] for s in in_week), 2),
                "sessions": len(in_week),
            }
        )
    return grid


def _week_streak(sessions: List[Dict[str, Any]]) -> int:
    """Consecutive weeks with at least one session, counting back from this week."""
    if not sessions:
        return 0
    now = datetime.now(timezone.utc)
    this_monday = (now - timedelta(days=now.weekday())).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    streak = 0
    offset = 0
    while offset < 260:
        start = this_monday - timedelta(days=offset * 7)
        end = start + timedelta(days=7)
        hit = any(start <= (parse_iso(s["started_at"]) or now) < end for s in sessions)
        if hit:
            streak += 1
        elif offset > 0:
            break
        offset += 1
    return streak


# --- Badges -------------------------------------------------------------------


def compute_badges(user_id: str) -> List[Dict[str, Any]]:
    sessions = user_sessions(user_id)
    all_drinks = [d for s in sessions for d in s["drinks"]]

    def cat_count(cat: str) -> int:
        return len([d for d in all_drinks if d["category"] == cat])

    logged_after_3am = 0
    for d in all_drinks:
        dt = parse_iso(d["logged_at"])
        if dt and 3 <= dt.hour < 6:
            logged_after_3am += 1

    facts = {
        "sessions": len(sessions),
        "venues": len({v for s in sessions for v in s["venues"]}),
        "max_venues_in_session": max((s["venue_count"] for s in sessions), default=0),
        "wine_drinks": cat_count("wine"),
        "beer_drinks": cat_count("beer"),
        "cocktail_drinks": cat_count("cocktail"),
        "sessions_with_water": len(
            [s for s in sessions if any(d["category"] == "water" for d in s["drinks"])]
        ),
        "sober_sessions": len([s for s in sessions if s["total_units"] == 0 and s["drink_count"] > 0]),
        "logged_after_3am": logged_after_3am,
        "cheers_received": sum(s["cheer_count"] for s in sessions),
        "max_chaos": max((s["chaos_score"] for s in sessions), default=0),
        "week_streak": _week_streak(sessions),
        "total_units": round(sum(s["total_units"] for s in sessions), 2),
    }

    earned = []
    for badge in BADGES:
        key, _op, threshold = badge["rule"].split(" ")
        value = facts.get(key, 0)
        target = float(threshold)
        earned.append(
            {
                **{k: badge[k] for k in ("id", "name", "emoji", "description")},
                "earned": value >= target,
                "progress": min(round(value / target, 3), 1.0) if target else 0.0,
                "value": value,
                "target": target,
            }
        )
    return earned


# --- Crews --------------------------------------------------------------------


def create_crew(name: str, emoji: str, description: str, city: str = "") -> Dict[str, Any]:
    crew_id = new_id()
    with connect() as conn:
        conn.execute(
            "INSERT INTO crews (id, name, emoji, description, city, created_at) VALUES (?, ?, ?, ?, ?, ?)",
            (crew_id, name, emoji, description, city, now_iso()),
        )
    return get_crew(crew_id)  # type: ignore[return-value]


def get_crew(crew_id: str) -> Optional[Dict[str, Any]]:
    with connect() as conn:
        row = conn.execute("SELECT * FROM crews WHERE id = ?", (crew_id,)).fetchone()
        if not row:
            return None
        members = conn.execute(
            """SELECT u.handle, u.display_name, u.avatar, u.id
                 FROM crew_members m JOIN users u ON u.id = m.user_id
                WHERE m.crew_id = ?""",
            (crew_id,),
        ).fetchall()

    crew = dict(row)
    member_list = [dict(m) for m in members]
    board = []
    for member in member_list:
        stats = user_stats(member["id"])
        board.append(
            {
                "handle": member["handle"],
                "display_name": member["display_name"],
                "avatar": member["avatar"],
                "units": stats["month"]["units"],
                "sessions": stats["month"]["sessions"],
            }
        )
    board.sort(key=lambda b: -b["units"])

    crew["members"] = [{k: m[k] for k in ("handle", "display_name", "avatar")} for m in member_list]
    crew["member_count"] = len(member_list)
    crew["leaderboard"] = board
    return crew


def list_crews(viewer_id: Optional[str] = None) -> List[Dict[str, Any]]:
    with connect() as conn:
        rows = conn.execute("SELECT id FROM crews ORDER BY name").fetchall()
    crews = []
    for r in rows:
        crew = get_crew(r["id"])
        if crew:
            crew["joined"] = bool(
                viewer_id and any(m["handle"] == (get_user_by_id(viewer_id) or {}).get("handle") for m in crew["members"])
            )
            crews.append(crew)
    return crews


def join_crew(crew_id: str, user_id: str) -> None:
    with connect() as conn:
        conn.execute(
            "INSERT OR IGNORE INTO crew_members (crew_id, user_id, joined_at) VALUES (?, ?, ?)",
            (crew_id, user_id, now_iso()),
        )


def leave_crew(crew_id: str, user_id: str) -> None:
    with connect() as conn:
        conn.execute(
            "DELETE FROM crew_members WHERE crew_id = ? AND user_id = ?", (crew_id, user_id)
        )


# --- Challenges ---------------------------------------------------------------


def join_challenge(challenge_id: str, user_id: str) -> None:
    with connect() as conn:
        conn.execute(
            "INSERT OR IGNORE INTO challenge_entries (challenge_id, user_id, joined_at) VALUES (?, ?, ?)",
            (challenge_id, user_id, now_iso()),
        )


def leave_challenge(challenge_id: str, user_id: str) -> None:
    with connect() as conn:
        conn.execute(
            "DELETE FROM challenge_entries WHERE challenge_id = ? AND user_id = ?",
            (challenge_id, user_id),
        )


def _challenge_progress(challenge: Dict[str, Any], user_id: str) -> float:
    cutoff = datetime.now(timezone.utc) - timedelta(days=challenge["period_days"])
    sessions = [
        s for s in user_sessions(user_id) if (parse_iso(s["started_at"]) or cutoff) >= cutoff
    ]
    metric = challenge["metric"]
    if metric == "sessions":
        return float(len(sessions))
    if metric == "units":
        return round(sum(s["total_units"] for s in sessions), 2)
    if metric == "venues":
        return float(len({v for s in sessions for v in s["venues"]}))
    if metric == "water":
        return float(
            len([d for s in sessions for d in s["drinks"] if d["category"] == "water"])
        )
    if metric == "sober_sessions":
        return float(len([s for s in sessions if s["total_units"] == 0 and s["drink_count"] > 0]))
    return 0.0


def list_challenges(viewer_id: Optional[str]) -> List[Dict[str, Any]]:
    with connect() as conn:
        joined_rows = conn.execute(
            "SELECT challenge_id FROM challenge_entries WHERE user_id = ?", (viewer_id or "",)
        ).fetchall()
        counts = {
            r["challenge_id"]: r["n"]
            for r in conn.execute(
                "SELECT challenge_id, COUNT(*) AS n FROM challenge_entries GROUP BY challenge_id"
            ).fetchall()
        }
    joined = {r["challenge_id"] for r in joined_rows}

    out = []
    for challenge in CHALLENGES:
        value = _challenge_progress(challenge, viewer_id) if viewer_id else 0.0
        out.append(
            {
                **challenge,
                "joined": challenge["id"] in joined,
                "participants": counts.get(challenge["id"], 0),
                "value": value,
                "progress": min(round(value / challenge["target"], 3), 1.0),
                "complete": value >= challenge["target"],
            }
        )
    return out


def challenge_leaderboard(challenge_id: str, limit: int = 25) -> List[Dict[str, Any]]:
    challenge = CHALLENGE_BY_ID.get(challenge_id)
    if not challenge:
        return []
    with connect() as conn:
        rows = conn.execute(
            """SELECT u.id, u.handle, u.display_name, u.avatar
                 FROM challenge_entries e JOIN users u ON u.id = e.user_id
                WHERE e.challenge_id = ?""",
            (challenge_id,),
        ).fetchall()
    board = []
    for r in rows:
        value = _challenge_progress(challenge, r["id"])
        board.append(
            {
                "handle": r["handle"],
                "display_name": r["display_name"],
                "avatar": r["avatar"],
                "value": value,
                "progress": min(round(value / challenge["target"], 3), 1.0),
            }
        )
    board.sort(key=lambda b: -b["value"])
    return board[:limit]


# --- Global leaderboard -------------------------------------------------------


def global_leaderboard(period_days: int = 7, metric: str = "units", limit: int = 25) -> List[Dict[str, Any]]:
    cutoff = datetime.now(timezone.utc) - timedelta(days=period_days)
    board = []
    for user in list_users():
        sessions = [
            s
            for s in user_sessions(user["id"])
            if (parse_iso(s["started_at"]) or cutoff) >= cutoff
        ]
        if not sessions:
            continue
        if metric == "sessions":
            value = float(len(sessions))
        elif metric == "venues":
            value = float(len({v for s in sessions for v in s["venues"]}))
        elif metric == "chaos":
            value = round(max(s["chaos_score"] for s in sessions), 1)
        else:
            value = round(sum(s["total_units"] for s in sessions), 2)
        board.append(
            {
                "handle": user["handle"],
                "display_name": user["display_name"],
                "avatar": user["avatar"],
                "city": user["city"],
                "value": value,
                "sessions": len(sessions),
            }
        )
    board.sort(key=lambda b: -b["value"])
    for i, entry in enumerate(board, start=1):
        entry["rank"] = i
    return board[:limit]
