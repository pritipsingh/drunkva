"""Demo data for Drunkva.

A feed with nobody in it is not a feed, so a fresh database gets a cast, a city
full of venues and eight weeks of history. Deterministic: the same seed every
time, so screenshots do not drift.

Run standalone to reset:
    ../.venv/bin/python seed.py --reset
"""

import random
import sys
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List

import db
from config import DB_PATH, PRESET_BY_ID

RNG = random.Random(1904)

# The local athlete. The iOS client signs in as this handle by default.
ME = {
    "handle": "you",
    "display_name": "You",
    "avatar": "\U0001f47e",
    "bio": "Here for the segments, staying for the espresso martinis.",
    "city": "London",
    "body_weight_kg": 72.0,
}

CAST: List[Dict[str, Any]] = [
    {
        "handle": "marge",
        "display_name": "Margot Yeung",
        "avatar": "\U0001f984",
        "bio": "Negroni maximalist. Will start a round you did not ask for.",
        "city": "London",
        "body_weight_kg": 61.0,
    },
    {
        "handle": "dev",
        "display_name": "Dev Rahman",
        "avatar": "\U0001f9d1‍\U0001f680",
        "bio": "Two pints and a strong opinion about the night bus.",
        "city": "London",
        "body_weight_kg": 84.0,
    },
    {
        "handle": "kass",
        "display_name": "Kassandra Ellis",
        "avatar": "\U0001f52e",
        "bio": "Natural wine only. I will explain why, at length.",
        "city": "Lisbon",
        "body_weight_kg": 58.0,
    },
    {
        "handle": "obi",
        "display_name": "Obi Nnamdi",
        "avatar": "\U0001f3b7",
        "bio": "Dry-ish. Mocktails count and I will die on this hill.",
        "city": "Berlin",
        "body_weight_kg": 90.0,
    },
    {
        "handle": "flo",
        "display_name": "Flo Bergstrom",
        "avatar": "\U0001f30a",
        "bio": "Sea swim, sauna, one beer. In that order, always.",
        "city": "Stockholm",
        "body_weight_kg": 68.0,
    },
    {
        "handle": "tomas",
        "display_name": "Tomas Vidal",
        "avatar": "\U0001f3c1",
        "bio": "Personal round: nine venues, one night, zero regrets logged.",
        "city": "Barcelona",
        "body_weight_kg": 77.0,
    },
]

VENUES = [
    ("The Fainting Goat", "pub", "London", 51.5245, -0.0796),
    ("Neon Church", "cocktail bar", "London", 51.5133, -0.0886),
    ("Wet Paint", "wine bar", "London", 51.5390, -0.1426),
    ("Basement Tapes", "club", "London", 51.5178, -0.0728),
    ("The Long Wednesday", "pub", "London", 51.5074, -0.1278),
    ("Cafe Cascade", "cafe", "Lisbon", 38.7223, -9.1393),
    ("Bar Vermut", "wine bar", "Barcelona", 41.3874, 2.1686),
    ("Kellerloch", "club", "Berlin", 52.5200, 13.4050),
    ("Bastu Bar", "pub", "Stockholm", 59.3293, 18.0686),
    ("The Second Wind", "pub", "London", 51.5432, -0.1010),
]

CREWS = [
    ("Thursday Club", "\U0001f37b", "One night a week, no negotiation.", "London", ["you", "marge", "dev", "tomas"]),
    ("Soft Launch", "\U0001f9c3", "Low and no. Mostly. Sometimes.", "Berlin", ["obi", "flo", "you"]),
    ("Natural Selection", "\U0001f347", "Orange wine and unsolicited tasting notes.", "Lisbon", ["kass", "marge"]),
]

TITLES = [
    "Thursday Evening Pints",
    "Recovery Spritz",
    "Long Slow Distance Wine",
    "Midnight Tequila Intervals",
    "Negative Split Negronis",
    "Base Miles at the Goat",
    "Sprint Finish",
    "Tempo Session",
    "Zone 2 Lager",
    "Taper Week",
    "Brick Session: Dinner Then Dancing",
    "Fartlek Friday",
    "Two Beers, No Notes",
    "The Long Wednesday",
    "Recovery Run to the Kebab Shop",
]

NOTES = [
    "Started as one drink after work.",
    "Someone's leaving do. Not sure whose.",
    "Purely to discuss a business idea. No business was discussed.",
    "Turned out the quiz was cancelled. We stayed anyway.",
    "Dry night. Mocktails were genuinely good.",
    "Went for the food. Stayed for the jukebox.",
    "",
]

VIBES = ["\U0001f37b", "\U0001f30c", "\U0001f52e", "\U0001f31a", "\U0001f3b7", "\U0001f379", "\U0001f9ca"]

COMMENTS = [
    "the espresso martini at 1am was a choice",
    "chaos score does not lie",
    "absolute scenes, was not invited, noted",
    "you logged a water. character growth",
    "four venues on a school night is a personality disorder",
    "this is the most athletic thing you have done all year",
    "explain the 2am shot to the group please",
    "hydrate, coward",
    "genuinely a beautiful pace curve",
]

# Which presets each character reaches for, so people have a recognisable habit.
HABITS = {
    "you": ["pint_lager", "craft_ipa", "espresso_martini", "gin_tonic", "pint_water", "tequila_shot"],
    "marge": ["negroni", "red_wine", "prosecco", "espresso_martini", "pint_water"],
    "dev": ["pint_lager", "pint_lager", "half_pint", "jager", "pint_water"],
    "kass": ["red_wine", "white_wine", "prosecco", "red_wine"],
    "obi": ["mocktail", "mocktail", "hard_seltzer", "pint_water"],
    "flo": ["craft_ipa", "pint_water", "half_pint"],
    "tomas": ["gin_tonic", "margarita", "tequila_shot", "cider_pint", "espresso_martini", "pint_water"],
}

