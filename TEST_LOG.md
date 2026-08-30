# Drunkva test log

Environment: macOS 23.4.0, Command Line Tools 15 (Swift 5.10, macOS SDK only — **no Xcode**).
Backend venv: `.venv` (fastapi 0.128.8, openai 2.48.0). No `OPENAI_API_KEY` set.

---

### backend/seed.py --reset

**Status:** PASS

**Description:** Wipes and reseeds the demo database.

**Result:** 7 athletes, 137 sessions, 10 venues, 3 crews. Deterministic (seeded RNG), and the
local athlete is guaranteed at least two sessions in the last five days so the profile is not
a wall of zeroes on first launch.

---

### Backend boot (`./run.sh`)

**Status:** PASS

**Description:** Starts uvicorn on :7799 from the project's own venv.

**Result:** `GET /api/health` returns `{"ok":true,"app":"Drunkva","coach_live":false,...}`.
`coach_live:false` is correct here — no API key is set.

---

### Full record flow

**Status:** PASS

**Description:** `POST /api/sessions` → two `POST .../drinks` (a pint at Neon Church, a tequila
shot at Basement Tapes) → `POST .../cheers` as `marge` → `POST .../comments` as `dev` →
`POST .../finish`.

**Result:** Session came back with 2.43 units, both venues in `venue_stops` in order, chaos 42
("Loose"), peak BAC 0.0769, a 41-point BAC curve, 1 cheer, 1 comment, `is_live: false`.
Unit maths checked against the standard-drink formula: a 568ml 4.5% pint is 1.44 units.

---

### Coach, offline path

**Status:** PASS

**Description:** `POST /api/sessions/{id}/coach` with no `OPENAI_API_KEY`.

**Result:** Returns a deterministic take with `"offline": true` and the underlying reason in
`error`, rather than failing the request. `banter` and `titles` degrade the same way. An
earlier revision leaked the model's error string into the response as if it were coaching;
`coach._ask` now raises on a bad reply so the fallback is always what ships.

**Not tested:** the live model path. No API key available in this environment.

---

### Read endpoints

**Status:** PASS

**Description:** feed (all three scopes), athlete + stats + badges, users, venues, venue
detail, leaderboard (units/sessions/venues/chaos), crews, challenges, challenge board,
home-safe.

**Result:** All 200. Spot checks: profile shows 17 sessions / 77.08 units / 8-week streak;
personal rounds computed (biggest night 10.73 units, longest 5h 26m, peak chaos 67); global
30-day board ranks 7 athletes; crew standings and challenge progress both non-empty.

---

### Swift type-check

**Status:** PASS

**Description:** `swiftc -typecheck` over all 23 Swift files against the macOS SDK. iOS-only
calls (`UIImpactFeedbackGenerator`, `.keyboardType`, `.textInputAutocapitalization`) are behind
`#if canImport(UIKit)`; MapKit code is behind `#if canImport(MapKit)`.

**Result:** Clean, no errors or warnings. Three real bugs were caught and fixed on the way:
the `@main` entry point constructing a main-actor `Store` from a nonisolated context, View
helper properties reading main-actor state without `@MainActor` on the type, and
`.toolbarBackground(for: .navigationBar)`.

**Caveat:** this is not an iOS build. It proves the code is well-typed, not that it links and
runs on iOS.

---

### Xcode project

**Status:** PASS (structural only)

**Description:** `make_xcodeproj.py` generates `Drunkva.xcodeproj`; verified with `plutil`.

**Result:** `plutil -lint` OK on both `project.pbxproj` and `Info.plist`. Parsed to JSON and
checked: 23 files in Sources, 1 in Resources, 24 PBXBuildFile entries (matching), one
application target, `INFOPLIST_FILE = Drunkva/Info.plist`, bundle id `com.drunkva.app`.

**Not tested:** opening or building it. Requires Xcode.

---

### API ↔ Swift model contract

**Status:** PASS

**Description:** A checker walks every endpoint the app calls and asserts that each
non-optional property in `Models.swift` is present and non-null after snake_case conversion,
and that every `Date` field parses with the app's ISO strategy.

