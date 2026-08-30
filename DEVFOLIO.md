# Devfolio submission — paste-ready

https://devfolio.co/projects/drunkva-cef9/update

---

## Name
```
Drunkva
```

## Tagline
```
Strava, but for the pub. Log nights out like workouts.
```

## Repo link
```
https://github.com/pritipsingh/drunkva
```

---

## The problem Drunkva solves

```
Fitness apps have spent fifteen years perfecting the loop that makes people want to run: a
number that goes up, a feed of friends doing it too, and a machine that tells you how you did.

Drunkva points that entire loop at the thing people were already doing on Friday night.

You start a session, log drinks as you go, hop between venues, and finish it. You get a feed,
cheers instead of kudos, venues as segments with course records, crews instead of clubs,
challenges, trophies, personal rounds, and an AI coach that reads the night back to you.

The joke only works because the mechanics are real:

- Units are real US standard drinks: volume x ABV x 0.789 / 14g ethanol
- The curve on every card is a real Widmark BAC calculation, sampled at 41 points
- The "chaos score" is Strava's relative effort, rebuilt from volume, pace, venue-hopping and
  how late it ran, minus credit for drinking water
- The leaderboards actually rank people

There is also a serious edge to it. Everything above is a joke, but a drink tracker that shows
you a blood-alcohol number has one genuine responsibility, and the app takes it seriously: the
BAC readout is labelled as entertainment on every screen it appears on, the AI coach is
instructed never to imply someone is safe to drive, and there is a "Get home safe" screen that
drops the bit entirely and just tells you not to drive, to text someone where you are going,
and to eat something.
```

## Challenges I ran into

```
1. No Xcode, so the "iOS app" had nowhere to run.

The dev machine had Command Line Tools only, and the App Store copy of Xcode now requires
macOS 26.2 while the machine is on 14.4 — so installing it was a dead end, not a download.

The way out: Command Line Tools ships a working Swift compiler and the macOS SDK, and SwiftUI
is in it. So the same 25 source files compile into a real, signed, double-clickable macOS app
bundle via swiftc — no Xcode, no project file. That turned an unrunnable iOS project into
something that could actually be used against the live backend, which is how most of the real
bugs got found.

2. Auth that wasn't auth.

The first version identified users with an "X-Drunkva-User: <handle>" header. No secret —
anyone could send any handle and be anyone, and there were no ownership checks at all, so any
caller could edit or delete anyone else's session. Replaced with a bearer token minted at
sign-up, stored in the iOS Keychain rather than UserDefaults, and an ownership guard on every
mutating route. Verified with two accounts: 401 with no token, 403 on every cross-account
write, and the token scrubbed from every response but the one that mints it.

3. A chaos score that rewarded lying.

A session logged all at once scored 82/100 "Unhinged" for five drinks. Decomposing the score
found two stacked bugs. Chaos divides units by elapsed time, so logging everything in one
burst produced a pace of ~26 drinks/hour and maxed that component — backfilling a night scored
wilder than living it. And the wrap meant to push 2am onto the previous evening caught the
entire morning, so a 9:42am drink was scored as hour 33, worth 33 points on its own. Fixing
both took that session from 82 "Unhinged" to 21 "Civilised", while the same drinks spread over
a real four hours score 55 "Spicy" — which is the ordering you actually want.

That third one also surfaced a timezone bug: lateness was being read off UTC timestamps, so an
11pm London pint registered as 10pm. The client now sends local time with an offset.

4. Everything is drawn by hand.

No chart library, no UI kit, no asset packs. The animated aurora background, the glass that
fills with a wobbling liquid surface, the BAC curve, the chaos dial, the confetti, the 1080x1920
Instagram story card and the app icon are all generated in code with Canvas, Shape, Path,
TimelineView, ImageRenderer and Pillow.
```

## Technologies I used

```
Python, FastAPI, SQLite, Pillow, OpenAI, Swift, SwiftUI, MapKit, Keychain Services, ImageIO, PhotosUI
```

## About / description

```
Drunkva is a social drink-logging app built as a straight-faced parody of Strava, with the
mechanics actually implemented.

BACKEND — Python, FastAPI, SQLite. 37 endpoints, ~2,900 lines, no ORM. Every number is
computed server-side so the client just renders: standard drinks, the sampled Widmark BAC
curve, the chaos score, week streaks, personal rounds, trophy progress, venue course records
and challenge standings are all derived rather than stored.

CLIENT — SwiftUI, ~6,000 lines across 25 files. MapKit draws the crawl between venues. Every
other visual is hand-drawn.

AI — a coach endpoint sends the already-computed session summary to an LLM and gets back a
headline, a verdict, a highlight, a practical nudge and a prediction about tomorrow morning.
Two more agents write comment suggestions and Strava-style session titles ("Negative Split
Negronis", "Long Slow Distance Wine"). The model never sees raw data and never invents a
number — everything countable is counted in Python first, and the model only reacts to the
figures it is handed. With no API key it falls back to deterministic offline takes rather
than failing.

AUTH & PRIVACY — bearer token minted at sign-up, stored in the Keychain, ownership checked on
every mutating route. Uploaded photos are downsized and stripped of EXIF server-side, so the
GPS coordinates and timestamps in a phone photo never reach anyone else's feed.

SHARING — renders a 1080x1920 story card with your photo, the stats and the BAC curve, and
hands it to Instagram Stories via the pasteboard, falling back to the system share sheet.

Run it with ./run.sh and the backend serves on :7799 with interactive docs at /docs. The
database starts empty; reset.py --demo loads a world of 7 athletes and ~140 sessions.
```

---

## Honest note for the "what's built" question, if asked

```
The backend is complete and every endpoint has been exercised, including the auth model. The
app runs natively on macOS, built from the same SwiftUI sources as the iOS target, and has
been used against the live backend.

The iOS target itself has not been compiled — the Xcode project is configured for iOS 17, but
the dev machine has Command Line Tools rather than Xcode, so the iOS build has never run.
Expect a small number of iOS-specific fixes on first build. The Instagram hand-off is untested
end-to-end for the same reason; the Mac build saves a PNG instead.
```

## Cover image
`ios/cover.png` (1920x1080) — generated by `ios/make_cover.py`

## Logo
`ios/Drunkva/Assets.xcassets/AppIcon.appiconset/AppIcon.png` (1024x1024)
