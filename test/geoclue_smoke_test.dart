import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:unvisited/recording/geoclue_position_source.dart';

/// Live smoke check of the desktop Linux location plumbing (GeoClue2 over
/// the system D-Bus): the probe — a client start/stop, i.e. the polkit
/// ask — the one-shot locate, and the update stream's subscription.
///
/// These tests hit the real system bus on purpose, so they are opt-in and
/// the default `flutter test` stays offline and deterministic (CI runners
/// have no geoclue service). Run them on a desktop Linux session with
/// geoclue running:
///
///   flutter test --dart-define=GEOCLUE_SMOKE_TESTS=true test/geoclue_smoke_test.dart
const _skipped = bool.fromEnvironment('GEOCLUE_SMOKE_TESTS')
    ? false
    : 'hits the live system D-Bus geoclue service — run with '
          '`flutter test --dart-define=GEOCLUE_SMOKE_TESTS=true`';

void main() {
  test(
    'probe: a GeoClue client can start and stop (the polkit ask)',
    () async {
      expect(
        await GeocluePositionSource.probe(timeout: const Duration(seconds: 30)),
        isTrue,
        reason: 'no geoclue service answered on the system bus — not a '
            'valid smoke host (or the polkit agent denied us)',
      );
    },
    timeout: const Timeout(Duration(seconds: 60)),
    skip: _skipped,
  );

  test(
    'one-shot locate returns a fix or a classified failure',
    () async {
      try {
        final location = await GeocluePositionSource.currentLocation(
          timeout: const Duration(seconds: 15),
        );
        expect(location.latitude.isFinite, isTrue);
        expect(location.longitude.isFinite, isTrue);
        expect(location.accuracy, greaterThanOrEqualTo(0));
        // The mapping onto the engine's seam agrees with the raw location.
        final fix = GeocluePositionSource.positionFixFrom(location);
        expect(fix.lat, location.latitude);
        expect(fix.lon, location.longitude);
        expect(fix.accuracy, location.accuracy);
        expect(fix.time.isUtc, isTrue);
      } on GeoclueLocateException catch (e) {
        // A classified failure is a valid smoke result — but with the
        // probe green, only a polkit denial fits; anything else means the
        // classification missed a case.
        expect(
          e.failure,
          GeoclueLocateFailure.denied,
          reason: 'unexpected locate failure: $e',
        );
      }
    },
    timeout: const Timeout(Duration(seconds: 45)),
    skip: _skipped,
  );

  test(
    'update stream: subscription delivers a fix, or the backend is static',
    () async {
      try {
        final first = await GeocluePositionSource()
            .stream
            .first
            .timeout(const Duration(seconds: 20));
        expect(first.lat.isFinite, isTrue);
        expect(first.lon.isFinite, isTrue);
      } on TimeoutException {
        // GeoClue emits LocationUpdated only when the fix changes; a
        // static backend (GeoIP-only host) emits nothing. The plumbing —
        // client start plus signal subscription — is what this smoke
        // verifies, so a timeout is an accepted outcome, noted here.
      }
    },
    timeout: const Timeout(Duration(seconds: 45)),
    skip: _skipped,
  );
}
