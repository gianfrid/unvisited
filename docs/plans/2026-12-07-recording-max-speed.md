# Recording stats: max speed row

Implements: —

The expanded stats panel while recording (`stats_panel.dart`) shows avg speed,
distance, elapsed, moving time and altitude. The session's engine already fuses
a speed per accepted fix (`currentSpeed`, shown as the headline in the top
bar), but never remembers the highest one — so "how fast did I go?" is
unanswerable until the track is looked up elsewhere. Add a session-level peak
speed and one panel row for it.

## Decisions

- **Engine owns the number, as for every other stat.** New getter
  `RecordingSession.peakSpeed` (m/s, `double?`), named `peakSpeed` because
  `maxSpeedMps` is already the engine's outlier cap and the two must not be
  confused. It is the maximum *fused* speed over accepted fixes — the same
  value the headline shows — so panel and top bar can never disagree about
  what the fastest reading was. Updated on every fix that sets
  `_currentSpeed`, i.e. every accepted fix except the first (nothing bridged
  yet).
- **Only measured stretches count.** The peak does not take the first fix
  after a resume or a lost-fix segment break (the gap bridges unrecorded
  time, exactly like `elapsed`/`movingTime`, and the implausible
  displacement-over-gap that a break allows would otherwise plant a fake
  record). A sensor-reported speed after a resume is a real reading, but the
  symmetric rule is simpler to reason about and matches "statistics measure
  only what was recorded" in the class doc.
- **Guard against a sensor-only spike.** The outlier filter judges *implied*
  speed, so a fix can carry a wild reported `speed` with a sane displacement.
  The peak therefore takes a fused value only when it is at or below
  `maxSpeedMps` (the engine's own "implausible" cap). This stays one
  comparison; no new filter, no new constant.
- **Panel row order**: avg speed / max speed on the first row (the two speeds
  together), then distance / elapsed, then moving / altitude. Six stats fill
  three rows exactly, so the card does not grow and the two-column grid that
  keeps the bottom overlay column short is unchanged. Value formatting reuses
  the existing `kmh` helper: `'—'` until a speed is measured, one decimal.
- **Strings** go in `app_strings.dart` in both languages: `statMaxSpeed`
  ("Max speed" / "Velocità max"), added to the coverage map in
  `test/app_strings_test.dart`.
- Session-scoped like the rest: a new `RecordingSession` starts with
  `peakSpeed == null`; a pause does not reset it (it is the session's record,
  not the segment's).

## Steps

1. `lib/recording/recording_session.dart` — add `peakSpeed`/`_peakSpeed` next
   to `currentSpeed`, with its doc comment (fused speed, continuous stretches
   only, `maxSpeedMps` guard); update it in `processFix` where `_currentSpeed`
   is set, under the same `!brokeSegment && !resumedAfterPause` condition as
   the timer; mention the stat in the class-level statistics paragraph.
2. `lib/l10n/app_strings.dart` — declare `statMaxSpeed` next to
   `statAvgSpeed`, implement in `AppStringsEn` and `AppStringsIt`.
3. `lib/ui/stats_panel.dart` — insert `(strings.statMaxSpeed, kmh(session.peakSpeed))`
   right after the avg-speed row.
4. `test/app_strings_test.dart` — add `'statMaxSpeed': s.statMaxSpeed` to the
   coverage map.
5. `test/recording_session_test.dart` — new tests: the peak tracks the high
   reading and holds when speed drops; it ignores the first fix (no bridge
   yet); it does not take the fix bridging a pause or a fix-loss break; it
   ignores a fused value above `maxSpeedMps`; rejected outliers leave it
   untouched.
6. `test/map_page_test.dart` — in the existing "expands into the stats panel"
   test assert the "Max speed" label and its value (the 1 m/s stream reads
   `3.6 km/h`, on the same row as the 40.0 km/h average).
7. `ARCHITECTURE.md` — update the Dashboard paragraph's panel row list
   (avg speed, **max speed**, distance, elapsed/moving, altitude).

`flutter analyze` and `flutter test` must be clean; no package changes, no
docs/SPEC semantic change (SPEC says nothing about which rows the panel has).
