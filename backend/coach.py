"""The Drunkva coach.

Strava writes a paragraph about your run. Drunkva writes a paragraph about your
night, and it is not always flattering.

Three jobs:

* the Coach reads a finished session and gives it a headline, a verdict and a nudge
* the Commentator writes the throwaway one-liners that land under a feed card
* the Namer turns a session into Strava-style titles

Anything that can be counted is counted in Python before the model sees it, so the
model never invents a number - it only reacts to the ones we hand it.

No API key, no network, or a model that falls over: every call drops to a
deterministic offline take instead of failing. The app has to work on a train.
"""

import json
import os
from typing import Any, Dict, List, Optional, Type

from config import CHAT_MODEL, SAFETY_NOTE
from pydantic import BaseModel, Field

try:  # openai is optional - the offline takes below cover its absence
    from openai import AsyncOpenAI, OpenAI
except ImportError:  # pragma: no cover
    AsyncOpenAI = None  # type: ignore[assignment]
    OpenAI = None  # type: ignore[assignment]


# --- Structured outputs -------------------------------------------------------


class CoachTake(BaseModel):
    headline: str = Field(
        description="A title for this night, 2-6 words. Punchy, specific to what happened."
    )
    verdict: str = Field(
        description="Two or three sentences on how the night actually went, reacting to the "
        "numbers you were given. Dry, funny, never preachy."
    )
    highlight: str = Field(
        description="The single most interesting thing in the data, in one sentence."
    )
    nudge: str = Field(
        description="One concrete, light-touch suggestion for next time. Practical, not a lecture."
    )
    tomorrow: str = Field(
        description="A one-line prediction of how tomorrow morning will feel. Comedic."
    )


class Commentary(BaseModel):
    lines: List[str] = Field(
        description="Short comments a friend would leave under this session. "
        "Each under 90 characters, lowercase-casual, no hashtags."
    )


class TitleIdeas(BaseModel):
    titles: List[str] = Field(
        description="Session title suggestions, 2-6 words each, in the voice of a fitness app "
        "that has lost the plot."
    )


# --- Voice --------------------------------------------------------------------

SHARED_VOICE = """Drunkva is a joke fitness tracker for drinking. The humour is deadpan
sports-commentary applied to people having a normal night out.
Never moralise, never scold, never mention addiction or health advice unless the numbers are
genuinely extreme, and then say it once, plainly, and move on.
Never use emojis. Never use exclamation marks."""


COACH_SYSTEM = f"""{SHARED_VOICE}

You are the post-session analysis screen. You are handed a complete, already-computed summary
of one night: drinks, timings, venues, pace, spend, a chaos score out of 100.

React to what is actually there. If somebody had two beers over four hours, say it was a quiet
one, do not manufacture drama. If they had nine drinks across five bars, that is the story and
you should tell it like a sports report.

Quote the specifics back at them: the venue names, the order of drinks, the gap between the
first and last one. Specific is funny, generic is not.

The nudge is practical and small - drink a water at venue three, eat before the shots, stop
buying rounds for the whole table. Not "consider cutting back".

Never state or imply that somebody is safe to drive. {SAFETY_NOTE}"""


COMMENTATOR_SYSTEM = f"""{SHARED_VOICE}

You write the comments that appear under a session in the feed, as if from friends who were
either there or are jealous they were not.

Voice: group chat. Lowercase, clipped, affectionate abuse. "the espresso martini at 1am was a
choice" is right. "What a great night!" is wrong.

Vary them. One should reference a specific drink or venue from the data."""


NAMER_SYSTEM = f"""{SHARED_VOICE}

You name drinking sessions the way Strava names runs: time of day plus activity, but for a
night out. "Thursday Evening Pints", "Lunchtime Recovery Spritz", "Midnight Tequila Intervals",
"Long Slow Distance Wine".

Lean on running and cycling vocabulary applied to drinking: intervals, tempo, negative split,
recovery, base miles, sprint finish."""


# --- Model plumbing -----------------------------------------------------------


def _api_key() -> Optional[str]:
    return os.getenv("OPENAI_API_KEY")


