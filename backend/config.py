"""Constants, drink maths and badge rules for Drunkva.

Everything the rest of the app treats as fixed lives here: the drink catalog, the
standard-drink conversion, the Widmark curve used for the (very approximate) BAC
readout, the badge table and the challenge definitions.

The numbers here are entertainment, not medicine. Nothing in this file should be
used to decide whether somebody is fit to drive.
"""

import os
from pathlib import Path
from typing import Any, Dict, List, Optional

APP_DIR = Path(__file__).resolve().parent
DB_PATH = Path(os.getenv("DRUNKVA_DB", APP_DIR / "drunkva.db"))

# Override with DRUNKVA_MODEL if your key does not reach this one.
CHAT_MODEL = os.getenv("DRUNKVA_MODEL", "gpt-5.5")

PORT = int(os.getenv("PORT", "7799"))

# --- Drink maths --------------------------------------------------------------

# One US standard drink is 14 grams of pure ethanol.
GRAMS_PER_STANDARD_DRINK = 14.0
ETHANOL_DENSITY = 0.789  # g/ml

# Widmark constants. r is the body-water distribution ratio.
WIDMARK_R = {"male": 0.68, "female": 0.55, "unspecified": 0.615}
# Ethanol clears at roughly 0.015 %BAC per hour.
BAC_BURN_RATE_PER_HOUR = 0.015
DEFAULT_BODY_WEIGHT_KG = 75.0


def ethanol_grams(volume_ml: float, abv: float) -> float:
    """Grams of pure ethanol in a pour."""
    return volume_ml * (abv / 100.0) * ETHANOL_DENSITY


def standard_drinks(volume_ml: float, abv: float) -> float:
    """Convert a pour into US standard drinks, rounded to two places."""
    return round(ethanol_grams(volume_ml, abv) / GRAMS_PER_STANDARD_DRINK, 2)


def peak_bac(
    total_grams: float,
    hours: float,
    body_weight_kg: float = DEFAULT_BODY_WEIGHT_KG,
    sex: str = "unspecified",
) -> float:
    """A rough Widmark estimate of peak blood alcohol, as a percentage.

    Deliberately crude: it assumes even absorption across the session and a flat
    burn rate. Good enough for a squiggly line in a feed card, useless for anything
    that matters.
    """
    if body_weight_kg <= 0:
        body_weight_kg = DEFAULT_BODY_WEIGHT_KG
    r = WIDMARK_R.get(sex, WIDMARK_R["unspecified"])
    raw = (total_grams / (body_weight_kg * 1000.0 * r)) * 100.0
    burned = BAC_BURN_RATE_PER_HOUR * max(hours, 0.0)
    return max(round(raw - burned, 4), 0.0)


def sober_in_hours(current_bac: float) -> float:
    """Hours from now until the estimate reaches zero."""
    return round(max(current_bac, 0.0) / BAC_BURN_RATE_PER_HOUR, 2)


# --- Drink catalog ------------------------------------------------------------

# category -> display metadata. The emoji doubles as the icon in the iOS client.
CATEGORIES: List[Dict[str, Any]] = [
    {"id": "beer", "label": "Beer", "emoji": "\U0001f37a", "tint": "#F5A524"},
    {"id": "wine", "label": "Wine", "emoji": "\U0001f377", "tint": "#B5179E"},
    {"id": "cocktail", "label": "Cocktail", "emoji": "\U0001f378", "tint": "#00E5C0"},
    {"id": "shot", "label": "Shot", "emoji": "\U0001f943", "tint": "#FF3D71"},
    {"id": "seltzer", "label": "Seltzer", "emoji": "\U0001f964", "tint": "#4CC9F0"},
    {"id": "cider", "label": "Cider", "emoji": "\U0001f34e", "tint": "#F72585"},
    {"id": "soft", "label": "Soft", "emoji": "\U0001f9c3", "tint": "#7CFF6B"},
    {"id": "water", "label": "Water", "emoji": "\U0001f4a7", "tint": "#5AA9FF"},
]

CATEGORY_BY_ID = {c["id"]: c for c in CATEGORIES}

