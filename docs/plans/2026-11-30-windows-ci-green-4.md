# Windows CI green, residual 3: close the road store before deleting its file

Implements: TODO.md #windows-ci-green (reopened)

## What

Windows job on 8df83a5 (run 46465887773 attempt 2): 3 failures left, all in
the "road data settings" group of app_model_test, locked path
`<root>/roads/a.unvisited-roads` (PathAccessException errno 32). This is a
real production bug, not test hygiene: on Windows an open file cannot be
deleted, and the app deletes the previous region's stored copy while the
model's `RoadStore` still has it open:

- `AppModel.activateRoadFile` calls `store.adoptRoadFile(pickedPath)` —
  which `deleteSync`s the previous region's copy (`TrackStore.adoptRoadFile`)
  — *before* `setRoadFile(storedPath)` closes the old store.
- `AppModel.removeRoadFile` calls `store.clearRoadsFile()` (deletes the
  copy) *before* `setRoadFile(null)` closes the store.
- The "gone from disk" test does `stored.deleteSync()` while the model's
  store is open.

## Steps

1. `lib/ui/app_model.dart`:
   - `activateRoadFile`: insert `setRoadFile(null);` (closes the previous
     handle, clears matcher/coverage) before `store.adoptRoadFile(...)`,
     with a comment that on Windows an open file cannot be deleted.
   - `removeRoadFile`: swap the two lines — `setRoadFile(null)` first, then
     `await store.clearRoadsFile()`.
2. `test/app_model_test.dart` "a road file gone from disk…": close the
   handle before simulating the external deletion —
   `model.setRoadFile(null); stored.deleteSync();` (the assertions about
   `reloaded` falling back are unchanged).
3. Gate: `flutter analyze` clean, `flutter test` green locally (581).
4. Commit the plan + fix, remove the reopened `windows-ci-green` section
   from TODO.md in the same commit, push, watch the windows job go green.

## Verification

- Local analyze + full suite green; decisive check is the `windows` job of
  the next Tests run on windows-latest. This also fixes region
  swap/remove in the real app on Windows.
