# Windows CI green, residual 2: dispose every inline AppModel in app_model_test

Implements: TODO.md #windows-ci-green (reopened again)

## What

Windows job on 4710981 (run 46461313966): 4 failures left, all in the
"road data settings" group of `test/app_model_test.dart`. Locked path:
`<root>/roads/a.unvisited-roads` (errno 32). Those tests build
`reloaded = AppModel(TrackStore(root))` and `await reloaded.load()`; with a
`roadsFile` persisted in the index, `load()` re-activates the region
(`RoadStore.open` on the app-root copy) and the model is never disposed,
so the handle stays open and Windows refuses to delete the root.
4710981 already disposes the top-level `model` in `tearDown`; the inline
`reloaded`/`after` models (~15 `AppModel(TrackStore(root))` sites) are the
remaining leak. (The `geoclueModel` instances take extra ctor args and
never activate roads on a fresh root — they can stay as-is.)

Separate observation: the ubuntu `test` job on the same run flaked once
(`recording_controller_test` "a second start is refused…", staged dir
listed empty). The 4710981 diff does not touch that file and it passes 5/5
locally — treat as a flake, rerun the job to confirm green; only dig in
if it recurs.

## Steps

1. `test/app_model_test.dart`: add a local helper
   `AppModel newModel() { final m = AppModel(TrackStore(root)); addTearDown(m.dispose); return m; }`
   and replace every inline `AppModel(TrackStore(root))` with `newModel()`
   (the setUp model keeps its explicit args and is disposed in tearDown).
2. Gate: `flutter analyze` clean, `flutter test` green locally (581).
3. Commit the plan + fix, remove the reopened `windows-ci-green` section
   from TODO.md in the same commit, push, and watch the windows job. Also
   rerun the ubuntu `test` job of run 46461313966 once the run completes,
   to confirm the flake is green on retry.

## Verification

- Local analyze + full suite green.
- Decisive: `windows` job of the next Tests run green; ubuntu job green on
  rerun (flake) or re-investigated if it recurs.
