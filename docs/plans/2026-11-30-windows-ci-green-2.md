# Windows CI green, residual: dispose the inline AppModel in app_model_test

Implements: TODO.md #windows-ci-green (reopened)

## What

After f483947, the `windows` job of the Tests workflow (run 46459724140 on
f483947) is down from 17 to 13 failures — all in `test/app_model_test.dart`,
all `PathAccessException` errno 32 while deleting the temp root or the
copied `roads/a.unvisited-roads` file. Root cause: that file builds its
`AppModel` inline in `setUp` (line ~133) and its `tearDown` only deletes
the root — the model is never disposed, so when a test activates a region
(`model.setRoadFile(...)`, 4 call sites) the `RoadStore`'s
`RandomAccessFile` stays open and blocks deletion on Windows.
`helpers.createModel` already got `addTearDown(model.dispose)` in f483947
(teardowns run LIFO, so dispose lands before the root delete), and every
other test file goes through `createModel` — map_page_test's single
`setRoadFile` no longer fails.

## Steps

1. `test/app_model_test.dart`: in the top-level `tearDown`, dispose the
   model before deleting the root:
   `tearDown(() { model.dispose(); root.deleteSync(recursive: true); });`
   (The other inline models — reloaded/after/geoclueModel — never open a
   road store, so they need nothing.)
2. Gate: `flutter analyze` clean, `flutter test` green locally (581).
3. Commit the plan + the one-line fix, and remove the reopened
   `windows-ci-green` entry (and its section) from TODO.md in the same
   commit. Push and watch the `windows` job go green.

## Verification

- Local analyze + full suite green; the decisive check is the windows job
  of the next Tests run on windows-latest.
