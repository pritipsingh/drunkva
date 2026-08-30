# Drunkva

![Drunkva](ios/cover.png)

Strava, but for the pub.

Log a night out the way you'd log a run: start a session, add drinks as you go, hop
between venues, finish it, and let the coach tell you what it thought. Your friends
leave cheers and abuse in the feed.

Every Strava idea has a counterpart:

| Strava | Drunkva |
| --- | --- |
| Activity | Session (a night out) |
| Record a run | Live recorder with a running clock |
| Kudos | Cheers |
| Segments | Venues |
| Course record | Most units put through a venue |
| Clubs | Crews |
| Challenges | Challenges (Dry-ish January, The Water Cup, Venue Voyager) |
| Trophies | Trophies (Hophead, Night Owl, Chaos Agent, Hydration Hero) |
| PRs | Personal Rounds |
| Relative effort | Chaos score, 0-100 |
| Elevation profile | The blood-alcohol squiggle |
| Route map | The crawl map |
| Post-activity analysis | The coach's take |

**The BAC readout is a toy.** It is a Widmark estimate from the 1930s applied to numbers
you typed in yourself. It is entertainment. It can never tell you whether you are safe
to drive, and the app says so on every screen it appears.

---

## Layout

```
drunkva/
├── run.sh                    start the backend (creates .venv on first run)
├── backend/
│   ├── app.py                FastAPI routes
│   ├── db.py                 SQLite schema, queries, stats, badges
│   ├── config.py             drink catalog, unit maths, chaos score, badge rules
│   ├── coach.py              the LLM coach, with deterministic offline fallbacks
│   ├── seed.py               demo cast and eight weeks of history
│   └── requirements.txt
└── ios/
    ├── Drunkva.xcodeproj     generated - see make_xcodeproj.py
    ├── make_xcodeproj.py     regenerate the project after adding files
    ├── make_icon.py          regenerate the app icon
    └── Drunkva/
        ├── DrunkvaApp.swift
        ├── Core/             theme, haptics, formatters
        ├── Models/           Codable mirrors of the API
        ├── Networking/       APIClient (actor) + Store (@Observable)
        ├── Components/       aurora, gauges, charts, map, buttons
        └── Features/         Feed, Record, Explore, Clubs, Profile, Settings
```

---

## Running the backend

```bash
./run.sh
```

First run creates `.venv` and installs dependencies. It listens on **http://localhost:7799**,
with interactive docs at `/docs`.

The database starts **empty** - no accounts, no sessions. Create yours from the app's
sign-up screen.

```bash
.venv/bin/python backend/reset.py          # wipe back to nothing
.venv/bin/python backend/reset.py --demo   # wipe, then load the demo cast and history
```

### The coach

`POST /api/sessions/{id}/coach` writes the post-session analysis. It calls OpenAI directly
(no agent framework) and falls back to a deterministic offline take when there is no key,
no network, or the model misbehaves — so the app is never blocked on it.

```bash
export OPENAI_API_KEY=sk-...
export DRUNKVA_MODEL=gpt-5.5     # optional, override if your key can't reach that one
./run.sh
```

`GET /api/health` reports `coach_live` so you can tell which mode you're in.

---

## Running the app

### As a Mac app (no Xcode needed)

The same SwiftUI sources compile into a native macOS app with just Command Line Tools:

```bash
cd ios && ./make_mac_app.sh && open build/Drunkva.app
```

A copy is installed at `~/Applications/Drunkva.app` — double-click it like any other app.
The window is pinned to iPhone proportions, since the layout is designed for a phone.
Start the backend first, or the feed comes up empty.

This is the whole app, not a preview: same feed, recorder, maps, charts and coach.

### As an iOS app

Needs **Xcode**, and the App Store copy requires macOS 26.2 — this machine is on 14.4.
The newest Xcode that runs here is **15.4**, from
[developer.apple.com/download/all](https://developer.apple.com/download/all/?q=xcode%2015.4)
(free Apple ID, ~7GB). It ships the iOS 17.5 SDK, which covers the iOS 17 deployment target.

```bash
open ios/Drunkva.xcodeproj
```

Pick an iPhone simulator and run. The simulator shares your Mac's loopback, so the default
server address `http://127.0.0.1:7799` works with no configuration.

**On a real device**, open Settings in the app (the slider icon, top right of the feed) and
set the server to your Mac's LAN address, e.g. `http://192.168.1.20:7799`. `Info.plist`
already allows local networking.

You sign in as a handle, not an account — Settings lets you switch between the seeded
athletes (`you`, `marge`, `dev`, `kass`, `obi`, `flo`, `tomas`) or create a new one. That
is not authentication and is not meant to be; it keeps a demo one tap from a fresh feed.

Deployment target is iOS 17.

### Regenerating the project

`Drunkva.xcodeproj` is a build artifact. After adding, moving or deleting Swift files:

```bash
cd ios && python3 make_xcodeproj.py
```

---

## What's in the app

- **Feed** — following / everyone / you, with cheers, comment counts, photos, the BAC
  squiggle and a chaos badge per card. Pull to refresh.
- **Record** — start a session, one-tap presets or a full pour builder (volume, ABV, price,
  rating, venue), a live clock, a glass that fills as you go, and a background that gets
  more agitated as the chaos score climbs. Finish for a summary with confetti and the
  coach's verdict.
- **Explore** — venues as segments with course records, plus a global leaderboard by units,
  sessions, venues or chaos over a week, month or year.
- **Clubs** — crews with monthly standings, challenges with progress rings, and a people
  list for following.
- **Profile** — totals, week/month/year splits, a twelve-week training-load chart, personal
  rounds, what you actually drink, your locals, the trophy cabinet and full history.
- **Photos** — attach pictures to a session while you are out or afterwards, and swap the
  emoji avatar for a real face. Uploads are downsized server-side and stripped of EXIF, so
  the GPS coordinates and timestamps in a phone photo never reach anyone else's feed.
- **Share** — renders a 1080x1920 story card (your photo, the stats, the BAC curve) and
  hands it to Instagram Stories. Falls back to the system share sheet if Instagram is not
  installed, and to saving a PNG on the Mac build.
- **Get home safe** — the one screen playing it straight.

---

## Status

- Backend: **running and verified.** Every endpoint exercised, including the full record
  flow (start → log → cheer → comment → finish → coach) and the offline coach path.
- macOS app: **built, launched and seen running.** Feed, session detail, the MapKit crawl
  map, the chaos dial and the BAC curve all render against live backend data.
- iOS: **all 23 Swift files compile** (as the Mac target) and type-check clean. The project
  file parses, and every field the Swift models decode is verified against the live API. It
  has **not** been built for iOS or run in a simulator — no Xcode on this machine. The
  shared code is proven; expect a small number of iOS-specific fixes on first iOS build.

See `TEST_LOG.md` for what was run.
