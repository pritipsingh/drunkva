# Drunkva — hackathon submission

**Strava, but for the pub.**

Log a night out the way you'd log a run: start a session, add drinks as you go, hop between
venues, finish it, and let an AI coach tell you what it thought. Your friends leave cheers
and abuse in the feed.

---

## The pitch

Fitness apps have spent fifteen years perfecting the loop that makes people want to run: a
number that goes up, a feed of friends doing it too, and a machine that tells you how you
did. Drunkva points that entire loop at the thing people were already doing on Friday night.

Every Strava idea has a counterpart:

| Strava | Drunkva |
| --- | --- |
| Activity | Session (a night out) |
| Record a run | Live recorder with a running clock |
| Kudos | Cheers |
| Segments | Venues |
| Course record | Most units put through a venue |
| Clubs | Crews |
| Challenges | Dry-ish January, The Water Cup, Venue Voyager |
| Trophies | Hophead, Night Owl, Chaos Agent, Hydration Hero |
| PRs | Personal Rounds |
| Relative effort | **Chaos score**, 0–100 |
| Elevation profile | **The blood-alcohol squiggle** |
| Route map | **The crawl map** |
| Post-activity analysis | **The coach's take** |

The joke works because the mechanics are real. The units are real US standard drinks. The
BAC curve is a real Widmark calculation. The leaderboards actually rank people.

---

## What it does

- **Feed** — following / everyone / you, with cheers, comments, photos, the BAC curve and a
  chaos badge per card
- **Record** — a live clock, one-tap presets or a full pour builder (volume, ABV, price,
  rating, venue), a glass that fills as you drink, and a background that gets visibly more
  agitated as your chaos score climbs
- **Explore** — venues as segments with course records, plus a global leaderboard by units,
  sessions, venues or chaos across a week, month or year
- **Clubs** — crews with monthly standings, challenges with progress rings, people to follow
- **Profile** — totals, week/month/year splits, a twelve-week training-load chart, personal
  rounds, what you actually drink, your locals, a trophy cabinet and full history
- **Share** — renders a 1080×1920 story card and hands it to Instagram Stories
- **Get home safe** — the one screen that plays it completely straight

## The numbers behind it

Everything is computed server-side so the client just renders:

- **Standard drinks** — `volume × ABV × 0.789 / 14g` ethanol
- **BAC** — Widmark, `A / (weight × r) × 100 − 0.015 × hours`, sampled at 41 points to draw
  the curve
- **Chaos score** — volume, pace, venue-hopping and how late it ran, minus credit for
  drinking water. Banded from Monastic to Legendary.
- **Trophies, streaks, personal rounds, challenge progress** — all derived, none stored

## The AI bit

A `POST /api/sessions/{id}/coach` endpoint sends the *already-computed* session summary to an
LLM and gets back a headline, a verdict, a highlight, a nudge and a prediction about tomorrow
morning. Two more agents write comment suggestions and Strava-style session titles.

The model never sees raw data and never invents a number — everything countable is counted in
Python first, and the model only reacts to the figures it's handed. With no API key it drops
to a deterministic offline take rather than failing, so the app works on a plane.

---

## Stack

**Backend** — Python, FastAPI, SQLite, Pillow, OpenAI SDK. ~2,900 lines.
37 endpoints. No ORM, no framework beyond FastAPI.

**Client** — SwiftUI, ~6,000 lines across 25 files. MapKit for the crawl map. Every visual is
hand-drawn — `Canvas`, `Shape`, `Path`, `TimelineView`, `ImageRenderer`. No UI libraries, no
chart library, no asset packs. The animated aurora, the liquid-filling glass, the BAC curve,
the chaos dial, the confetti and the app icon are all generated in code.

**Auth** — bearer token minted at sign-up, stored in the Keychain, sent as
`Authorization: Bearer`. Every mutating route checks ownership.

**Privacy** — uploaded photos are downsized and stripped of EXIF server-side, so the GPS
coordinates and timestamps in a phone photo never reach anyone else's feed.

---

## Running it

```bash
git clone <this repo> && cd drunkva
./run.sh                    # creates .venv, installs deps, serves on :7799
```

The database starts empty. Create an account from the app's sign-up screen, or load the demo
world (7 athletes, ~140 sessions across 8 weeks, 10 venues, 3 crews):

```bash
.venv/bin/python backend/reset.py --demo
```

**The app:**

```bash
cd ios && ./make_mac_app.sh && open build/Drunkva.app   # native macOS, no Xcode needed
open ios/Drunkva.xcodeproj                              # iOS, needs Xcode
```

For the AI coach, `export OPENAI_API_KEY=...` before `./run.sh`. Without it you get the
offline takes. `GET /api/health` reports which mode you're in. Interactive API docs at
`/docs`.

---

## Honest status

- **Backend: complete and exercised.** Every endpoint hit, including the full record flow and
  the auth model (401 without a token, 403 on every cross-account write).
- **The app runs natively on macOS**, built from the same SwiftUI sources as the iOS target,
  and has been used against the live backend.
- **The iOS target has not been compiled.** The project builds an app bundle from these
  sources with the macOS SDK, and the Xcode project is configured for iOS 17 — but the dev
  machine has Command Line Tools rather than Xcode, so the iOS build has never run. Expect a
  small number of iOS-specific fixes on first build in Xcode.
- **The Instagram hand-off is untested end-to-end** for the same reason; it needs the iOS app
  with Instagram installed. The Mac build saves a PNG instead. `source_application` should be
  a real Facebook App ID before shipping.
- **Auth is deliberately minimal**: no password, no recovery, no rate limiting, plain HTTP on
  a LAN. Enough that two people on one backend can't be each other. Not enough for the
  internet.

## Bugs worth mentioning

Three that were found by actually using it, because they say something about the model:

1. **Pace on zero elapsed time.** Logging a whole night at once gave a duration near zero, so
   pace hit ~26 drinks/hour and maxed that component — *backfilling a night scored wilder than
   living it*. Pace now only counts with 20+ minutes of real elapsed time.
2. **Every morning hour read as an all-nighter.** The wrap meant to push 2am onto the previous
   evening caught the whole morning, so a 9:42am drink scored as hour 33 — worth 33 points on
   its own. One reported session read 82/100 "Unhinged"; it is 21 "Civilised" now.
3. **Lateness measured in UTC.** An 11pm London pint registered as 10pm. The client now sends
   local time with an offset.

---

## The disclaimer, which is not a joke

The BAC readout is a Widmark estimate from the 1930s applied to numbers you typed in yourself.
**It is entertainment. It is not a breathalyser, and it can never tell you whether you are safe
to drive.** The app says so on every screen the number appears on, the coach is instructed never
to imply otherwise, and there is a "Get home safe" screen that drops the bit entirely.
