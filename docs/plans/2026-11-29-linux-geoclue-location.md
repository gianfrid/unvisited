# Real location on desktop Linux via GeoClue2

Implements: TODO.md #linux-geoclue-1 (and the sibling units linux-geoclue-2, linux-geoclue-3)

## What

Lifts the parked BACKLOG item "Desktop recording". geolocator ships no
Linux implementation, but the desktop session bus always has GeoClue2 on
a normal Linux desktop, so a real Linux `PositionSource` can sit behind
the same seam as the Android one: the new `package:geoclue` (verified
publisher canonical.com, MPL-2.0, pulls `dbus` + `meta`; approved by the
owner on 2026-11-29) wraps GeoClue2 over D-Bus and exposes
`GeoClue.getLocation(desktopId:)` / `GeoClue.getLocationUpdates(desktopId:)`.

Scope of the change: Record and Locate work for real on desktop Linux —
`main.dart`'s `locationSupportAvailable` becomes true there, the Record
cluster and the pill's Locate button appear, `AppModel.locate` answers
through GeoClue, and a recording session consumes a new
`GeocluePositionSource` (staging, dashboard, follow-camera, stop-with-name
and startup salvage all stay the shared pipeline — nothing else changes).
The Settings "Debug recording" switch stays as a Linux-only override that
swaps GeoClue for the `SimulatedPositionSource` (useful on machines
without the geoclue service, e.g. containers). Photos stay Android-only
(SPEC item 8): the camera action is now explicitly gated on
`Platform.isAndroid`, not merely on `locationSupported`.

GeoClue authorizes per desktop entry, so the app's desktopId is
`gianfrid.unvisited.desktop` (the entry `linux/desktop-entry.sh install`
places user-locally; the AppImage bundles it). Without an installed entry
the polkit agent denies the client, which surfaces as the existing
"permission denied" locate failure / record-declined toast — no crash.

## Steps

Slice linux-geoclue-1 — dependency + source + recording path:

1. `pubspec.yaml`: add `geoclue` (latest 0.x/1.x compatible with
   sdk ^3.13.7) via `flutter pub add geoclue`; commit the lockfile.
