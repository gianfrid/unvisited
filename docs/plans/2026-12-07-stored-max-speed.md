# Stored tracks: peak speed in the info dialog

Implements: —

The live recording panel now shows a Max speed row
(`docs/plans/2026-12-07-recording-max-speed.md`), but a saved track's info
dialog still knows nothing about it: `StoredTrack` carries distance, duration
and moving time only, and the dialog deliberately never re-parses the file.
Close that gap: persist the file's own peak speed at import, heal legacy
indexes on first open like the other timeline fields, and add one info-dialog
row.

## Decisions

- **The stored number is derived from the file, not from the session.** The
  finalized GPX staging writes no `<speed>` element
  (`staging_gpx.dart`), and the parsers drop any format's reported speed, so
  the only honest cross-format source is displacement between consecutive
  timestamped points — the same measurement `movingSeconds` already makes.
  Consequences, to be documented at the getter:
  - it can differ from the live panel's value (fused/sensor-preferred, and the
    staging thins points at 12 m), and that is correct: the file is what the
    saved track *is*, so "what does this track's file say" is the question the
    info dialog answers;
  - **no `maxSpeedMps` cap here.** Imported files were never outlier-filtered
    (distance and moving time are not either), so a source's own noise point
    shows for what it is instead of being silently clipped. Symmetry with the
    engine's filter would require filtering on import — out of scope, and it
    would change existing tracks' distance/timeline semantics.
- **Naming**: `peakSpeedMps` on `TrackData` and `StoredTrack`, index key
  `'peakSpeedMps'`. Same word the session stat uses (`peakSpeed`), and the
  `Mps` suffix plus the `peak` spelling keeps it clearly distinct from
  `RecordingSession.maxSpeedMps`, which is the outlier *cap*, not a stat.
- **Rule mirrors `movingSeconds`**: consecutive points with timestamps,
  positive gaps only; a gap greater than `segmentBreakGap` spans unrecorded
  time and contributes nothing; otherwise step haversine / gap seconds, keep
  the maximum. Null when no usable pair exists (no timestamps, or a single
  point) — never a fabricated 0.
- **Legacy entries**: `StoredTrack.peakSpeedMps` is nullable and healed in
  `loadPoints` exactly like `durationSeconds`/`movingSeconds` — fill only
  when null, persist once, never overwrite a set value. Older tracks therefore
  show `—` until they are drawn on the map once, the existing self-healing
  behavior for every timeline field.
- **Dialog row** goes after Average speed, same formatter convention as the
  panel: `—` when null, else one decimal `X.X km/h`. Label `infoMaxSpeed`
  ("Max speed" / "Velocità max"), matching the panel's wording so the two
  readings are recognizably the same stat.

## Steps

1. `lib/models/track.dart` — add `double? get peakSpeedMps` with the rule and
   the "file-implied, not the live fused value" note in its doc comment;
   single pass, no intermediate allocation.
2. `lib/storage/track_store.dart` —
   - `StoredTrack`: `double? peakSpeedMps` field + optional constructor param,
     `toMap`/`fromMap` (null-tolerant parse like `movingSeconds`);
   - `importBytes`: pass `peakSpeedMps: data.peakSpeedMps` when building the
     entry;
   - `loadPoints`: heal a null `peakSpeedMps` from `data.peakSpeedMps`, and
     extend the method's doc comment's heal list.
3. `lib/l10n/app_strings.dart` — declare `infoMaxSpeed` beside `infoAvgSpeed`,
   implement in `EnglishStrings` ("Max speed") and `ItalianStrings`
   ("Velocità max").
4. `lib/ui/track_list.dart` — one `_infoRow(strings.infoMaxSpeed, …)` after
   the average-speed row (`—` / `X.X km/h`); update `_showInfo`'s doc comment
   listing the rows.
5. Tests:
   - `test/track_moving_time_test.dart` — new group for `TrackData.peakSpeedMps`:
     constant-pace walk returns the step speed; the fastest step wins over a
     later slow one; a gap beyond `segmentBreakGap` contributes nothing (a
     fast jump across a break is not a record); missing timestamps / a single
     point return null; zero and negative gaps are skipped.
   - same file's store group (or `test/track_importer_test.dart`) — import
     persists the value; `loadPoints` heals a null (legacy entry) and never
     overwrites a set one.
   - `test/app_strings_test.dart` — `'infoMaxSpeed': s.infoMaxSpeed`.
   - `test/map_page_test.dart` — the "track info dialog shows the catalog
     metadata" test asserts the "Max speed" row and its value on the
     `morning_walk.gpx` fixture (~132 m per 60 s ⇒ 7.9 km/h), and the
     no-`—`-anywhere assertion still holds.
6. `ARCHITECTURE.md` — the catalog/index section and the tracks-drawer info
   dialog description: list the persisted peak speed next to moving time, and
   state that it is file-implied.

`flutter analyze` and `flutter test` must be clean. No package changes, no
change to import parsing or the track file format.
