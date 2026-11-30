# Fix order-dependent camera-refit assertion caught by the new CI

Implements: — (found while validating `2026-11-30-ci-tests.md` in PR CI)

## What

The first live run of the new Tests workflow (PR #6, run 46431715557)
failed one test that passes locally:
`test/app_model_test.dart` "importFromDirectory exposes the new tracks
for camera refit" — `Expected: not <52.52>, Actual: <52.52>`.

Root cause: `ImportCoordinator.importFromDirectory` iterates
`dir.list()` in raw OS enumeration order (no sorting,
`lib/ui/import_coordinator.dart:182`), so `lastImportedPoints.first`
depends on the filesystem. The staged `morning_walk.gpx` starts at
lat 52.52000 — coincidentally the Berlin default center — so on the CI
runner (different enumeration order than the dev host) the first
imported point was 52.52 and the `isNot(52.52)` assertion failed.

## Steps

1. `test/app_model_test.dart` only: replace the order-dependent
   `expect(model.lastImportedPoints.first.latitude, isNot(52.52))`
   with an order-independent set assertion that keeps the test's intent
   ("coordinates come from the imported fixtures, not the Berlin start
   position"): assert the Paris fixture point is present, e.g.
   `expect(model.lastImportedPoints.any((p) => (p.latitude - 48.8583).abs() < 1e-6), isTrue)`.
2. Deliberately NOT changing the app: sorting `dir.list()` in
   `importFromDirectory` would make import order deterministic, but
   that is a product behavior change and out of scope here — the test
   must not depend on enumeration order either way.
3. Verify: `flutter analyze` clean; `flutter test test/app_model_test.dart`
   passes locally; full `flutter test` still 580 passed / 7 skipped.
4. Commit plan + fix, push to `test-ci`, and watch the PR #6 Tests
   workflow go green in real CI.
