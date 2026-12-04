# Unvisited — Specification

The rules: scope, invariants, testing, conventions and acceptance criteria. How to run the app is in [README.md](README.md); how it is built is in [ARCHITECTURE.md](ARCHITECTURE.md).

## Scope (MVP)

1. Import tracks from local files via Storage Access Framework (SAF) folder access and share intents (Android) or file/folder pickers (desktop). No per-service integrations, no cloud, no backend, no accounts.
2. Format priority, in order: GPX first (universal), then FIT, then KMZ, then TCX (plain KML is handled alongside KMZ — OpenTracks exports both). All sources flow through one unified import pipeline.
3. Persist imported tracks locally as files under an app-private storage root; catalog metadata lives in a JSON index (`index.json`) next to a `tracks/` directory. No database package.
4. Show every imported track together on a single map using OpenStreetMap-based tiles, with a selectable base style in Settings: standard OSM raster (default) or CyclOSM. Both are ODbL data; attribution rides with the tiles (the standard notice, plus OpenStreetMap France for CyclOSM) and is shown on the map.
5. The map shows an exploration overlay in fog-of-war style: every track point unlocks the area around it (15 m radius circles drawn translucently over the tiles, which stay a fully legible map), and a section of an OSM road/trail that runs close to unlocked points is matched and unlocked with it. The overlay's display style is selectable in Settings — translucent circles (the default), uniform polylines, or simulated ink strokes (deterministic, hash-seeded jitter with a per-track strip budget so cost stays bounded) — all riding the same zoom-band coarsening as the circles. Road matching is offline and user-side-loaded — nothing road-related is bundled in the app or fetched at runtime (decided; research: `docs/offline-road-matching-for-unvisited-research-report.md`; the desktop preprocessing pipeline and the region file format are in [ARCHITECTURE.md](ARCHITECTURE.md)). Matching is geometric (point-to-segment within the ~15 m unlock radius against the same cell coalescing the circles use), per-segment: only the sub-length of a way actually walked unlocks, a way is flagged complete at ≥90% matched length. Attribution is sticky (hybrid scoring, measured 2026-11-14): each unlock center's coverage is credited to one way — the previously matched way while any rival stays within a ~5 m switch margin of the nearest candidate, else the nearest way — so GPS wobble between parallel ways (400+ attribution hops across 24 real recordings) cannot let an un-ridden parallel way complete on wobble alone. No Overpass, no routing graph, no HMM. ODbL attribution is covered by the existing OSM notice.
6. Active recording (Android, desktop Linux, macOS and Windows, decided — research: `docs/active-recording-for-unvisited-research-report.md`): a Record action starts a GPS session with a live dashboard (speed, distance, duration/moving time; follow-camera), staging points into a GPX file that finalizes on stop through the same unified import pipeline as any other source — recorded tracks are ordinary catalog tracks. The dashboard renders in 2D — the tilted map view is parked in the backlog pending upstream flutter_map pitch support. On Android the session runs as a foreground service; on desktop Linux it reads GeoClue2 over the system D-Bus (`GeocluePositionSource`, desktop id `gianfrid.unvisited.desktop`, authorized by the session's polkit agent — install the desktop entry once via `linux/desktop-entry.sh install`, the AppImage carries it); on macOS it reads CoreLocation through geolocator and on Windows the Windows Location API through geolocator_windows (both `GeolocatorPositionSource`, while-in-use only — neither has a foreground-service concept and the app is foreground while the Record action runs). With the Settings "Debug recording" switch on (desktop — Linux, macOS and Windows), desktop sessions instead run from a simulated position source for development. The governing invariants are in [Recording](#recording) below; the session engine, dashboard and stop flow are in [ARCHITECTURE.md](ARCHITECTURE.md).

7. Track playback (delivered): the track list's ⋮ menu replays a stored track on the same map — a marker animates along the track's own timestamps at a controllable speed (1×–64×), riding the follow-camera the recording uses (shared module: identical glide, framing and release-on-gesture; the same `mapRotation` setting drives north-up/course-up). A replay is ephemeral presentation state: nothing persists, it never runs during a recording session (the menu gates starting one; starting a session stops a running replay), and a track without a timestamp span has no timeline to replay (entry disabled). While a replay runs the fog-of-war circle overlay is hidden — the replay rides the bare map plus the road corridors, which stay — and it returns when the replay closes.

8. Geotagged photos (Android, decided): a Camera action in the record cluster opens the system camera app (image_picker's intent path — no CAMERA permission is declared, so no runtime prompt exists; the press itself is the only "ask") and the photo is stored in the app-private `photos/` directory tagged with the freshest fix in hand — the session's live fix while recording, else the latest located fix; no fresh GPS request is made for a photo, and the position is editable afterward (the preview's Reposition arms a tap-to-move mode). Photos show as pins on the map (above the fog, during recordings and replays alike); a map tap on a pin opens the preview (image, capture time, Reposition, Save to gallery, Share, two-step Delete). Save to gallery and Share are explicit user-initiated exports through the host channel (MediaStore insert; ACTION_SEND via the FileProvider) — the app's own copy always stays local (the local-only rule: gallery auto-backup is why the capture does not go to the gallery directly). Settings carries an Android-only "Photos" switch (default on): while off, the camera button and the pins hide and stored photos are kept. Photos are cataloged in `index.json` (`photos` entry, id = content hash, dedup of byte-identical photos) and wiped by delete-all. Photos stay Android-only by decision (the gallery export rides the Android host channel), so nothing photo-related is offered on desktop even though desktop (Linux, macOS, Windows) now has a location fix.

Out of scope: route planning, turn-by-turn navigation, per-service integrations, cloud sync, accounts, and (pending an explicit decision) any vector-tile map sources. Desktop geotagged photos stay out of scope (Android-only by decision).

## Hard rules and invariants

### Privacy and network

- Data is local only. No cloud sync, no server component, no analytics.
- Never add network calls beyond fetching base map tiles (OSM standard raster or CyclOSM).

### Storage

- Catalog is a JSON index (`index.json`) by design — never add a database package.
- Track deduplication: byte-identical re-imports dedup by 64-bit FNV-1a content hash (id = hash). Cross-format activity dedup catches the same activity exported once as FIT and once as GPX: matching start time (±2 s) and total distance (within 10%) counts as a duplicate; either signal alone never dedups, and a track without a start time is only caught by the byte hash.

### Import pipeline

- Format detection is content-based (magic bytes / root element), never file extensions.
- Parsing logic is decoupled from UI widgets so it stays unit-testable against fixtures in `test/fixtures/`.

### FIT parsing rules

- Key off the FIT File Id message: type 4 = activity, type 32 = monitoring. Do not branch on filename or folder path.
- Skip `monitoring` FIT files (`GARMIN/Monitor/`, all-day health metrics). Naive "import every .fit" is wrong.
- Tolerate truncated FIT files (missing summary/session block, e.g. battery death mid-ride) and Smart Recording's variable intervals plus pause events.

### Recording

- A recording session is state, not a second storage path: its points stream into a staging GPX under the app root and finalize through the unified pipeline on stop (content-hash dedup and unlock matching apply unchanged). Never add a parallel catalog or a second track format.
- The session logic (`RecordingSession`, filters, GPX writer, stats) is pure Dart behind a `PositionSource` interface — no Flutter imports, unit-testable against synthetic position streams, Android-swappable like the parsers.
- Recording only ever starts in the foreground (Record action). Never request `ACCESS_BACKGROUND_LOCATION`; never start the location service from the background.
- Real recording works on Android (geolocator foreground service), on desktop Linux (GeoClue2 over D-Bus behind the same `PositionSource` seam, polkit-authorized via the shipped desktop entry) and on macOS/Windows (geolocator behind the same seam via `GeolocatorPositionSource` — CoreLocation while-in-use on macOS, the Windows Location API on Windows; the system permission prompt is the gate, and no foreground service is involved). The Settings "Debug recording" switch (desktop: Linux, macOS and Windows) replaces the system source with a simulated one for debugging. Recording only ever starts from the foreground Record action — never from the background — and on Linux the GeoClue client lives exactly as long as the session's stream subscription.
- While recording the map stays north-up by default; the course-up follow-camera is an opt-in via the map's control-pill rotation button (North up / Course up — not a Settings row, never an automatic switch).
- While a followed thing (a session or a replay) rides with the follow-camera armed, camera control is deliberate: a one-finger drag is a *peek* — it pans the map live (with fling momentum off, so the lift is the return), but on lifting the finger the camera glides back to the latest fix/cursor framing; the follow never disengages, so an accidental touch heals visibly by itself. The first peek's return per session/replay toasts the two-finger escape; every later peek is silent. Two fingers pan/zoom/rotate and release the follow, and a long-press on the map re-arms it and re-centers on the followed point (the same re-arm the pill's Locate tap performs). A release during a session toasts the way back. After a release one-finger panning works freely until the follow is re-armed.
- Accept filters and staging semantics are part of the contract: fixes worse than the accuracy threshold (~50 m) are dropped, fixes whose implied displacement speed is an outlier (absolute cap, or above the recent speed window's median + k·MAD Hampel threshold) are dropped, flush cadence keeps the loss window bounded, pause/fix-loss resume as new `<trkseg>` breaks with one track per session.
- A fix below the session's moving-speed threshold (~0.5 m/s fused) reports no heading and holds the last known course: Android delivers `bearing = 0.0` (not null) at standstill, which is an "unknown" sentinel — feeding it into the course would point the recording marker and the course-up camera at noise on every stop.

## Testing strategy

- Implement in small vertical slices; each slice ends with unit tests against fixture files in `test/fixtures/`.
- All parsing/storage logic is pure Dart and covered by unit tests against those checked-in fixtures.
- Binary FIT/KMZ/PBF fixtures are generated by `dart tool/make_fixtures.dart` and committed; re-run the tool whenever a fixture must change.
- Road-format fixtures are synthetic (a handful of hand-made streets written by the same build tool), never a real Geofabrik extract; real extracts enter only through the CLI and are verified manually.
- App icons are generated from `assets/icon/icon.svg` by `dart tool/make_icons.dart` and committed; edit the SVG, never the generated PNG/ICO files. The tool needs an external SVG renderer (`cargo install resvg`, or `--renderer "npx --yes @resvg/resvg-js-cli"`) — it deliberately does not add a rasterizer to the app's dependencies.

```bash
flutter test       # unit tests (parsers, store, importer, model, map) — runs offline
flutter analyze    # must be clean
```

The live tile-server checks (`test/tile_server_test.dart`) hit the real OSM/CyclOSM endpoints and are opt-in so the default run stays offline and deterministic: `flutter test --dart-define=TILE_SERVER_TESTS=true`.

## Conventions

- Match the existing code style (indentation, naming, error handling density); minimal diffs.
- Keep parsing portable — not tied to Flutter. Any future Rust core (behind Dart FFI, flutter_rust_bridge) must sit behind the same `TrackParser` interface; the pure-Dart MVP parser implements compressed timestamps, chained headers, developer fields, little/big endianness and truncation tolerance.
- Ask before adding packages beyond the established set: `flutter_map` + `latlong2`, `file_picker`, `xml`, `archive`, `geolocator`, `flutter_compass`. No database — JSON index by design. Dev-only preprocessing for the desktop build CLI never ships in the APK and never touches runtime code; the road build CLI's PBF reader is hand-written in `tool/` (the `dart_osmpbf` package pins `archive ^3.6.1`, which conflicts with the app's `archive` v4) precisely so no new package dependency is needed.
- No user-visible text is hardcoded in widgets: every string comes from `lib/l10n/app_strings.dart`, in every supported language (currently English and Italian). Localization is hand-rolled rather than `flutter_localizations` + ARB — the whole UI is one screen's worth of strings — so adding a language means one `AppStrings` subclass, one entry in `AppStrings.supported` and one entry in `languageName`; the tests fail on any untranslated string. Model/state classes never build user-facing sentences (see `ImportSummary.describe`); they take the strings from the caller.

## Manual verification steps

Desktop Linux (no phone needed):

1. Run the app on desktop Linux (see [README.md](README.md)'s quick start).
2. Import GPX/FIT/KMZ/KML/TCX files via the Import button; verify they render on the map.
3. Import a folder (e.g. one containing `GARMIN/Activity/`) via Import → A folder; verify recursive import of all supported files.
4. Re-import the same file; verify no duplicate track appears (dedup by content hash).
5. Restart the app; verify tracks and catalog persist under `$XDG_DATA_HOME/unvisited`.
6. Delete that directory; verify the app starts empty.
7. Location (needs the geoclue service and the desktop entry installed — `linux/desktop-entry.sh install`, or run the AppImage): the Locate action centers on the GeoClue fix (the polkit agent asks once per session); accept the ask, then Record starts a session — verify distance grows, stop with a name, and the track appears in the catalog, the fog overlay and the road corridors. Desktop fix accuracy is WiFi-level (often worse than 50 m), so the session's accuracy filter may stage few points indoors; with the Settings "Debug recording" switch on, Record instead runs from the simulated source.

macOS (needs Xcode):

1. Run the app on macOS: `flutter run -d macos` (or open `macos/Runner.xcworkspace` in Xcode).
2. Import GPX/FIT/KMZ/KML/TCX files via the Import button; verify they render on the map.
3. Restart the app; verify tracks and catalog persist under `~/Library/Application Support/unvisited`.
4. Location: the Locate action triggers macOS's location permission dialog (the `NSLocationUsageDescription` in `macos/Runner/Info.plist`); accept it, then Record starts a session through CoreLocation — verify distance grows (macOS fixes are WiFi-level, often worse than the 50 m acceptance threshold, so indoor sessions may stage few points), stop with a name, and the track appears in the catalog, the fog overlay and the road corridors. With the Settings "Debug recording" switch on, Record instead runs from the simulated source.

Windows (needs Visual Studio with the C++ workload):

1. Run the app on Windows: `flutter run -d windows`.
2. Import GPX/FIT/KMZ/KML/TCX files via the Import button; verify they render on the map.
3. Restart the app; verify tracks and catalog persist under `%APPDATA%\unvisited`.
4. Location: Locate/Record read the Windows Location API through geolocator_windows — location must be enabled in the Windows privacy settings; fixes are WiFi-level, so indoor sessions may stage few points. With the Settings "Debug recording" switch on, Record instead runs from the simulated source.

Android:

1. Run the app on Android (see [README.md](README.md)'s Android quick start; installing the debug APK works too).
2. Fresh install first: before importing anything, verify the OSM map tiles render on the start view (no grey map).
3. Share a KMZ/GPX from OpenTracks via the share sheet; verify it imports.
4. Pick a folder via SAF (e.g. a watch mounted over USB-OTG); verify every supported file below it imports.
5. Repeat the dedup and persistence checks.
6. Recording: accept the location prompt from the Record action; verify the foreground-service notification appears, walk/bike a stretch with the screen off, verify the session kept recording (distance grows), then stop — the track appears in the catalog, shows in the fog overlay, and unlocks road corridors when a region file is active.
7. Kill the app mid-recording (swipe from recents): at next start the un-finalized recording is offered/imported as a partial track with a notice.
8. Photos: with a location fix in hand, press Camera in the record cluster, take a photo in the camera app that opens — back on the map, a pin appears at your position and a toast confirms. Tap the pin: the preview shows the image and capture time; Reposition then a map tap moves the pin; Save to gallery lands a copy in Pictures/Unvisited; Share opens the share sheet; Delete asks first. Settings → Photos off hides the button and the pins (stored photos survive); delete-all removes them with the tracks.

## Acceptance criteria

- All scope items (above) work on their target platforms: recording and its dashboard on Android, desktop Linux, macOS and Windows; everything else on all four (geotagged photos stay Android-only by decision).
- Every supported source (OpenTracks, Garmin FIT, Strava GPX/FIT) flows through the unified pipeline and renders on the single OSM map.
- FIT activity files import; FIT monitoring files are skipped without error; truncated FIT files still import.
- `flutter analyze` is clean and `flutter test` passes.
- No network traffic beyond base map tiles (OSM standard, CyclOSM); no data leaves the device.
