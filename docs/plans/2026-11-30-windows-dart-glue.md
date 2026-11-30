# Windows: Dart-side platform glue (storage roots, debug-recording switch)

Implements: TODO.md #windows-dart-glue

## What

First Windows slice, verifiable on the Linux host with `flutter analyze` +
`flutter test` (all branches are `Platform.is*`-gated, so the host run is
unchanged).

Findings behind the slice (verified in the repo / pub cache / lockfile):

- Location already works on Windows through the existing seams:
  `defaultPositionSource()`'s else-branch returns
  `GeolocatorPositionSource` off Linux/Android, and `geolocator_windows`
  (0.2.5, pinned transitively by geolocator 14.1.2) implements the
  position-stream event channel plus check/requestPermission and
  isLocationServiceEnabled natively. The non-Apple `LocationSettings`
  branch is the right one for Windows. No code change needed there —
  only doc comments should name Windows. The compass gate from the macOS
  slice already excludes Windows (Android/iOS only).
- Storage is the real gap: `main.dart` has no Windows branch, and on
  Windows neither `HOME` nor `XDG_DATA_HOME` is set, so both resolvers
  would fall through to the last-resort `.unvisited` folder next to the
  exe. Windows convention: roaming app data in `%APPDATA%`, cache in
  `%LOCALAPPDATA%` (both always set for a logged-in user; `USERPROFILE`
  as fallback). No new package — `dart:io` environment only
  (`path_provider` is not in the approved package set).
- The Debug recording switch gates are `Platform.isLinux ||
  Platform.isMacOS` (settings sheet row, `MapPage._debugRecording`) —
  Windows is the same situation (geolocator_windows fixes are
  WiFi-level), so the gate becomes all desktop.

## Steps

1. `lib/main.dart`: add a `Platform.isWindows` branch in
   `_resolveStorageRoot` (`$APPDATA/unvisited`, fallback
   `$USERPROFILE/AppData/Roaming/unvisited`) and `_resolveCacheRoot`
   (`$LOCALAPPDATA/unvisited`, fallback
   `$USERPROFILE/AppData/Local/unvisited`) ahead of the XDG fallback;
   update the doc comments to name all three desktop conventions.
2. `lib/ui/settings_sheet.dart` + `lib/ui/map_page.dart`: the Debug
   recording gate becomes `Platform.isLinux || Platform.isMacOS ||
   Platform.isWindows`; comments say "desktop (Linux, macOS, Windows)".
3. Doc comments in `lib/recording/geolocator_position_source.dart` and
   `lib/ui/recording_controller.dart` name Windows as a
   GeolocatorPositionSource platform.
4. Gate: `flutter analyze` clean, `flutter test` green (offline run).
   Commit the plan + changes and remove `windows-dart-glue` from TODO.md
   in the same commit.

## Out of scope

Runner verification, docs, CI — the sibling TODO units. Windows-only code
paths are inspection-only until the `windows-ci` job exists (same
situation as macOS was).

## Verification

- `flutter analyze` clean; `flutter test` green; Linux host behavior
  byte-identical (the new branches only trigger on Windows).