CITY_VENUES = {
    "London": ["The Fainting Goat", "Neon Church", "Wet Paint", "Basement Tapes", "The Long Wednesday", "The Second Wind"],
    "Lisbon": ["Cafe Cascade"],
    "Barcelona": ["Bar Vermut"],
    "Berlin": ["Kellerloch"],
    "Stockholm": ["Bastu Bar"],
}


def _build_night(user: Dict[str, Any], start: datetime) -> None:
    """One session with a believable arc: pub, then somewhere louder, then a water."""
    handle = user["handle"]
    city = user["city"]
    pool = CITY_VENUES.get(city, CITY_VENUES["London"])

    intensity = RNG.random()
    drink_count = 1 + int(intensity * 8)
    venue_count = 1 + int(intensity * 3)
    venues = RNG.sample(pool, min(venue_count, len(pool)))

    session_id = db.create_session(
        db.get_user(handle)["id"],
        title=RNG.choice(TITLES),
        note=RNG.choice(NOTES),
        vibe=RNG.choice(VIBES),
        city=city,
        started_at=start.isoformat(),
        visibility="everyone",
    )

    habit = HABITS[handle]
    clock = start
    for i in range(drink_count):
        preset = PRESET_BY_ID[RNG.choice(habit)]
        # People slow down or speed up, but the gaps stay plausible.
        clock += timedelta(minutes=RNG.randint(18, 55))
        venue = venues[min(i * len(venues) // max(drink_count, 1), len(venues) - 1)]
        db.add_drink(
            session_id,
            name=preset["name"],
            category=preset["category"],
            volume_ml=preset["volume_ml"],
            abv=preset["abv"],
            venue_name=venue,
            city=city,
            price=round(RNG.uniform(4.5, 14.0), 2) if preset["abv"] > 0 else 0.0,
            rating=RNG.randint(3, 5) if RNG.random() > 0.55 else None,
            logged_at=clock.isoformat(),
        )

    db.update_session(session_id, {"ended_at": (clock + timedelta(minutes=RNG.randint(20, 90))).isoformat()})

    # Reactions from whoever is around.
    others = [h for h in HABITS if h != handle]
    for cheerer in RNG.sample(others, RNG.randint(0, len(others) - 1)):
        db.cheer(session_id, db.get_user(cheerer)["id"])
    if RNG.random() > 0.45:
        for commenter in RNG.sample(others, RNG.randint(1, 2)):
            db.add_comment(session_id, db.get_user(commenter)["id"], RNG.choice(COMMENTS))


def seed(force: bool = False) -> None:
    db.init_db()

    if force:
        with db.connect() as conn:
            for table in (
                "drinks",
                "cheers",
                "comments",
                "sessions",
                "crew_members",
                "crews",
                "challenge_entries",
                "follows",
                "venues",
                "users",
            ):
                conn.execute(f"DELETE FROM {table}")

    for person in [ME, *CAST]:
        if not db.get_user(person["handle"]):
            db.create_user(**person)

    for name, kind, city, lat, lng in VENUES:
        db.upsert_venue(name, kind=kind, city=city, lat=lat, lng=lng)

    # Everyone follows everyone. It is a small app.
    handles = [ME["handle"], *[c["handle"] for c in CAST]]
    for a in handles:
        for b in handles:
            if a != b:
                db.follow(db.get_user(a)["id"], db.get_user(b)["id"])

    for name, emoji, description, city, members in CREWS:
        crew = db.create_crew(name, emoji, description, city)
        for handle in members:
            db.join_crew(crew["id"], db.get_user(handle)["id"])

    for challenge_id in ("venue_voyager", "hydration_month", "social_season"):
        for handle in handles:
            if RNG.random() > 0.3:
                db.join_challenge(challenge_id, db.get_user(handle)["id"])
    db.join_challenge("dry_january", db.get_user("obi")["id"])
    db.join_challenge("dry_january", db.get_user("you")["id"])

    # Eight weeks of history, evenings only, weekends busier.
    now = datetime.now(timezone.utc)
    for days_back in range(56, -1, -1):
        day = now - timedelta(days=days_back)
        weekend = day.weekday() >= 3
        for handle in handles:
            chance = 0.42 if weekend else 0.16
            if handle == "obi":
                chance *= 0.7
            if RNG.random() > chance:
                continue
            start = day.replace(
                hour=RNG.randint(17, 21), minute=RNG.choice([0, 15, 30, 45]), second=0, microsecond=0
            )
            user = db.get_user(handle)
            _build_night({"handle": handle, "city": user["city"]}, start)

    # The local athlete always has something recent, so the profile is not a
    # wall of zeroes on first launch.
    me = db.get_user(ME["handle"])
    recent = [
        s
        for s in db.user_sessions(me["id"])
        if (db.parse_iso(s["started_at"]) or now) >= now - timedelta(days=5)
    ]
    for offset in (1, 3):
        if len(recent) >= 2:
            break
        start = (now - timedelta(days=offset)).replace(
            hour=19, minute=30, second=0, microsecond=0
        )
        _build_night({"handle": ME["handle"], "city": ME["city"]}, start)
        recent.append(start)


def seed_if_empty() -> None:
    db.init_db()
    if not db.get_user(ME["handle"]):
        seed()


if __name__ == "__main__":
    reset = "--reset" in sys.argv
    if reset:
        print(f"Resetting {DB_PATH}")
    seed(force=reset)
    users = db.list_users()
    total = sum(db.user_stats(u["id"])["sessions"] for u in users)
    print(f"Seeded {len(users)} athletes, {total} sessions, {len(db.list_venues())} venues.")
