# Fix the recording_controller_test 'start' race failing on the Windows runner

Implements: —

## Why

The `windows` job of the Tests workflow failed on the README commit
(46512439603, 580 passed / 1 failed):

```
recording_controller_test.dart: start a second start is refused while one
session runs
  Expected: an object with length of <1>
    Actual: []    (test/recording_controller_test.dart:83)
```

The same test was green on the previous windows run (`02924af`), so it is a
latent race, not a regression:

- `startRecording` (lib/ui/recording_controller.dart:142-148) creates the
  staging file via `FileStageSink(file)` → `file.openWrite()`. That opens the
  file **asynchronously** — nothing is written until the first accepted fix
  (the GPX header rides the first `appendPoint`), and even the file's creation
  completes on the dart:io event loop, not in `startRecording`'s body.
- `startRecording` returns as soon as `session.start(...)` subscribes; it does
  not await any file IO (by design — the stop/salvage paths own flushing).
- The two tests in the group then call `stagedDir().listSync()`
  synchronously. On Linux the open lands fast enough to win; on the Windows
  runner it does not, so `listSync()` returns `[]` before the file exists.

## Audit (why only these two lines)

Every other `stagedDir().listSync()` in the file is already settled:
- `feed()` (the helper used by the live-fixes/stop/discard groups) ends with
  `await pumpEventQueue()`, and `stopRecording`/`discardRecording` await the
  sink's close before returning.
- The salvage tests create their staged files with `writeAsStringSync`/
  `writeAsBytesSync` — synchronous, no race.
- `test/app_model_test.dart` and `test/map_page_test.dart` never inspect the
  staged directory right after `startRecording` (map_page only pumps frames).

So the fix is confined to the group `start` in `test/recording_controller_test.dart`:
line 71 (`stages a file under recording/ and reports its name`) and line 83
(`a second start is refused while one session runs`).

## Steps

1. `test/recording_controller_test.dart`, group `start` — after each
   `startRecording(...)` call (both tests), `await pumpEventQueue();` before
   the `stagedDir().listSync()` assertion, with a one-line comment at the
   first site: the staged file's open is asynchronous (`FileStageSink` →
   `openWrite`), so the directory listing must wait for the event loop —
   the Windows runner loses the race without it. `pumpEventQueue()`
   (test_api 0.7.14: 20 chained event-loop turns) is the file's existing
   idiom and ample for one file open; no helper needed for two call sites.
2. No production change: `startRecording` behaves correctly (the stop/salvage
   paths own the file's lifecycle); the race exists only in the assertions.

## Verify

- `flutter analyze` clean, `flutter test` green locally (offline default).
- The race is removed by construction (no synchronous assertion on the
  staged directory remains anywhere in the suite); the Windows runner
  confirms on the next push.

## Not doing

- The `Rolling release APK` 429 (`repo.maven.apache.org` rate-limiting the
  runner during the included Flutter Gradle build's Kotlin resolution) is out
  of scope here — retry the failed run later, and only consider a mirror
  (`maven-central.storage-download.googleapis.com` via an init script) as a
  separate task if the 429s persist.
- No TODO.md entry: the unit completes with this commit; the flake's
  history lives in the commit message and this plan.

## Commit

`Fix the recording start test race: wait for the staged file's async open`
(plan file rides in it).