# Presets the client shows as one-tap buttons. volume in ml, abv in percent.
PRESETS: List[Dict[str, Any]] = [
    {"id": "pint_lager", "name": "Pint of lager", "category": "beer", "volume_ml": 568, "abv": 4.5},
    {"id": "craft_ipa", "name": "Craft IPA", "category": "beer", "volume_ml": 473, "abv": 6.5},
    {"id": "half_pint", "name": "Half pint", "category": "beer", "volume_ml": 284, "abv": 4.5},
    {"id": "red_wine", "name": "Glass of red", "category": "wine", "volume_ml": 175, "abv": 13.5},
    {"id": "white_wine", "name": "Glass of white", "category": "wine", "volume_ml": 175, "abv": 12.0},
    {"id": "prosecco", "name": "Prosecco", "category": "wine", "volume_ml": 125, "abv": 11.0},
    {"id": "negroni", "name": "Negroni", "category": "cocktail", "volume_ml": 90, "abv": 24.0},
    {"id": "margarita", "name": "Margarita", "category": "cocktail", "volume_ml": 120, "abv": 20.0},
    {"id": "espresso_martini", "name": "Espresso martini", "category": "cocktail", "volume_ml": 100, "abv": 20.0},
    {"id": "gin_tonic", "name": "Gin & tonic", "category": "cocktail", "volume_ml": 250, "abv": 8.0},
    {"id": "tequila_shot", "name": "Tequila shot", "category": "shot", "volume_ml": 44, "abv": 40.0},
    {"id": "jager", "name": "Jager bomb", "category": "shot", "volume_ml": 100, "abv": 15.0},
    {"id": "hard_seltzer", "name": "Hard seltzer", "category": "seltzer", "volume_ml": 355, "abv": 5.0},
    {"id": "cider_pint", "name": "Pint of cider", "category": "cider", "volume_ml": 568, "abv": 4.5},
    {"id": "mocktail", "name": "Mocktail", "category": "soft", "volume_ml": 250, "abv": 0.0},
    {"id": "pint_water", "name": "Pint of water", "category": "water", "volume_ml": 500, "abv": 0.0},
]

PRESET_BY_ID = {p["id"]: p for p in PRESETS}


# --- Chaos score --------------------------------------------------------------

# Strava has "relative effort". We have chaos: units, pace, venue hopping and how
# late it ran, mashed into one number nobody should take seriously.


def chaos_score(
    total_units: float,
    duration_minutes: float,
    venue_count: int,
    latest_hour: Optional[int],
    shot_count: int,
    water_count: int,
) -> int:
    """A 0-100 vibe number for a session."""
    # A session logged all at once carries no timing information, so pace is
    # unknowable. Scoring it anyway made backfilled nights look wilder than
    # lived ones - a 20 minute floor is the shortest thing worth calling a pace.
    measured = duration_minutes >= 20
    hours = max(duration_minutes / 60.0, 0.25)
    pace = total_units / hours if measured else 0.0

    score = 0.0
    score += min(total_units, 15) * 3.2  # volume, capped
    score += min(pace, 4.0) * 7.0  # how fast it went down
    score += max(venue_count - 1, 0) * 4.0  # bar hopping
    score += min(shot_count, 6) * 2.5

    if latest_hour is not None:
        # 22:00 is nothing, 04:00 is a lot. Only genuine post-midnight hours wrap
        # onto the end of the previous evening - 09:00 is a morning, not an
        # all-nighter, and treating it as one was worth an absurd 33 points.
        #
        # `latest_hour` is read off the drink's own timestamp, so it is local time
        # whenever the client sends an offset (the iOS app does).
        if latest_hour < 6:
            wrapped = latest_hour + 24  # 00:00-05:59, still last night
        elif latest_hour < 18:
            wrapped = 0  # daytime drinking is many things, but it is not late
        else:
            wrapped = latest_hour
        score += max(wrapped - 22, 0) * 3.0

    score -= min(water_count, 5) * 2.0  # hydration buys forgiveness

    return int(max(0, min(round(score), 100)))


CHAOS_BANDS = [
    (0, "Monastic", "\U0001f9d8"),
    (15, "Civilised", "\U0001f375"),
    (30, "Loose", "\U0001f60c"),
    (50, "Spicy", "\U0001f336"),
    (70, "Unhinged", "\U0001f300"),
    (88, "Legendary", "\U0001f52e"),
]


