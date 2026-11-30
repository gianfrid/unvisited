<!-- Open work lives here; completed items are deleted, not ticked. -->

## macOS compatibility

The app targets Android and desktop Linux; extend it to run on macOS
(`flutter run -d macos`): geolocator's Apple implementation (CoreLocation,
while-in-use) covers Locate and Record there, storage moves under
`~/Library`, and the runner needs its location usage key + sandbox off.
Photos stay Android-only by decision.

- `macos-dart-glue` — macOS storage/cache roots in `main.dart`, a
  geolocator `PositionSource` for macOS behind `defaultPositionSource`,
  compass stream gated to the platforms flutter_compass ships
- `macos-debug-recording` — the Settings "Debug recording" switch and its
  simulated source offered on all desktop (Linux + macOS), not Linux-only
- `macos-runner` — macOS runner config: `NSLocationUsageDescription` in
  Info.plist, app sandbox off in both entitlements (bundle id and the
  appiconset already exist)
- `macos-icons` — `tool/make_icons.dart` gains the macOS AppIcon.appiconset
  target and the icons are regenerated
- `macos-docs` — SPEC/ARCHITECTURE/README/AGENTS updated for the macOS
  target (recording via CoreLocation, storage paths, run instructions)
- `macos-ci` — a macOS compile-check workflow (analyze + test + build)
  since the Linux dev host cannot build the macOS target