def available() -> bool:
    """Whether a live coach is possible at all right now."""
    return bool(_api_key()) and OpenAI is not None


def _schema_format(model: Type[BaseModel]) -> Dict[str, Any]:
    """A strict json_schema response format built from the pydantic model."""
    schema = model.model_json_schema()
    schema["additionalProperties"] = False
    return {
        "type": "json_schema",
        "json_schema": {"name": model.__name__, "strict": True, "schema": schema},
    }


def _messages(system: str, prompt: str) -> List[Dict[str, str]]:
    return [{"role": "system", "content": system}, {"role": "user", "content": prompt}]


def _ask(system: str, prompt: str, model: Type[BaseModel]) -> BaseModel:
    if not available():
        raise RuntimeError("OPENAI_API_KEY not set")
    client = OpenAI(api_key=_api_key())
    reply = client.chat.completions.create(
        model=CHAT_MODEL,
        messages=_messages(system, prompt),
        response_format=_schema_format(model),
    )
    return model.model_validate_json(reply.choices[0].message.content or "{}")


async def _ask_async(system: str, prompt: str, model: Type[BaseModel]) -> BaseModel:
    if not available():
        raise RuntimeError("OPENAI_API_KEY not set")
    client = AsyncOpenAI(api_key=_api_key())
    reply = await client.chat.completions.create(
        model=CHAT_MODEL,
        messages=_messages(system, prompt),
        response_format=_schema_format(model),
    )
    return model.model_validate_json(reply.choices[0].message.content or "{}")


# --- Prompt building ----------------------------------------------------------


def describe_session(session: Dict[str, Any]) -> str:
    """Flatten a built session into the facts the model is allowed to react to."""
    drinks = session.get("drinks", [])
    minutes = session.get("duration_minutes", 0)
    lines = [
        f"Title so far: {session.get('title') or 'untitled'}",
        f"Athlete: {session['user']['display_name']} (@{session['user']['handle']})",
        f"Started: {session.get('started_at')}",
        f"Ended: {session.get('ended_at') or 'still going'}",
        f"Duration: {int(minutes // 60)}h {int(minutes % 60)}m",
        f"Drinks logged: {session.get('drink_count', 0)} "
        f"({session.get('alcoholic_count', 0)} alcoholic)",
        f"Standard drinks: {session.get('total_units', 0)}",
        f"Pace: {session.get('pace_units_per_hour', 0)} standard drinks per hour",
        f"Venues: {', '.join(session.get('venues', [])) or 'nowhere in particular'}",
        f"Estimated peak BAC: {session.get('peak_bac', 0)} percent (crude Widmark estimate)",
        f"Chaos score: {session.get('chaos_score', 0)}/100 "
        f"({session.get('chaos_band', {}).get('label', '')})",
        f"Spend: {session.get('total_spend', 0)}",
        f"Note from the athlete: {session.get('note') or 'none'}",
        "",
        "Drink by drink:",
    ]
    for i, drink in enumerate(drinks, start=1):
        venue = f" at {drink['venue']}" if drink.get("venue") else ""
        rating = f", rated {drink['rating']}/5" if drink.get("rating") else ""
        lines.append(
            f"  {i}. {drink['logged_at'][11:16]} - {drink['name']} "
            f"({drink['volume_ml']:.0f}ml at {drink['abv']}%, {drink['units']} units){venue}{rating}"
        )
    if not drinks:
        lines.append("  nothing logged yet")
    return "\n".join(lines)


# --- Public API ---------------------------------------------------------------


def analyse_session(session: Dict[str, Any]) -> Dict[str, Any]:
    """The post-session card: headline, verdict, highlight, nudge, tomorrow."""
    prompt = f"Analyse this Drunkva session.\n\n{describe_session(session)}"
    take = _ask(COACH_SYSTEM, prompt, CoachTake)
    return take.model_dump()


async def analyse_session_async(session: Dict[str, Any]) -> Dict[str, Any]:
    """Async twin of analyse_session."""
    prompt = f"Analyse this Drunkva session.\n\n{describe_session(session)}"
    take = await _ask_async(COACH_SYSTEM, prompt, CoachTake)
    return take.model_dump()