2. `lib/recording/geoclue_position_source.dart` (new; pure Dart like the
   rest of `lib/recording/` — no Flutter imports, `dart:io` Platform
   guard only):
   - `const desktopId = 'gianfrid.unvisited.desktop'`.
   - `GeocluePositionSource implements PositionSource`; `stream` maps
     `GeoClue.getLocationUpdates(desktopId: desktopId)` through a pure
     static `positionFixFrom(...)` mapper (unit-testable without D-Bus):
     lat/lon direct; `ele` null when not finite; `accuracy` null when
     negative/not finite; `speed` null when negative/not finite;
     `heading` null when negative or not finite (GeoClue reports no
     course at standstill — the same "unknown sentinel" rule as
     Android's bearing = 0.0); `time` from the GeoClue timestamp
     (µs since epoch) as UTC `DateTime`.
   - A `static Future<bool> probe({Duration timeout})` that runs
     `GeoClue.getLocation(desktopId: desktopId)` once (this is what makes
     the polkit agent prompt): true on a fix, false on any error
     (no geoclue service, denied, timeout).
   - Only ever constructed on Linux (`Platform.isLinux`); the stream
     errors immediately elsewhere, but nothing references it there.
   - Ensure client teardown: when the session cancels the subscription
     the GeoClue client must stop — verify the package's stream
     semantics in the pub cache; if cancelling the subscription does
     not stop the client, wrap the stream with `onCancel` that stops it.
3. `lib/ui/recording_controller.dart`:
   - `startRecording`: default source becomes platform-selected —
     `source ?? (Platform.isLinux ? GeocluePositionSource() : const AndroidPositionSource())`
     (factor into a small `PositionSource defaultPositionSource()` for
     tests); the `permissionGate` runs geolocator only off Linux — on
     Linux it runs `GeocluePositionSource.probe()` (fail closed → null →
     the existing record-declined toast).
4. Tests: `test/geoclue_position_source_test.dart` for the pure mapper
   (finite/invalid ele/accuracy/speed/heading, timestamp µs → UTC) and
   for `defaultPositionSource()` being a `GeocluePositionSource` on the
   Linux test host; existing recording tests (injected source +
   `permissionGate: false`) unchanged and still green.

Slice linux-geoclue-2 — UI/locate wiring:

5. `lib/main.dart`: `locationSupportAvailable` becomes true on Linux
   too (geolocator everywhere else, GeoClue2 on Linux) — keep the
   startup-read comment updated.
6. `lib/ui/app_model.dart` `locate`: on Linux (`Platform.isLinux`)
   dispatch to a `_locateGeoclue()` — probe + `GeoClue.getLocation`
   bounded by `_locateTimeout`, stale-fix check unchanged; map errors:
   geoclue service missing → `LocationFailure.serviceDisabled`, polkit
   denial → `permissionDenied`, anything else → `unavailable`. The
   geolocator path stays for the other platforms. `currentPosition` and
   the silent startup poll then work on Linux unchanged.
7. `lib/ui/map_page.dart`:
   - `_debugRecording` becomes `Platform.isLinux && widget.model.debugRecording`
     (the switch now means "use the simulated source instead of GeoClue"
     on Linux); the record-cluster condition, `debugSourceFactory` and
     `RecordCluster` params keep their shape.
   - camera action gate gains `Platform.isAndroid &&` (photos stay
     Android-only per SPEC item 8 even though Linux now has fixes).
8. `lib/l10n/app_strings.dart`: update `debugRecordingSubtitle`
   (en + it) to say it replaces the system location (GeoClue) with a
   simulated source; add new keys only if a genuinely new user-facing
   string appears (reuse existing `LocationFailure` strings otherwise),
   registering any new key in `test/app_strings_test.dart`.
9. Tests: map-page widget tests — on the Linux host with
   `locationSupported: true` the record cluster and Locate render (no
   GeoClue call fires without a tap); with `debugRecording` on the
   simulated factory wins; `locationSupported: false` behavior unchanged.
   `flutter test` green, `flutter analyze` clean.

Slice linux-geoclue-3 — docs + verification:

10. SPEC.md: scope item 6 and the Recording invariant "Real recording is
    Android-only" → Android + desktop Linux via GeoClue2 (desktopId
    `gianfrid.unvisited.desktop`, polkit agent authorizes); the
    out-of-scope line narrows (simulated debug source remains); item 8's
    "desktop has no location fix" wording → photos stay Android-only by
    decision; desktop manual-verification steps gain a recording step
    (install the desktop entry first). BACKLOG.md: remove the "Desktop
    recording" entry. ARCHITECTURE.md: platform-differences table row,
    the Recording section intro + a `geoclue_position_source.dart` bullet,
    the "Location comes from geolocator" paragraph. AGENTS.md: the
    "Desktop Linux has no location plugin" gotcha and the scope-boundary
    "desktop recording stays in the backlog" line. README.md: desktop
    recording note (run `linux/desktop-entry.sh install` once so the
    polkit agent can authorize the app; the AppImage carries its entry).
11. Full `flutter analyze` + `flutter test` (offline default run), then
    commits per slice: plan file + TODO.md entry ride with slice 1; the
    TODO.md item is removed in the slice-3 commit.

## Notes / risks

- `package:geoclue` is pure Dart (dbus over a unix socket) — no native
  linux/ runner changes, no manifest changes; Android build unaffected
  (the package compiles everywhere, is only ever called on Linux).
- Widget/unit tests run on the Linux host, so any test that reaches
  `locate`/record without an injected source would try D-Bus — the
  existing tests inject sources / pass `locationSupported: false`, and
  the new tests only exercise the pure mapper, so the offline
  deterministic test run is preserved.
- GeoClue fix quality (WiFi/M MLS, no GPS on most desktops) is usually
  20–100 m accuracy; the session's ~50 m accuracy filter will drop
  coarse fixes exactly as designed — worth a README note that desktop
  recordings may stage few points indoors.
