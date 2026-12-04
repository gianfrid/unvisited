# Unvisited

[![Tests](https://github.com/gianfrid/unvisited/actions/workflows/test.yml/badge.svg)](https://github.com/gianfrid/unvisited/actions/workflows/test.yml)
[![Rolling release](https://github.com/gianfrid/unvisited/actions/workflows/rolling.yml/badge.svg)](https://github.com/gianfrid/unvisited/actions/workflows/rolling.yml)

[![Get it on Obtanium](https://raw.githubusercontent.com/ImranR98/Obtanium/main/assets/get-it-on-obtanium.png)](https://apps.obtainium.imranr.dev/redirect?r=obtainium%3A%2F%2Fapp%2F%257B%2522id%2522%253A%2520%2522gianfrid.unvisited%2522%252C%2520%2522url%2522%253A%2520%2522https%253A%252F%252Fgithub.com%252Fgianfrid%252Funvisited%2522%252C%2520%2522author%2522%253A%2520%2522gianfrid%2522%252C%2520%2522name%2522%253A%2520%2522Unvisited%2522%252C%2520%2522additionalSettings%2522%253A%2520%2522%257B%255C%2522useLatestAssetDateAsReleaseDate%255C%2522%253A%2520true%252C%255C%2522releaseDateAsVersion%255C%2522%253A%2520true%257D%2522%257D)

A Flutter app that imports GPS tracks from multiple sources — OpenTracks exports, Garmin FIT files, Strava exports — and plots all of them together on one OpenStreetMap-based map, as a fog-of-war exploration overlay: the places your tracks pass through show up as unlocked corridors, the rest of the map stays untouched. A Record action turns the map into a ride/walk dashboard — live speed, distance, duration, follow-camera — that pauses, resumes, and on stop asks the track's name before writing an ordinary GPX track into the same catalog; the map stays north-up by default, and the control pill's rotation button (North up / Course up) opts into the course-up follow-camera while recording. Any stored track with timestamps can also be replayed from the track list's ⋮ menu: Playback animates a marker along the track's timeline at 1×–64×, riding the same follow-camera. On Android the record cluster also offers a **Camera** action once a fix is in hand: it opens the system camera app (no extra permission prompt) and stores the photo privately, tagged with your position and shown as a pin — tap one to preview it, reposition it by tapping the map, save a copy to the gallery, share it, or delete it.

Supported track formats: **GPX**, **FIT** (activities only — monitoring files are skipped), **KMZ/KML**, **TCX**. Every source flows through one unified, content-based import pipeline; extension never decides the format.

Settings selects the map's base style — the standard OSM raster or **CyclOSM** (a cycle-focused style from OpenStreetMap France, same ODbL data) — and the language: **English** and **Italian** ship, the system language is followed by default (English for anything else), and the choice is remembered.

What each feature does in detail, and the rules that govern it, are in [SPEC.md](SPEC.md).

## Install

Ready-made builds are on the [rolling release](https://github.com/gianfrid/unvisited/releases): the Android APK (also offered through the Obtainium button above), a Linux x86_64 AppImage (`unvisited-rolling-x86_64.AppImage`) and a portable Windows x64 zip (`unvisited-rolling-windows-x64.zip`) — download, extract the zip anywhere and run `unvisited\unvisited.exe`: no install, no admin rights, and deleting the folder removes the app.

A macOS DMG is built on demand by the **macOS DMG (manual)** workflow (Actions tab → Run workflow — it has no automatic trigger): a release `.app` built on a macOS runner, packed into `unvisited-macos-<version>.dmg` and attached to the run as an artifact. The DMG is ad-hoc signed (not notarized), so Gatekeeper warns on other Macs: right-click the app, choose **Open**, then confirm.

## Quick start

Building needs only a Flutter SDK (3.47+, Dart 3.13+) and, for Android, the Android SDK; for macOS, Xcode; for Windows, Visual Studio with the C++ workload — `flutter doctor` tells you what is missing. Nothing else is required: `flutter pub get && flutter run -d linux` (or `-d macos`, `-d windows`, or `flutter run` on a device) is the whole setup, and the app's icons and test fixtures are committed.

### Desktop Linux (no phone needed)

```bash
flutter pub get
flutter run -d linux
```

The import pipeline, track store and map render identically to Android, so this is the supported way to quick-test without a smartphone. Import tracks with the **Import** button: it offers **Track files** (the file picker, supports multiple files) and **A folder** (imports recursively, e.g. a `GARMIN/Activity/` folder); re-importing a byte-identical file creates no duplicate, since tracks dedup by content hash. Tracks and the catalog are stored under `$XDG_DATA_HOME/unvisited` (default `~/.local/share/unvisited`) and survive restarts. Deleting that directory resets the app state.

The build installs a user-local desktop entry plus the 256px hicolor icon (skip with `-DINSTALL_DESKTOP_FILES=OFF`): on GNOME the dash icon is resolved by matching the app id against that entry, since GTK's Wayland backend cannot set the window icon at all. That entry is also what authorizes Locate and Record — GeoClue2, the desktop session's location service, asks through the polkit agent once per session, using the entry's desktop id — so install it once with `linux/desktop-entry.sh install` (the AppImage carries it), otherwise the ask is denied. The script points `Exec` at a built bundle, so the app launches from the overview grid too (`uninstall` reverses it; a rebuild resets the entry back to its committed `Exec`).

### macOS (no phone needed)

```bash
flutter pub get
flutter run -d macos
```

Same as desktop Linux: the import pipeline, track store and map render identically to Android. Tracks and the catalog are stored under `~/Library/Application Support/unvisited` (tile cache under `~/Library/Caches/unvisited`) and survive restarts; deleting the former resets the app state. Locate and Record read CoreLocation through geolocator — macOS asks for location permission once per install (the usage description lives in `macos/Runner/Info.plist`), and fixes are WiFi-level accurate. The runner ships with the app sandbox off in both entitlements: the app is not Mac-App-Store distributed and needs unrestricted file and network access, like the Linux build.

### Windows (no phone needed)

```bash
flutter pub get
flutter run -d windows
```

Same as the other desktops: the import pipeline, track store and map render identically to Android. Tracks and the catalog are stored under `%APPDATA%\unvisited` (tile cache under `%LOCALAPPDATA%\unvisited`) and survive restarts; deleting the former resets the app state. Locate and Record read the Windows Location API through geolocator_windows — location must be enabled in the Windows privacy settings, and fixes are WiFi-level accurate.

### Android

```bash
flutter devices          # plug in a phone with USB debugging, or start an emulator
flutter run -d <device>  # or just: flutter run
```

On Android you get everything the desktop has, plus:

- **Folder import via SAF** — pick any folder (e.g. a watch mounted over USB-OTG); every supported file below it is imported.
- **Share intents** — share a track from OpenTracks, a file manager, etc. directly into Unvisited.
- **Geotagged photos** — the Camera action in the record cluster (see [SPEC.md](SPEC.md) item 8); Android-only by decision.
- **Recording with a foreground service** — a Record action starts a foreground-service GPS session (mandatory notification, wake lock) with the live dashboard, staged as a GPX that finalizes into the same catalog as any import, under the name the stop dialog proposes (a date-time timestamp, editable). A killed session is salvaged as a partial track at next start.

To sideload instead of running from the toolchain, `flutter build apk --debug` writes `build/app/outputs/flutter-apk/app-debug.apk`.

Recording runs on all four platforms with the same dashboard; on desktop it reads the system location service instead of a phone GPS (GeoClue2 on Linux, CoreLocation on macOS, the Windows Location API on Windows). Desktop fixes are WiFi-level accurate everywhere, often worse than the 50 m acceptance threshold, so indoor sessions may stage few points; with the Settings "Debug recording" switch on (desktop), Record instead runs from a simulated position — a development aid for machines without a usable location service.

Altitude is shown in meters above sea level (MSL) wherever the device provides it (Android N+ with NMEA); on other devices it is the raw WGS84 ellipsoidal GPS height, which can differ from MSL by tens of meters (the geoid undulation). Imported watch/Strava tracks are MSL.

## Road data files (optional)

Road matching works on one side-loaded region file; nothing road-related is bundled with the app or fetched at runtime. Build one from any Geofabrik extract on the desktop:

```bash
osmium tags-filter region.osm.pbf w/highway -o roads.osm.pbf   # optional pre-filter
dart run tool/build_roads.dart roads.osm.pbf region.unvisited-roads
```

The build CLI also accepts the unfiltered extract directly (its own reader drops everything without a `highway` tag); the osmium filter only makes the build faster and the intermediate file smaller. All `highway=*` classes are in scope, and ODbL attribution is covered by the app's existing OSM notice.

Load the built file via Settings → Road data: it is copied into the app's private storage and stays active there. Swapping regions re-runs matching for the stored tracks, and removing the file never erases unlocked corridors — the overlay reads its data from the catalog, not the region file. The region format and the matching rules are in [ARCHITECTURE.md](ARCHITECTURE.md).

## Tests

```bash
flutter test       # all parsing/storage logic is pure Dart, covered by unit tests (runs offline)
flutter analyze
```

The live tile-server checks (`test/tile_server_test.dart`) are opt-in so the default run stays offline: `flutter test --dart-define=TILE_SERVER_TESTS=true`.

Details on the testing strategy, conventions and the rules that govern changes are in [SPEC.md](SPEC.md); how the pieces fit together is in [ARCHITECTURE.md](ARCHITECTURE.md).

## License

The Unvisited source code is licensed under the **GNU Affero General Public License v3.0** — see [LICENSE](LICENSE). Map data is © OpenStreetMap contributors (ODbL), shown in-app with the tiles.