**Result:** All contracts satisfied across Catalog, DrinkSession, Drink, VenueStop, BACPoint,
AthleteStub, ChaosBand, Athlete, Stats, PeriodSummary, CategoryBreakdown, TopVenue,
PersonalRound, WeekBar, Badge, Venue, VenueStanding, LeaderRow, Crew, CrewMember,
CrewStanding, Challenge, ChallengeStanding, Comment, CoachTake, Banter, TitleIdeas, HomeSafe,
HealthReply. This is what stands in for not being able to run the client.

---

### App icon

**Status:** PASS

**Description:** `make_icon.py` renders the 1024px icon with Pillow.

**Result:** Renders on brand — dark ground, neon corner pools, lit glass. Two revisions: the
first washed out to white from over-strong additive blobs, the second overshot the rim with
the surface highlight (now clipped to the glass mask).

---

## Not tested

- Building or running the iOS app. **Xcode is not installed** — only Command Line Tools —
  so there is no iOS SDK and no simulator. Expect a handful of iOS-specific compile fixes on
  the first real build.
- The live coach (no `OPENAI_API_KEY`), including whether `gpt-5.5` is reachable from your
  account. Override with `DRUNKVA_MODEL` if not.
- Anything about how the animations actually feel. They are written, not seen.

---

### macOS app build (`ios/make_mac_app.sh`)

**Status:** PASS

**Description:** Compiles all 23 Swift files with `swiftc` against the macOS SDK into a signed
`.app` bundle, icon converted from the iOS art via `sips`/`iconutil`. No Xcode involved. Added
a `#if os(macOS)` window frame so the phone layout is not stretched across a desktop display.

**Result:** Built, launched, and observed running. Confirmed on screen: the feed with the
gradient scope picker and glowing BAC wave; the session detail screen with a working MapKit
crawl map (numbered neon pin on real map tiles), the chaos dial, stat readouts and the
"Analyse this night" button; the custom tab bar. All against live backend data.

**Bug found and fixed:** the four-up stat row overflowed its columns on the detail screen —
"1h 54m", "1" and the labels "STD DRINKS ELAPSED VENUES" collided. `StatTile` labels now
clamp to one line with a minimum scale factor, and "std drinks" was shortened to "units".
Rebuilt and re-verified.

**Note:** this is the strongest evidence available without Xcode. It proves the SwiftUI code
compiles, links, lays out and talks to the backend correctly. It does not prove the iOS build.

---

### macOS sheet sizing

**Status:** FIXED (needs your eyes to confirm)

**Description:** Reported from a screenshot: the "New Session" sheet rendered enormously
oversized, roughly twice the width of the window behind it.

**Cause:** macOS-only. On iOS a sheet is handed the screen width; on the Mac build it is
presented in its own window and sizes to its content, so it never inherited the
`.frame(width: 430, height: 932)` that constrains the main window. Everything inside then
laid out for that inflated width.

**Fix:** added a `phoneSheet()` modifier (`Core/Theme.swift`) that pins a sheet to the same
phone frame on macOS and compiles to a no-op on iOS. Applied at all seven sheet call sites:
recorder, settings, session summary, drink picker, badges, home-safe, create-athlete.

**Note:** this bug does not exist in the iOS build — it is an artifact of running the phone
layout on a Mac.

---

### Photos: upload, downsize, serve

**Status:** PASS

**Description:** New `backend/media.py` plus routes for session photos and profile pictures.

**Result:** A 3024x4032 upload came back stored at 1200x1600; an avatar was squared to
512x512; both served over `/media/...` as `image/jpeg` with HTTP 200. A `text/plain` upload
was rejected with 400. EXIF is dropped on the way in (orientation is applied first), so phone
photos do not carry GPS or timestamps into other people's feeds.

---

### Share card render

**Status:** PASS

**Description:** Built an offline harness that pulls a real session from the running backend
and renders `ShareCardView` through `ImageRenderer`, exactly as the app does.

**Result:** 1080x1920 PNG - the size Instagram Stories wants. Photo backdrop, scrim, headline,
stats and the BAC curve all composited correctly.

