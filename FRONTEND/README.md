# WAY

A productivity app where the day's workload changes with the environment you
are in. Flutter port of the interactive prototype: same four screens, same
mechanics, same visual identity.

## Running

```bash
flutter pub get
flutter run
```

Requires Flutter 3.19 or later (it uses `DragTarget`'s `onAcceptWithDetails`,
`PopScope` and Dart 3 patterns).

If the platform folders are missing:

```bash
flutter create --project-name way .
flutter pub get
```

`flutter create` does not touch `lib/` or `pubspec.yaml` if they already exist.

## Analytics (PostHog)

Anonymous usage stats go to PostHog's EU cloud, and only after the user opts in
(onboarding step or the switch in Account). Without a key the feature is off
entirely: no SDK setup, no consent step, no switch. Put the project API key
(PostHog → Settings → Project → Project API key, starts with `phc_`) in
`FRONTEND/posthog.json`, which is git-ignored:

```json
{ "POSTHOG_KEY": "phc_xxx" }
```

and pass it only to release builds:

```bash
flutter build appbundle --release --dart-define-from-file=posthog.json
flutter build ipa --release --dart-define-from-file=posthog.json
```

Plain `flutter run` stays without a key, so development never sends events.

`POSTHOG_HOST` overrides the default `https://eu.i.posthog.com`. Events are
anonymous (no identify, no person profiles, no session replay) and never carry
task, goal or place names. See `lib/services/analytics.dart`.

## Structure

```
lib/
  main.dart              startup: reads the store before the first frame
  app.dart               MaterialApp, single theme
  theme/                 WAY palette as a ThemeExtension + Manrope and Space Mono
  models/                Task, Place, Criterion, app state, tutorial state
  data/                  dates, icons, populated demo and empty store
  state/                 Riverpod providers, the single write path
  fx/                    notification capsule, confetti, cards, anchors
  onboarding/            spotlight and first-run steps
  screens/               Home, Tasks, Places, Trend and the three wizards
  widgets/               ring, trend curve, day flower, cards
  sheets/                modal sheets
```

### State

A single `NotifierProvider` holds everything in an immutable `AppData`. Every
write goes through `AppController`, which updates the state and saves it to
`shared_preferences`. Derived reads — the day's score, tasks in the current
load, days in a row, the candidate for a level up — all live in the
`AppStats` extension: the product rule lives in one place and no screen
computes it its own way.

The prototype's two modes (**Proxy** and **Configure from scratch**) have
separate stores, so switching from one to the other does not destroy the work
done in the other. You switch them from the profile sheet, by tapping the
avatar on Home.

## What was ported

- **Four screens** you move between with a swipe or the pill bar.
- **Core Session**: drag a task from the list onto the hub to put it in the
  core, and drag a chip out to remove it. The dragged payload carries its
  origin, so the two targets never get mixed up.
- **Environments** with an activation hub, one environment at a time.
- **Home**: a ring that can go past 100%, execution with a check or a counter,
  a threshold notch on the bar, a period curve for 7 / 30 days and 12 months
  with a cursor to read single values.
- **Three-level feedback**: threshold passed, task completed (confetti from the
  tapped point), daily target reached (ring, confetti, fluid-background card).
  Plus the level up, with confetti falling from the capsule.
- **First-run tutorial**: a cut-out spotlight on the real element — no clones,
  no duplicated calls to action — and a guided wizard in **4 screens** (6 if
  you choose Measure), with an always-visible progress bar. The task icon is
  guessed from the name as you type.

## Differences from the web prototype

- **The Dynamic Island.** On a real phone it is a system area: a Flutter app
  cannot draw inside it. `IslandBanner` is its honest counterpart, a capsule
  that grows from under the status bar with the same shape and the same
  behavior. A real Live Activity would need ActivityKit behind a platform
  channel, iOS 16.1+ only.
- **The iPhone mockup is gone**, and rightly so: it was a presentation
  artifact of the web prototype. Here the app *is* the phone.
- Icons are Material instead of the hand-drawn SVGs. The key goes into the
  JSON, the icon does not: the icon set can change without migrating data.
- Fonts come from `google_fonts`, downloaded on first launch. To ship the
  app offline, put the .ttf files in `assets/fonts/`, declare them in
  `pubspec.yaml` and change the two functions in `theme/way_theme.dart`.
- Confetti is a `CustomPainter` with a `Ticker` that stops by itself,
  instead of the web canvas.

## Still missing

- The environment band under the trend curve: without it, coming back home
  still shows up as a bad week.
- Automatic or retroactive environment switching.
- The minimum threshold does not affect the score yet: `AppStats.percentOf`
  uses only the target. The rule must be decided before implementing it.
- Checking the criteria when marking something "done".
- The Trend section, intentionally empty.
