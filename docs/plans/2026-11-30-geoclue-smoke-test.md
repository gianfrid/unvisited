# Live GeoClue smoke test (opt-in, like the tile-server checks)

Implements: — (direct request, 2026-11-30)

## What

Add `test/geoclue_smoke_test.dart`: a live check of the desktop Linux
location plumbing against the real system bus — `GeocluePositionSource.probe`
(client start/stop, i.e. the polkit ask), `currentLocation` (one-shot fix or
a classified `GeoclueLocateException`), and the update stream's subscription.

Opt-in via `--dart-define=GEOCLUE_SMOKE_TESTS=true`, exactly the
`TILE_SERVER_TESTS` pattern in `test/tile_server_test.dart`, so the default
`flutter test` stays offline and deterministic (CI runners have no geoclue).
Run manually on a desktop Linux session with geoclue running:

    flutter test --dart-define=GEOCLUE_SMOKE_TESTS=true test/geoclue_smoke_test.dart

## Steps

1. `test/geoclue_smoke_test.dart` (new), `skip:` gated on the dart-define:
   - probe returns true within 30 s (assert; a machine without geoclue is
     not a valid smoke host);
   - `currentLocation` either returns a fix (assert finite lat/lon, and the
     `positionFixFrom` mapping agrees) or throws `GeoclueLocateException`
     with `denied` — the only failure compatible with a passing probe;
   - the stream: first update within 20 s asserts a fix; a `TimeoutException`
     is accepted as "static backend" (GeoClue emits `LocationUpdated` only
     when the fix changes, e.g. GeoIP-only hosts) — the smoke verifies the
     plumbing, not backend mobility.
2. Verify both ways: default `flutter test` skips the file's tests; the
   opt-in run on this host (geoclue present) passes for real.
3. `flutter analyze` clean; commit plan + test together.
