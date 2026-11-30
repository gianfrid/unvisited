# Windows CI green: fix the 17 windows-job test failures (3 root causes)

Implements: TODO.md #windows-ci-green

## What

The first `Tests` run with the new `windows` job (run 46456347592) failed 17
tests on `windows-latest`, all `PathAccessException` errno 32 (a file/dir
with an open handle cannot be deleted on Windows) plus one hash-length
failure. ubuntu and macOS jobs pass; locally all 580 pass because
Linux/macOS allow deleting open files. Root causes, verified in code:

1. **RoadStore handle leaks past model lifetime** (14 app_model_test
   failures): `RoadStore.open` keeps a `RandomAccessFile` until `close()`;
   `AppModel.setRoadFile` closes the previous store on swap, but
   `AppModel.dispose()` does not close `_roadStore`, and the test helper
   `createModel` never disposes the model — so region-activating tests
   leave the handle open and the temp-root teardown delete fails on
   Windows.
2. **Staged GPX deleted before its sink close lands** (2
   recording_controller_test failures): `StageSink.close()` is `void`;
   `FileStageSink.close()` only queues `_iosink.close()`, and
   `GpxStageWriter.finalize()` awaits the flush but not the close — so
   `discardRecording`'s `file.deleteSync()` races the close (errno 32 on
   Windows). Production-relevant on Windows too (stop/salvage delete the
   staged file right after stop).
3. **Fixtures converted to CRLF + signed-hash formatting** (1
   track_importer_test failure): no `.gitattributes`, so a Windows
   checkout (autocrlf=true) rewrites the text fixtures (GPX/TCX/JSON road
   file) to CRLF, changing their bytes — and the changed bytes hashed to a
   negative FNV-1a, which `contentHash` formatted as `"-<hex>"` (17 chars)
   because the `& 0xFFFFFFFFFFFFFFFF` mask is a no-op on Dart's signed
   64-bit ints. Latent on all platforms: any negative hash yields a bad
   id.

## Steps

1. `lib/storage/track_store.dart` — `contentHash`: format with
   `hash.toUnsigned(64).toRadixString(16).padLeft(16, '0')` so the id is
   always 16 hex chars.
2. `.gitattributes` (new): `test/fixtures/** -text` so Windows checkouts
   keep fixture bytes byte-identical to Linux/macOS.
3. `lib/recording/staging_gpx.dart` — `StageSink.close()` becomes
   `Future<void> close()`; `FileStageSink.close()` returns the queued
   `_iosink.close()` future; `MemoryStageSink.close()` becomes async;
   `GpxStageWriter.finalize()` awaits `_sink.close()`. Update the class
   doc comment (the close is now awaited, not just flush).
4. `lib/ui/app_model.dart` — `dispose()` also closes `_roadStore`.
   `test/helpers.dart` — `createModel` registers `addTearDown(model.dispose)`.
5. Gate: `flutter analyze` clean, `flutter test` green locally (580).
   Commit plan + changes and remove `windows-ci-green` from TODO.md in
   the same commit. Then push and watch the windows job go green.

## Verification

- Local analyze + full test run must stay green (behavior on Linux/macOS
  is unchanged: handles were already released by process exit there).
- The decisive check is the `windows` job of the next Tests run on
  windows-latest — I will watch it after pushing.
- Unit-testable bits: add/adjust a contentHash test asserting the id is
  always 16 hex chars (the negative-hash case is reachable only via
  specific bytes — assert the format contract with a synthetic byte list
  that hashes negative, or simply assert `RegExp(r'^[0-9a-f]{16}$')` on
  the fixture hashes).
