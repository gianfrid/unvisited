# macOS: runner config + project docs (batched slice)

Implements: TODO.md #macos-runner and #macos-docs

## What

Two small, non-Dart slices batched into one change (owner-approved
batching, 2026-11-30):

1. **Runner config** — make the checked-in `macos/` runner buildable and
   runnable as Unvisited on a Mac:
   - `macos/Runner/Info.plist`: add `NSLocationUsageDescription`
     (geolocator_apple on macOS requires this key for the CoreLocation
     while-in-use prompt — verified in the plugin's PermissionHandler.m).
     English text, like the Android manifest's native strings: the app's
     own UI strings stay in `app_strings.dart`.
   - `macos/Runner/DebugProfile.entitlements` and `Release.entitlements`:
     `com.apple.security.app-sandbox` → `false`. The app is not
     Mac-App-Store distributed and needs unrestricted `dart:io` access —
     its storage root under `~/Library`, file_picker results, the tile
     cache — plus outgoing network for OSM tiles; that is exactly the
     desktop-Linux behavior. Other keys stay (allow-jit in DebugProfile
     is harmless with the sandbox off).
   - Nothing else: bundle id is already `gianfrid.unvisited`, deployment
     target 12.0, ad-hoc signing (`CODE_SIGN_IDENTITY = "-"`), and the
     generated plugin registrant already registers the darwin plugins we
     use (file_picker_darwin, geolocator_apple, url_launcher_macos);
     flutter_compass/geoclue/dbus have no native side and are gated in
     Dart. The appiconset exists (its PNGs are the template's — replaced
     by the #macos-icons slice).

2. **Docs** — bring SPEC/ARCHITECTURE/README/AGENTS.md up to date with
   the macOS target:
   - SPEC.md: scope item 6 gains macOS (Record/Locate via geolocator's
     CoreLocation while-in-use; no foreground service exists there — the
     app is foreground when recording from the Record action, so the
     never-in-background rule holds); the "Debug recording" switch is
     desktop (Linux + macOS), not Linux-only; recording invariants and
     the acceptance criteria mention macOS; the manual-verification
     section gains a macOS pass (`flutter run -d macos`, storage under
     `~/Library/Application Support/unvisited`, the system location
     permission dialog, Record staging few points on WiFi-level fixes).
   - ARCHITECTURE.md: overview mentions the macOS target; the platform
     differences table gains a macOS column (storage/cache roots,
     file_picker import, CoreLocation recording, debug switch); the
     recording section's engine bullet lists `GeolocatorPositionSource`
     for macOS; host channel noted as desktop-wide absent; app-icons
     section lists the macOS appiconset.
   - README.md: prerequisites mention Xcode for macOS; a macOS quick-test
     paragraph (`flutter run -d macos`, storage path); the recording
     bullet gains the macOS/CoreLocation behavior next to the Linux
     GeoClue2 one; the project-layout comment lists
     `geolocator_position_source.dart`.
   - AGENTS.md: commands gain `flutter run -d macos`; the gotcha list
     gains the macOS location/storage note (CoreLocation via geolocator,
     `NSLocationUsageDescription` in `macos/Runner/Info.plist`, sandbox
     off in both entitlements because the app is not MAS-distributed,
     storage under `~/Library`).

## Steps

1. Edit the two entitlements + Info.plist as above.
2. Edit the four docs as above, keeping each file's voice and minimal
   diffs.
3. Verify: `flutter analyze` + `flutter test` (docs/entitlements don't
   affect them, but the run is the slice's gate); plutil-style sanity check
   of the edited plists via `python3 -c plistlib` parse; commit the plan +
   changes and remove both TODO entries in the same commit.

## Verification

- plist files parse (plistlib); analyze clean; tests green.
- The runner build itself cannot be verified on this Linux host — that
  stays with #macos-ci / a manual `flutter run -d macos` on a Mac.
