# Overload

A training log built around one question: **did you beat last time?**

Start today's day of your split and every set is already filled in with the
number to beat, worked out from your last session. Log a set with one tap,
or change the numbers if the day went differently. Over the weeks, the
Progress tab shows whether you're actually getting stronger.

## How it decides what to suggest

Overload uses **double progression**, the simplest progressive-overload rule
that keeps working for years:

1. Each exercise has a rep range, for example 6–10.
2. Keep the weight and add a rep to each set until **every** set reaches 10.
3. Then add one weight step (2.5 kg by default) and start again at 6.

The rule lives in [`lib/domain/progression.dart`](lib/domain/progression.dart).
It is pure Dart, has no clock or database, and is fully unit-tested. Every
exercise card shows the reason for its suggestion in one line.

A set counts as **beaten** when you did more reps at no less weight, or more
weight for at least the same reps. When a set is heavier but has fewer reps,
the estimated one-rep max (Epley) breaks the tie.

## Features

- A fixed split that repeats in order (Push / Pull / Legs, Upper / Lower,
  Full body, or your own). The next day is suggested automatically.
- Sessions pre-filled with today's targets, with last time shown under each
  exercise.
- One-tap logging, big steppers for edits, and a live "beat / matched /
  below" mark on each set.
- An end-of-workout report: sets beaten, volume compared with last time, and
  new records.
- Progress: an 8-week strength trend, weekly volume, and per-exercise charts
  (estimated max, top weight, volume) with records and full history.
- A bodyweight log with a trend chart.
- Fully offline. All data is stored on the phone, with a JSON backup you can
  export and restore.

## Stack

Flutter · Drift (SQLite) · flutter_bloc · go_router · get_it · fl_chart

```
lib/
  domain/     progression rules and stats: pure Dart, no Flutter
  data/       repositories (the only code that touches SQL), backup, templates
  features/   screens, one folder per area
  core/       theme tokens, motion primitives, shared widgets, routing, DI
```

## Development

```
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # after table changes
flutter analyze
flutter test
```