**Bug found and fixed:** the four-stat row overflowed its columns, running "3h 28m" into the
venues "2". Dropped to three stats (venue *names* already appear above), added column spacing,
and added `scaledToFit()` inside a definite frame - without it `minimumScaleFactor` never
engages and the text simply draws past its column. Re-rendered and confirmed.

**Not tested:** the Instagram hand-off itself. It needs the iOS app and Instagram installed;
the Mac build saves a PNG instead.

---

### Auth: bearer tokens and ownership

**Status:** PASS

**Description:** Replaced the `X-Drunkva-User: <handle>` header - which was not authentication,
just an impersonation switch - with a bearer token minted at sign-up, stored in the keychain.
Added ownership guards to every mutating route.

**Result:** verified end to end with two accounts:

- sign-up returns a token; the token never appears in the user object, `/api/users`, or any
  other response
- `/api/auth/me` resolves a valid token; a junk token gets 401
- starting a session with no token: **401**
- a second account attempting `PATCH`, `POST /drinks` and `DELETE` on someone else's
  session: **403** on all three
- that account attempting to change another athlete's photo: **403**
- the target session was unchanged afterwards

**Known limits, deliberately:** no password, no recovery, no rate limiting, plain HTTP on the
LAN. Enough that two people on one backend cannot be each other; not enough for the internet.

---

### Fresh start

**Status:** PASS

**Description:** `backend/reset.py` wipes every table and the media directory. Seeding is now
opt-in (`DRUNKVA_SEED=1`) rather than automatic, so an empty database stays empty.

**Result:** `/api/users`, `/api/feed` and `/api/venues` all return `[]`; the media directory is
empty. The app shows the sign-up screen when there is no stored token.

---

### Summary screen had no way out

**Status:** FIXED

**Description:** Reported from a screenshot: stuck on the post-session summary. Its only two
controls were "Share to Instagram" and "Post to the feed" - both of which *do* something, and
neither of which reads as "leave".

**Fix:** added an X in the top-right corner. Relabelled the bottom button to "Done" with
"Already saved to your feed." underneath, because "Post to the feed" implied the session was
not saved until pressed - it was saved at finish.

**Also fixed:** the dismissal called `dismiss()` and `onDone()` in the same tick. SwiftUI does
not reliably unwind two nested sheets that way, so it could close the summary and leave you on
the recorder. It now drops the inner sheet, waits for its animation, then dismisses the outer.

---

### Chaos score inflated on backfilled sessions

**Status:** FIXED

**Description:** A session logged all at once scored 82/100 "Unhinged" for five drinks entered
in a single burst.

**Two separate bugs, found by decomposing the score:**

1. **Pace on zero elapsed time.** The score divides units by duration. With everything logged
   at once, duration was 0.4 minutes, so pace came out at ~26 drinks/hour and maxed that
   component. Logging a night after the fact scored wilder than living it. Pace is now only
   counted when at least 20 minutes of real time elapsed.

2. **Every morning hour treated as an all-nighter.** `wrapped = hour + 24 if hour < 12` was
   meant to wrap post-midnight hours onto the previous evening, but it caught the whole
   morning. Drinks logged at 09:42 were scored as hour 33 - worth **33 points on their own**.
   Now only 00:00-05:59 wraps; 06:00-17:59 earns nothing; 18:00+ counts from 22:00.

Verified across the day: 09:00-22:00 score 0, 23:00 scores 3, 02:00 scores 12, 05:00 peaks at
21, 06:00 resets to 0.

**Result:** the reported session went 82 "Unhinged" -> 54 -> **24 "Civilised"**. The same
drinks spread over a real four hours score 55 "Spicy", which is the right ordering.

---

### Lateness was measured in UTC

**Status:** FIXED

**Description:** Found while fixing the above. The server stamped `logged_at` in UTC and read
the hour off it, so "how late did it run" was wrong by the client's UTC offset - an 11pm pint
in London registered as 10pm, and mornings could wrap into the previous night.

**Fix:** the iOS client now sends `logged_at` and `started_at` as local time with an offset
(`2026-08-30T23:15:00+01:00`). `datetime.fromisoformat` keeps the offset, so `.hour` is the
local hour the drink was actually poured. Confirmed: the same instant reads as hour 23 local
where it previously read 22.
