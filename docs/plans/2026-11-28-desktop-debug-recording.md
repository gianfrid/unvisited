# Desktop debug recording: simulated position source behind a Settings switch

Implements: TODO.md #desktop-debug-recording-1

## What

Desktop Linux has no location plugin, so `locationSupportAvailable` is
false there and the Record action is hidden. This adds a debugging aid:
a persisted Settings switch ("Debug recording", Linux-only row) that,
when on, shows the record cluster on desktop and starts the session from
a new pure-Dart `SimulatedPositionSource` — a constant-speed circle
around the current map center — instead of geolocator. The whole
recording pipeline (engine filters, staging GPX, dashboard, follow-camera,
stop-with-name, unified import, startup salvage) is then exercisable on
desktop. Real GPS recording on desktop stays out of scope; on Android
nothing changes (the row is hidden and the source/permission flow is
untouched).

## Steps

1. `lib/recording/simulated_position_source.dart` (new, pure Dart — no
   Flutter, no latlong2, like the rest of `lib/recording/`):
   `SimulatedPositionSource implements PositionSource` with
   `startLat`/`startLon`, `radius` (25 m), `speed` (1.5 m/s), `interval`
   (1 s), `accuracy` (5 m), `ele` (constant) and an `async*` stream that
   yields the tick-0 fix immediately, then one per `interval`. Tick `i`
   sits at circle angle `phi = speed * i * intervalSeconds / radius`;
   position via the local equirectangular approximation (exact at 25 m),
   heading = tangent `(phiDeg + 90) % 360`, time = captured start +
   `i * interval` (UTC, monotonic). Positions are tick-deterministic, so
   tests need no clock mocking.
2. `lib/storage/track_store.dart`: `AppSettings.debugRecording`
   (default false; `fromMap`/`toMap`/`copyWith`), `TrackStore.debugRecording`
   getter, `saveDebugRecording(bool)` — same shape as `debugLogging`.
3. `lib/ui/app_model.dart`: `bool get debugRecording => store.debugRecording`
   and `setDebugRecording(bool)` (save + `notifyListeners`).
4. `lib/l10n/app_strings.dart`: abstract `debugRecording` /
   `debugRecordingSubtitle` plus English and Italian implementations
   (en: "Debug recording (desktop)" / simulated-position subtitle;
   it: equivalent). Register both keys in `test/app_strings_test.dart`'s
   `allStrings` so the coverage test pins them.
5. `lib/ui/settings_sheet.dart`: a Switch row shown only on Linux
   (`Platform.isLinux`), placed next to the Debug logging row:
   `model.debugRecording` / `model.setDebugRecording`.
6. `lib/ui/map_page.dart`:
   - `bool get _debugRecording => !widget.locationSupported && widget.model.debugRecording;`
   - record-cluster condition becomes
     `(widget.locationSupported || _debugRecording) && widget.model.playback == null`;
   - pass to `RecordCluster`: `debugRecording: _debugRecording` and
     `debugSourceFactory: _debugRecording ? () => SimulatedPositionSource(startLat: _mapController.camera.center.latitude, startLon: _mapController.camera.center.longitude) : null`;
   - the camera action gains a `widget.locationSupported &&` gate (the
     photo source is unsupported off Android; without it a debug session's
     live fix would reveal a dead camera button).
7. `lib/ui/map_controls.dart` (`RecordCluster`): new params
   `debugRecording` and `debugSourceFactory`; the record slot shows when
   `widget.gpsWorking || widget.debugRecording || recording`;
   `_startRecording` calls
   `model.startRecording(source: factory?.call(), permissionGate: factory == null)`
   (the POST_NOTIFICATIONS ask stays — a no-op off Android). Update the
   class/param doc comments that say a fix is required.
8. `lib/ui/recording_controller.dart`: doc-comment update only — with an
   injected source and `permissionGate: false` the existing start path is
   already platform-independent (staging under the store root works on
   desktop's XDG root).
9. Tests:
   - new `test/simulated_position_source_test.dart`: take ~20 fixes at a
     50 ms interval — monotonic times spaced by the interval, every fix
     at haversine ≈ radius from the start, consecutive distance ≈
     speed·interval, heading in [0, 360) and turning, accuracy below the
     session's 50 m threshold, speed/ele present;
   - `test/app_model_test.dart`: a "debug recording" group mirroring the
     debug-logging one — default off, toggle persists across a reload of
     the same root, toggle off again;
   - `test/map_page_test.dart`: with `locationSupported: false` and
     `debugRecording` on, the record cluster appears, tapping Record
     starts a session (`model.isRecording`), a pump past one interval
     stages fixes, and `stopRecording(name: ...)` lands a catalog track;
     and with the setting off the cluster stays hidden (the existing
     `locationSupported: false` tests already pin the default).
10. Docs: SPEC.md (scope item 6 and the Recording invariant "Android-only"
    → Android in production, desktop debug via the Settings switch; the
    out-of-scope "desktop recording stays in the backlog" line narrows to
    real GPS recording), ARCHITECTURE.md (platform-differences table row
    and the recording section), AGENTS.md gotcha, README.md recording
    bullet — each says the desktop Record action is hidden unless the
    debug switch is on, and what source feeds it.
11. `flutter analyze` clean, `flutter test` green (offline default run),
    then one commit with this plan, the TODO.md entry removal, and all
    changes.