def chaos_band(score: int) -> Dict[str, str]:
    label, emoji = CHAOS_BANDS[0][1], CHAOS_BANDS[0][2]
    for threshold, name, icon in CHAOS_BANDS:
        if score >= threshold:
            label, emoji = name, icon
    return {"label": label, "emoji": emoji}


# --- Badges -------------------------------------------------------------------

# Each badge has a rule evaluated in db.compute_badges against a user's stats.
BADGES: List[Dict[str, Any]] = [
    {"id": "first_round", "name": "First Round", "emoji": "\U0001f37b", "description": "Logged your first night out.", "rule": "sessions >= 1"},
    {"id": "regular", "name": "Regular", "emoji": "\U0001fa91", "description": "Ten sessions on the board.", "rule": "sessions >= 10"},
    {"id": "cartographer", "name": "Cartographer", "emoji": "\U0001f5fa", "description": "Drank in five different venues.", "rule": "venues >= 5"},
    {"id": "crawler", "name": "Crawler", "emoji": "\U0001f577", "description": "Four venues in a single night.", "rule": "max_venues_in_session >= 4"},
    {"id": "sommelier", "name": "Sommelier", "emoji": "\U0001f347", "description": "Twenty five glasses of wine logged.", "rule": "wine_drinks >= 25"},
    {"id": "hophead", "name": "Hophead", "emoji": "\U0001f33f", "description": "Fifty beers logged.", "rule": "beer_drinks >= 50"},
    {"id": "mixologist", "name": "Mixologist", "emoji": "\U0001f379", "description": "Twenty cocktails logged.", "rule": "cocktail_drinks >= 20"},
    {"id": "hydration_hero", "name": "Hydration Hero", "emoji": "\U0001f4a7", "description": "A water logged in ten sessions.", "rule": "sessions_with_water >= 10"},
    {"id": "designated", "name": "Designated Legend", "emoji": "\U0001f697", "description": "Five zero-alcohol sessions.", "rule": "sober_sessions >= 5"},
    {"id": "night_owl", "name": "Night Owl", "emoji": "\U0001f989", "description": "Logged a drink after 3am.", "rule": "logged_after_3am >= 1"},
    {"id": "popular", "name": "Crowd Pleaser", "emoji": "\U0001f4e3", "description": "A hundred cheers received.", "rule": "cheers_received >= 100"},
    {"id": "chaos_agent", "name": "Chaos Agent", "emoji": "\U0001f300", "description": "Broke 80 on the chaos score.", "rule": "max_chaos >= 80"},
    {"id": "streaker", "name": "Streaker", "emoji": "\U0001f525", "description": "Seven weeks logged in a row.", "rule": "week_streak >= 7"},
    {"id": "century", "name": "Century Club", "emoji": "\U0001f4af", "description": "A hundred standard drinks, all time.", "rule": "total_units >= 100"},
]

BADGE_BY_ID = {b["id"]: b for b in BADGES}


# --- Challenges ---------------------------------------------------------------

# metric is one of: sessions, units, venues, water, sober_sessions
CHALLENGES: List[Dict[str, Any]] = [
    {
        "id": "dry_january",
        "name": "Dry-ish January",
        "emoji": "\U0001f9ca",
        "description": "Eight zero-alcohol sessions this month. Mocktails count, sulking does not.",
        "metric": "sober_sessions",
        "target": 8,
        "period_days": 31,
    },
    {
        "id": "venue_voyager",
        "name": "Venue Voyager",
        "emoji": "\U0001f9ed",
        "description": "Twelve different venues in thirty days. Go somewhere new.",
        "metric": "venues",
        "target": 12,
        "period_days": 30,
    },
    {
        "id": "hydration_month",
        "name": "The Water Cup",
        "emoji": "\U0001f6b0",
        "description": "Log twenty waters. Your tomorrow-self is watching.",
        "metric": "water",
        "target": 20,
        "period_days": 30,
    },
    {
        "id": "social_season",
        "name": "Social Season",
        "emoji": "\U0001f942",
        "description": "Fifteen sessions in thirty days. Touch grass occasionally.",
        "metric": "sessions",
        "target": 15,
        "period_days": 30,
    },
]

CHALLENGE_BY_ID = {c["id"]: c for c in CHALLENGES}


# --- Copy ---------------------------------------------------------------------

SAFETY_NOTE = (
    "BAC here is a toy estimate from a 1930s formula, not a breathalyser. "
    "Never use it to decide if you can drive."
)
