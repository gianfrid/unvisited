# Track info: load (heal) the file on Info, so Max speed is populated

Implements: —

Reported: max speed appears only for tracks that have been selected/opened on
the map — pressing Info on an untouched track shows `—`.

Cause: the value is catalog metadata, and the catalog heals only in
`TrackStore.loadPoints` (the one place a stored file is opened). The map
overlay calls it for every *visible* track at startup, so those heal at once;
a track the map never opened — hidden, or one imported before the
`peakSpeedMps` field existed — keeps `null` and the dialog renders `—`. The
dialog itself deliberately reads the catalog only and never touches the file.

Fix: make Info the second heal trigger. Tapping Info loads the track first
(parse → heal → persist), then builds the dialog from the now-complete entry.
Still no re-parse per tap: the point cache is the gate, and every cache fill
goes through `loadPoints` (heal site) or a fresh import (fields just
computed), so "cached ⇒ complete" holds.

## Decisions

- **`AppModel.ensureTrackLoaded(StoredTrack)`** is the new read path: no-op
  when the track's points are already cached; otherwise `store.loadPoints(t)`
  (which heals and saves the index), `imports.rememberPoints` with the parsed
  points so a second Info tap and a later map draw are free, then
  `notifyListeners()` — the heal can fill the tile's own subtitle (duration
  goes `—` → value), and the drawer must not stay stale behind the dialog.
  One rebuild on an un-opened track's first Info is the cost.
  - A missing/unreadable file returns null: rows keep `—`, which is honest;
    no exception path is added.
  - `pointsOf` is *not* reused as-is: it is the picking/geometry path and
    would silently skip the notify; but the cache key and value shape match,
    so the two share the cache.
- **Sync, no spinner.** `loadPoints` is synchronous and takes milliseconds on
  a typical file (the same parse the map does at startup); the dialog is built
  after the call, so rows read healed values on first paint.
- **The playback gate stays read-only** (a legacy entry still greys the replay
  until something opens the track); the Info path is the only new trigger, so
  no other behavior shifts.
- Doc comments corrected where they claim the info dialog never opens files:
  `_showInfo` in `track_list.dart` and the storage paragraph in
  `ARCHITECTURE.md` (also stating Info now heals, not just the overlay).

## Steps

1. `lib/ui/app_model.dart` — add `ensureTrackLoaded` (near `pointsOf`, under
   the catalog section) with the doc comment above.
2. `lib/ui/track_list.dart` — first line of `_showInfo`:
   `model.ensureTrackLoaded(track);`, then update its doc comment (rows come
   from the catalog, which this call has just healed).
3. `ARCHITECTURE.md` — storage paragraph: the info dialog's rows are catalog
   metadata, and tapping Info loads-and-heals a track the overlay never
   opened (the self-heal trigger list becomes: the overlay at startup, and
   the Info dialog); keep the playback gate's read-only statement.
4. Tests:
   - `test/app_model_test.dart` — legacy entry: import a fixture, strip
     `peakSpeedMps` (and `visible`) from `index.json`, reload a fresh
     `AppModel`, assert the field is null, call `ensureTrackLoaded`, assert it
     is filled, the index persisted it (fresh `TrackStore().load()`), and that
     the parsed points landed in the cache (second call is a no-op — e.g. a
     counter-free proxy: delete the stored file, call again, the field stays).
   - `test/map_page_test.dart` — regression for the report: build the legacy
     hidden-entry catalog, pump the page (nothing loads it: hidden), open the
     drawer, Info → the "Max speed" row shows a km/h value and no `—` appears,
     and the tile's duration subtitle is healed too.
5. `flutter analyze` + `flutter test` clean. Plan file committed with the
   change.

No string, storage-format or SPEC changes.