def write_comments(session: Dict[str, Any], count: int = 3) -> List[str]:
    """Comment suggestions, for when you cannot think of anything cutting."""
    prompt = f"Write exactly {count} comments for this session.\n\n{describe_session(session)}"
    commentary = _ask(COMMENTATOR_SYSTEM, prompt, Commentary)
    return commentary.lines[:count]


async def write_comments_async(session: Dict[str, Any], count: int = 3) -> List[str]:
    """Async twin of write_comments."""
    prompt = f"Write exactly {count} comments for this session.\n\n{describe_session(session)}"
    commentary = await _ask_async(COMMENTATOR_SYSTEM, prompt, Commentary)
    return commentary.lines[:count]


def suggest_titles(session: Dict[str, Any], count: int = 5) -> List[str]:
    """Title ideas for a session, Strava-style."""
    prompt = f"Suggest {count} titles for this session.\n\n{describe_session(session)}"
    ideas = _ask(NAMER_SYSTEM, prompt, TitleIdeas)
    return ideas.titles[:count]


async def suggest_titles_async(session: Dict[str, Any], count: int = 5) -> List[str]:
    """Async twin of suggest_titles."""
    prompt = f"Suggest {count} titles for this session.\n\n{describe_session(session)}"
    ideas = await _ask_async(NAMER_SYSTEM, prompt, TitleIdeas)
    return ideas.titles[:count]


# --- Offline fallbacks --------------------------------------------------------

# Deterministic and deliberately dumb, so nobody mistakes them for the real coach.

_FALLBACK_BANDS = [
    (0, "A quiet one", "Barely a session. The liver files no complaint."),
    (20, "Steady state", "Base miles. Nothing heroic, nothing regrettable."),
    (40, "Tempo effort", "A proper night. You will feel this at about 9am."),
    (60, "Threshold", "You crossed something. Several somethings."),
    (80, "Red line", "This is the one people bring up at weddings."),
]


def fallback_take(session: Dict[str, Any]) -> Dict[str, Any]:
    score = session.get("chaos_score", 0)
    headline, verdict = _FALLBACK_BANDS[0][1], _FALLBACK_BANDS[0][2]
    for threshold, title, body in _FALLBACK_BANDS:
        if score >= threshold:
            headline, verdict = title, body

    venues = session.get("venues", [])
    units = session.get("total_units", 0)
    minutes = session.get("duration_minutes", 0)
    hours = minutes / 60.0
    if len(venues) > 1:
        where = f" across {len(venues)} venues"
    elif venues:
        where = f" at {venues[0]}"
    else:
        where = ""

    # Everything logged in one go: no elapsed time, so do not pretend to measure it.
    if minutes < 20:
        span = "logged in one go"
        highlight = f"{units} standard drinks, all entered at once."
    else:
        span = f"over {hours:.1f} hours"
        highlight = f"Pace of {session.get('pace_units_per_hour', 0)} standard drinks per hour."

    return {
        "headline": headline,
        "verdict": f"{verdict} {units} standard drinks {span}{where}.",
        "highlight": highlight,
        "nudge": "Put a water in the middle of the next one."
        if score > 40
        else "Nothing to fix. Carry on.",
        "tomorrow": "Fine." if score < 40 else "Cancel anything before noon.",
        "offline": True,
    }


def fallback_comments(session: Dict[str, Any], count: int = 3) -> List[str]:
    venues = session.get("venues", [])
    pool = [
        "absolute scenes",
        f"{session.get('total_units', 0)} units is a personality",
        "the chaos score does not lie",
        f"how was {venues[0]}" if venues else "was not invited, noted",
        "hydrate, coward",
        "this is the most athletic thing you have done all year",
    ]
    return pool[:count]


def fallback_titles(session: Dict[str, Any], count: int = 5) -> List[str]:
    return [
        "Evening Pints",
        "Recovery Spritz",
        "Tempo Session",
        "Negative Split Night",
        "Base Miles",
    ][:count]
