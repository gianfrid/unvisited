# Unvisited

[![Tests](https://github.com/gianfrid/unvisited/actions/workflows/test.yml/badge.svg)](https://github.com/gianfrid/unvisited/actions/workflows/test.yml)
[![Rolling release](https://github.com/gianfrid/unvisited/actions/workflows/rolling.yml/badge.svg)](https://github.com/gianfrid/unvisited/actions/workflows/rolling.yml)

[![Get it on Obtanium](https://raw.githubusercontent.com/ImranR98/Obtanium/main/assets/get-it-on-obtanium.png)](https://apps.obtainium.imranr.dev/redirect?r=obtainium%3A%2F%2Fapp%2F%257B%2522id%2522%253A%2520%2522gianfrid.unvisited%2522%252C%2520%2522url%2522%253A%2520%2522https%253A%252F%252Fgithub.com%252Fgianfrid%252Funvisited%2522%252C%2520%2522author%2522%253A%2520%2522gianfrid%2522%252C%2520%2522name%2522%253A%2520%2522Unvisited%2522%252C%2520%2522additionalSettings%2522%253A%2520%2522%257B%255C%2522useLatestAssetDateAsReleaseDate%255C%2522%253A%2520true%252C%255C%2522releaseDateAsVersion%255C%2522%253A%2520true%257D%2522%257D)

A Flutter app that imports GPS tracks from multiple sources — OpenTracks exports, Garmin FIT files, Strava exports — and plots all of them together on one OpenStreetMap-based map, as a fog-of-war exploration overlay: the places your tracks pass through show up as unlocked corridors, the rest of the map stays untouched. Active recording (Android): one Record action turns the map into a ride/walk dashboard — live speed, distance, duration, follow-camera — that pauses, resumes, and on stop asks the track's name before writing an ordinary GPX track into the same catalog. The map stays north-up by default; the map control pill's rotation button (North up / Course up) opts into the course-up follow-camera while recording. Any stored track with timestamps can also be replayed from the track list's ⋮ menu: Playback animates a marker along the track's timeline at a controllable speed (1×–64×), riding the same follow-camera as an active recording. On Android, once a position fix is in hand, the record cluster also offers a **Camera** action: it opens the system camera app (no extra permission prompt), and the photo is stored privately in the app, tagged with your current position. Photos appear as pins on the map — tap one to preview it, reposition it by tapping the map, save a copy to the gallery, share it, or delete it. Settings → Photos turns the whole feature off (stored photos are kept).

Supported track formats: **GPX**, **FIT** (activities only — monitoring files are skipped), **KMZ/KML**, **TCX**. Imports go through one unified, content-based pipeline; extension never decides the format.

The map's base style is selectable in Settings → Map layer: the standard OSM raster or **CyclOSM** (a cycle-focused style from OpenStreetMap France, same ODbL data).

The interface is available in **English** and **Italian**. By default it follows the system language (falling back to English for anything else); Settings → Language switches it, and the choice is remembered.

## Project layout

```
lib/
├── main.dart                # entry point
├── host_channel.dart        # Android host channels (storage root, SAF, share intents)
├── tile_source.dart         # OSM tile provider
├── geo.dart                 # shared geodesy (haversine distance, bearing)
├── build_version.dart       # the git-derived About build time
├── debug_log.dart           # opt-in debug log file (Settings switch)
├── aggregate/               # union-find clustering of visible tracks into aggregates
├── import/                  # one unified import pipeline
│   ├── track_parser.dart    #   TrackParser interface + content sniffing helpers
│   ├── track_importer.dart  #   orchestrates detection and parsing
│   ├── gpx_parser.dart / tcx_parser.dart   # XML-based formats
│   ├── fit_parser.dart      #   pure-Dart FIT decoder
│   └── kmz_parser.dart      #   ZIP container → KML coordinate path
├── recording/               # active-recording engine (Android/Linux/macOS), pure Dart
│   ├── position_source.dart #   the platform seam the sources plug into
│   ├── android_position_source.dart   # geolocator foreground-service source (Android)
│   ├── geolocator_position_source.dart # geolocator source (macOS & co., CoreLocation)
│   ├── geoclue_position_source.dart   # GeoClue2 over D-Bus (desktop Linux)
│   ├── simulated_position_source.dart # debug source for desktop (Settings switch)
│   ├── recording_session.dart  # state machine, filters, distance/speed stats
│   └── staging_gpx.dart     # incremental GPX writer + crash salvage
├── road/                    # offline road matching (side-loaded region files)
│   ├── road_format.dart     #   the .unvisited-roads container, polyline5 encoding
│   ├── road_store.dart      #   lazy z12-bucket reader with an LRU
│   └── road_matcher.dart    #   geometric matching against unlock centers
├── l10n/app_strings.dart    # every user-visible string, English + Italian
├── models/track.dart        # TrackData model
├── photos/                  # camera capture seam + photo export paths
│   ├── photo_source.dart    #   PhotoSource port (sealed capture outcome)
│   ├── image_picker_source.dart  # system camera app via image_picker (Android)
│   └── photo_export.dart    #   gallery (MediaStore) + share via host channel
├── playback/                # track replay engine (pure Dart)
│   └── track_playback.dart  #   timeline cursor: speeds, interpolation, finish
├── storage/track_store.dart # app-private track files + index.json catalog
                              # (tracks and geotagged photos)
└── ui/                      # app_model + its import_coordinator / recording_
                              # controller / playback_controller concerns,
                              # the shared follow_camera, map_page and the
                              # modules it composes (map_actions, map_controls,
                              # photo_preview, format, stats_panel, settings_sheet,
                              # track_list, recording_dashboard,
                              # playback_dashboard, fog_of_war, track_colors)
test/                        # unit tests, fixtures in test/fixtures/
assets/icon/icon.svg         # the app icon (source of truth)
tool/make_fixtures.dart      # regenerates binary FIT/KMZ/PBF test fixtures
tool/make_icons.dart         # regenerates every platform icon from the SVG
tool/build_roads.dart        # builds .unvisited-roads road files (PBF or JSON ways in)
tool/pbf_reader.dart         # hand-written OSM PBF reader for the build CLI
tool/bench_roads.dart        # benchmarks the road parse/match pipeline
tool/road_bench.dart         # the bench library the CLI runs (one region file)
```

## Prerequisites

Building and running the app needs only a Flutter SDK (3.47+, Dart 3.13+) and, for Android, the Android SDK; for macOS, Xcode; for Windows, Visual Studio with the C++ workload — `flutter doctor` tells you what is missing. Nothing else is required: `flutter pub get && flutter run -d linux` (or `-d macos`, `-d windows`, or `flutter run` on a device) is the whole setup, and the app's icons and test fixtures are committed.

Two optional tools regenerate committed files. Neither is needed to build or run the app — only when the source they derive from changes:

| Tool | Needed when | Requires |
|---|---|---|
| `dart tool/make_icons.dart` | `assets/icon/icon.svg` changes | An SVG renderer: `cargo install resvg`, `npx --yes @resvg/resvg-js-cli`, or `inkscape` — any CLI renderer works via `--renderer` with `{size}`/`{in}`/`{out}` placeholders (see the tool's header comment) |
| `dart tool/make_fixtures.dart` | test fixtures change | Nothing beyond the project's own dependencies |

The icon tool deliberately does not pull a rasterizer into the app's dependencies, so it shells out to one instead; without it on `PATH` it fails with the install commands to run.

## Quick test on desktop Linux (no phone needed)

```bash
flutter pub get
flutter run -d linux
```

The import pipeline, track store and map render identically to Android, so this is the supported way to quick-test without a smartphone. The rolling GitHub release also carries a ready-made Linux x86_64 AppImage (`unvisited-rolling-x86_64.AppImage`) alongside the Android APK and a portable Windows x64 zip (`unvisited-rolling-windows-x64.zip`).

Import tracks with the **Import** button: it offers **Track files** (the file picker, supports multiple files) and **A folder** (imports recursively, e.g. a `GARMIN/Activity/` folder). Tracks and the catalog are stored under `$XDG_DATA_HOME/unvisited` (default `~/.local/share/unvisited`) and survive restarts. Deleting that directory resets the app state.

The current build installs a user-local desktop entry plus the 256px hicolor icon (skip with `-DINSTALL_DESKTOP_FILES=OFF`): on GNOME the dash icon is resolved by matching the app id against that entry, since GTK's Wayland backend cannot set the window icon at all. The same entry is manageable by hand: `linux/desktop-entry.sh install` points `Exec` at a built bundle, so the app launches from the overview grid too (`uninstall` reverses it; a rebuild resets the entry back to its committed `Exec`).

Re-importing a byte-identical file does not create a duplicate — tracks are deduplicated by content hash.

## Quick test on macOS (no phone needed)

```bash
flutter pub get
flutter run -d macos
```

Same as desktop Linux: the import pipeline, track store and map render identically to Android. Tracks and the catalog are stored under `~/Library/Application Support/unvisited` (tile cache under `~/Library/Caches/unvisited`) and survive restarts; deleting the former resets the app state. Locate and Record read CoreLocation through geolocator — macOS asks for location permission once per install (the usage description lives in `macos/Runner/Info.plist`), and fixes are WiFi-level accurate. The runner ships with the app sandbox off in both entitlements (the app is not Mac-App-Store distributed and needs unrestricted file and network access, like the Linux build).

## Quick test on Windows (no phone needed)

```bash
flutter pub get
flutter run -d windows
```

Same as the other desktops: the import pipeline, track store and map render identically to Android. Tracks and the catalog are stored under `%APPDATA%\unvisited` (tile cache under `%LOCALAPPDATA%\unvisited`) and survive restarts; deleting the former resets the app state. Locate and Record read the Windows Location API through geolocator_windows — location must be enabled in the Windows privacy settings, and fixes are WiFi-level accurate.

The rolling GitHub release also carries a ready-made portable Windows x64 zip (`unvisited-rolling-windows-x64.zip`): download it, extract it anywhere and run `unvisited\unvisited.exe` — no install and no admin rights, and deleting the folder removes the app.

## Run on Android

```bash
flutter devices          # plug in a phone with USB debugging, or start an emulator
flutter run -d <device>  # or just: flutter run
```

On Android you get everything the desktop has, plus:

- **Folder import via SAF** — pick any folder (e.g. a watch mounted over USB-OTG); every supported file below it is imported.
- **Share intents** — share a track from OpenTracks, a file manager, etc. directly into Unvisited.
- **Geotagged photos** — the Camera action in the record cluster (see SPEC item 8); Android-only by decision.
- **Recording with a foreground service** — on Android a Record action starts a foreground-service GPS session (mandatory notification, wake lock) and a live dashboard (speed, distance, duration/moving time; follow-camera, screen-on latch), staged as a GPX that finalizes into the same catalog as any import, under the name the stop dialog proposes (a date-time timestamp, editable). The map stays **north-up by default** while recording, and the control pill's rotation button (North up / Course up) enables the course-up follow-camera. A killed session is salvaged as a partial track at next start; a tilt/3D map view is excluded (backlog, pending flutter_map pitch support). On desktop Linux, Record and Locate read GeoClue2 over D-Bus (the desktop session's location service) instead of a phone GPS: the polkit agent asks once per session, using the shipped desktop entry's id — install it once with `linux/desktop-entry.sh install` (the AppImage carries it), otherwise the ask is denied. On macOS, Record and Locate read CoreLocation through geolocator instead — macOS asks for location permission once (the usage description in `macos/Runner/Info.plist`), and no foreground service is involved. On Windows they read the Windows Location API through geolocator_windows (location must be enabled in the Windows privacy settings). Desktop fixes are WiFi-level accuracy on all three, often worse than the 50 m acceptance threshold, so indoor sessions may stage few points. With the Settings "Debug recording" switch on (desktop — Linux, macOS and Windows), Record instead runs from a simulated position (a constant-speed circle around the map center) — a development aid for exercising the whole recording pipeline on machines without a usable location service. Altitude is shown in meters above sea level (MSL) wherever the device provides it (Android N+ with NMEA); on other devices it is the raw WGS84 ellipsoidal GPS height, which can differ from MSL by tens of meters (the geoid undulation). Imported watch/Strava tracks are MSL.

Build an APK:

```bash
flutter build apk --debug     # build/app/outputs/flutter-apk/app-debug.apk
```

Build a macOS DMG: the **macOS DMG (manual)** workflow (Actions tab → Run workflow — it has no automatic trigger) builds a release `.app` on a macOS runner, packs it into `unvisited-macos-<version>.dmg`, and attaches it to the run as an artifact. It is ad-hoc signed (not notarized), so Gatekeeper warns on other Macs: right-click the app, choose **Open**, then confirm. v0.1.0 ships the same way by decision — the tagged releases' notes carry the same note.

Cutting a versioned release: the rolling channel keeps moving on every push; a versioned release is cut by pushing a `v<x.y.z>` tag on `slop`, with `pubspec.yaml`'s `version:` already carrying the version and its date-based build number (e.g. `0.1.0+20261201` — the date keeps Android's `versionCode` above the rolling channel's run numbers). The tag triggers the **Tagged release** workflow, which publishes a GitHub release with all four assets: the signed APK, the Linux AppImage, the portable Windows zip and the macOS DMG. A tag containing a dash (e.g. `v0.1.0-rc1`) publishes as a prerelease.

## Road data files (optional)

Road matching works on one side-loaded region file; nothing road-related is bundled with the app or fetched at runtime. Build one from any Geofabrik extract on the desktop:

```bash
osmium tags-filter region.osm.pbf w/highway -o roads.osm.pbf   # optional pre-filter
dart run tool/build_roads.dart roads.osm.pbf region.unvisited-roads
```

The build CLI also accepts the unfiltered extract directly (its own reader drops everything without a `highway` tag); the osmium filter only makes the build faster and the intermediate file smaller. All `highway=*` classes are in scope. ODbL attribution is covered by the app's existing OSM notice.

Load the built file via Settings → Road data: it is copied into the app's private storage and stays active there (swapping regions re-runs matching for the stored tracks, and removing the file never erases unlocked corridors — the overlay reads its data from the catalog, not the region file).

## Tests

```bash
flutter test       # all parsing/storage logic is pure Dart, covered by unit tests (runs offline)
flutter analyze
```

The live tile-server checks (`test/tile_server_test.dart`) are opt-in so the default run stays offline: `flutter test --dart-define=TILE_SERVER_TESTS=true`.

- The build time (shown in Settings → About) is the latest git commit's time: desktop dev runs read it from the checkout at runtime, and APK builds bake it automatically via gradle (`flutter build apk` needs no extra flags). A `BUILD_TIME` dart-define overrides both.

Details on the testing strategy, conventions and the rules that govern changes are in [SPEC.md](SPEC.md); how the pieces fit together is in [ARCHITECTURE.md](ARCHITECTURE.md).

## License

The Unvisited source code is licensed under the **GNU Affero General Public License v3.0** — see [LICENSE](LICENSE). Map data is © OpenStreetMap contributors (ODbL), shown in-app with the tiles.
