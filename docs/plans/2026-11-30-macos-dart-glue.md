# macOS: Dart-side platform glue (storage roots, position source, compass)

Implements: TODO.md #macos-dart-glue

## What

First slice of macOS compatibility: the pure-Dart/platform-glue changes that
make the app behave correctly on macOS. All of it is verifiable on the
Linux dev host with `flutter analyze` + `flutter test` (the platform
branches are `Platform.is*`-gated, so the host run is unchanged).

Findings behind the slice (all verified in the pub cache / repo):

- geolocator 14 ships a macOS implementation (`geolocator_apple`, darwin),
  so Locate and the permission gate work on macOS unchanged —
  `AppModel.locate`/`locationPermissionGate` already route to geolocator
  on every non-Linux platform, and `main.dart`'s
  `locationSupportAvailable` is already true. On macOS the permission
  prompt needs `NSLocationUsageDescription` in the runner Info.plist —
  that's the `macos-runner` slice.
- `defaultPositionSource()` currently returns `AndroidPositionSource`
  everywhere off Linux. Its `AndroidSettings` carry a foreground-service
  notification config that is meaningless on macOS (no FGS there; the app
  is foreground while recording from the Record action, which matches
  SPEC's foreground-only rule). macOS needs an `AppleSettings`-based
  source instead.
- `flutter_compass` 0.8.1 ships android/ios only. On macOS,
  `FlutterCompass.events` returns a broadcast stream that errors with
  `MissingPluginException` when listened to, and `RecordingDashboardState`
  listens without an `onError` — an uncaught async error. Macs have no
  magnetometer stream anyway; the documented behavior when no compass
  reading exists is "hold the last rotation", so an empty stream is the
  correct gate.
- Storage: `main.dart` falls back to XDG paths off Android. On macOS the
  idiomatic roots are `~/Library/Application Support/unvisited` and
  `~/Library/Caches/unvisited` (the sandbox-off entitlements of the
  `macos-runner` slice make them writable).

## Steps

1. `lib/main.dart`: in `_resolveStorageRoot`/`_resolveCacheRoot`, add a
   `Platform.isMacOS` branch before the XDG fallback —
   `$HOME/Library/Application Support/unvisited` and
   `$HOME/Library/Caches/unvisited` (HOME is always set on macOS; keep the
   XDG/local-folder fallbacks for Linux and the last resort). Update the
   doc comments.
2. New `lib/recording/geolocator_position_source.dart` (pure Dart like the
   rest of `lib/recording/`): a `GeolocatorPositionSource implements
   PositionSource` for the geolocator platforms that are not Android —
   `AppleSettings(accuracy: LocationAccuracy.best, distanceFilter: 0,
   allowBackgroundLocationUpdates: false, activityType:
   ActivityType.fitness)` on macOS/iOS (no background location, ever —
   SPEC; no interval: CoreLocation has none, the engine's own distance
   thinning handles cadence), plain `LocationSettings(accuracy:
   LocationAccuracy.best)` elsewhere. It shares the
   `Position → PositionFix` mapper with `AndroidPositionSource` — move
   `_toFix` to a public top-level `geolocatorPositionFix(Position)` in the
   new file and have `AndroidPositionSource` delegate to it.
3. `lib/ui/recording_controller.dart`: `defaultPositionSource()` becomes
   Linux → `GeocluePositionSource()`, Android → `AndroidPositionSource()`,
   everything else (macOS et al.) → `GeolocatorPositionSource()`; update
   the doc comment.
4. `lib/ui/recording_dashboard.dart`: gate the compass. The production
   default of `RecordingDashboardState.compassEvents` becomes a named
   top-level `defaultCompassEvents()` returning
   `FlutterCompass.events!.map((e) => e.heading)` on Android/iOS and
   `Stream<double?>.empty()` on every other platform (flutter_compass has
   no native side there; an empty stream means "no compass reading", which
   the dashboard already handles by holding the last rotation).
5. Tests: `test/map_page_test.dart` restores `compassEvents` to the old
   expression in two `addTearDown`s — point them at `defaultCompassEvents`.
   Add a unit test for `geolocatorPositionFix` (finite/infinite/negative
   sentinels map to null, timestamp forced to UTC). Run `flutter analyze`
   (must be clean) and `flutter test` (offline default run).

## Out of scope for this slice

Runner native config (Info.plist/entitlements), the Debug-recording switch
generalization, icons, docs, CI — the sibling TODO units.

## Verification

- `flutter analyze` clean; `flutter test` green (offline default run) —
  the only verification available for now: the Linux dev host cannot
  execute or build the macOS target (no Xcode), and the `macos-ci` slice
  (macOS runner compile check) is deferred per owner decision 2026-11-30.
  Verification of the macOS-only code paths is therefore CI/manual-on-a-Mac
  only for now; this slice's changes are covered by inspection plus the
  unit tests. Host-visible behavior (Linux) must stay byte-identical.
