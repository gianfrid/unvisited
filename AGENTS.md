# Unvisited — Agent Guide

A Flutter app (Android-first, desktop Linux, macOS and Windows for development) that imports GPS tracks and plots them, fog-of-war style, on one OSM map. Read SPEC.md before any change; read ARCHITECTURE.md before structural or cross-component changes.

## Commands

Use `flutter`, not bare `dart`, for project commands (the `dart tool/*.dart` scripts named below are the exceptions):

- `flutter pub get`
- `flutter analyze` — must be clean before finishing a slice
- `flutter test` — the default run is offline and deterministic
- `flutter test --dart-define=TILE_SERVER_TESTS=true` — opt-in live tile-server checks; do not remove the skip in a normal run
- `flutter run -d linux`
- `flutter run -d macos`
- `flutter run -d windows`

## Non-discoverable gotchas

- Import parsing is pure Dart behind the `TrackParser` interface, decoupled from UI widgets; a future Rust FFI core must sit behind the same interface.
- Format detection is content-based (magic bytes / root element), never by extension; priority GPX, FIT, KMZ, TCX (plain KML alongside KMZ).
- FIT: key off the File Id message type (4 = activity, 32 = monitoring), never filename or folder path; skip monitoring files; tolerate truncated files and Smart Recording.
- Re-import dedup: byte-identical files dedup by 64-bit FNV-1a content hash (id = hash); cross-format dedup requires BOTH start time within ±2 s AND total distance within 10% — either signal alone never dedups (see SPEC.md).
- Recording is state, not a second storage path: the staging GPX finalizes through the unified pipeline; never add a parallel catalog or a second track format.
- Recording starts only from the foreground Record action; never request `ACCESS_BACKGROUND_LOCATION`; never start the location service from the background.
- At standstill Android delivers `bearing = 0.0` (not null) — treat it as an unknown sentinel and do not feed it into course-up or the recording marker (see SPEC.md).
- Road attribution is intentionally sticky — the previously matched way wins while a rival stays within ~5 m; do not "simplify" it to nearest-way (justification in SPEC.md).
- Data is local only; no network calls beyond OSM/CyclOSM tiles; JSON index by design, no database package.
- Ask before adding packages beyond: `flutter_map` + `latlong2`, `file_picker`, `xml`, `archive`, `geolocator`, `flutter_compass`, plus `geoclue` + `dbus` (approved 2026-11-29 for the desktop Linux GeoClue2 position source; both were already in the tree via geolocator_linux).
- Do NOT add `dart_osmpbf`: it pins `archive ^3.6.1`, conflicting with the app's `archive` v4 — the road build CLI's PBF reader is hand-written in `tool/` for this reason.
- No hardcoded user-visible strings: every string comes from `lib/l10n/app_strings.dart` in every supported language (currently English and Italian), and untranslated strings fail the tests; model/state classes never build user-facing sentences.
- Never hand-edit generated assets: fixtures via `dart tool/make_fixtures.dart`; icons by editing `assets/icon/icon.svg`, then `dart tool/make_icons.dart` (needs an external SVG renderer; never add a rasterizer to app dependencies).
- Desktop Linux location comes from GeoClue2 over D-Bus (`GeocluePositionSource`, desktop id `gianfrid.unvisited.desktop`, polkit-authorized — install the entry once via `linux/desktop-entry.sh install`); the Settings "Debug recording" switch swaps in `SimulatedPositionSource` for debugging. geolocator 14's own Linux endpoint exists but is not used (wrong polkit desktop id, no up-front permission ask).
- Desktop macOS location comes from CoreLocation via geolocator (`GeolocatorPositionSource`; the system dialog is gated by `NSLocationUsageDescription` in `macos/Runner/Info.plist`). The runner ships with the app sandbox off in both entitlements — the app is not Mac-App-Store distributed and needs unrestricted file/network access — and storage lives under `~/Library/Application Support/unvisited` with the tile cache in `~/Library/Caches/unvisited`.
- Desktop Windows location comes from the Windows Location API via geolocator_windows (same `GeolocatorPositionSource` seam, plain `LocationSettings`; the gate is the Windows location privacy setting). Storage lives under `%APPDATA%\unvisited` with the tile cache in `%LOCALAPPDATA%\unvisited` (HOME/XDG_* do not exist there). The `windows/` runner is already customized (binary/window name `unvisited`, SVG icon); the default unpackaged build needs no manifest location capability — MSIX packaging would and stays out of scope.

## Builds and releases

Building blocks and the build-time metadata:

- **APK**: a debug sideload is `flutter build apk --debug` (command and output
  path in README's Android quick start); `tool/build_release_apk.sh` is the
  release script (see Workflow: it never runs automatically).
- **Build time**: the time shown in Settings → About is the latest git commit's
  time. Desktop dev runs read it from the checkout at runtime, and APK builds
  bake it automatically via gradle (`flutter build apk` needs no extra flags).
  A `BUILD_TIME` dart-define overrides both.
- **macOS DMG**: the **macOS DMG (manual)** workflow (Actions tab → Run
  workflow — it has no automatic trigger) builds a release `.app` on a macOS
  runner, packs it into `unvisited-macos-<version>.dmg`, and attaches it to the
  run as an artifact. It is ad-hoc signed (not notarized), so Gatekeeper warns
  on other Macs: right-click the app, choose **Open**, then confirm. v0.1.0
  ships the same way by decision — the tagged releases' notes carry the same
  note.
- **Tagged release**: the rolling channel keeps moving on every push; a
  versioned release is cut by pushing a `v<x.y.z>` tag on `slop`, with
  `pubspec.yaml`'s `version:` already carrying the version and its date-based
  build number (e.g. `0.1.0+20261201` — the date keeps Android's `versionCode`
  above the rolling channel's run numbers). The tag triggers the **Tagged
  release** workflow, which publishes a GitHub release with all four assets:
  the signed APK, the Linux AppImage, the portable Windows zip and the macOS
  DMG. A tag containing a dash (e.g. `v0.1.0-rc1`) publishes as a prerelease.

Two optional tools regenerate committed files. Neither is needed to build or run
the app — only when the source they derive from changes:

| Tool | Needed when | Requires |
|---|---|---|
| `dart tool/make_icons.dart` | `assets/icon/icon.svg` changes | An SVG renderer: `cargo install resvg`, `npx --yes @resvg/resvg-js-cli`, or `inkscape` — any CLI renderer works via `--renderer` with `{size}`/`{in}`/`{out}` placeholders (see the tool's header comment) |
| `dart tool/make_fixtures.dart` | test fixtures change | Nothing beyond the project's own dependencies |

The icon tool deliberately does not pull a rasterizer into the app's
dependencies, so it shells out to one instead; without it on `PATH` it fails with
the install commands to run.

## Workflow

Load the `todo-plan-workflow` skill (installed at `~/.vibe/skills/todo-plan-workflow/`) before any non-trivial change — it defines the backlog, plan files, the confirmation gate before write actions, the trivial fast-lane, immutable plan records, and commit rules. In this repo the backlog is `TODO.md` and plans live at `docs/plans/<date>-<slug>.md`. `tool/build_release_apk.sh` runs only when explicitly asked, never automatically after commits; it runs detached in the background and must never block the prompt.

## Scope boundary

Nothing beyond SPEC.md's scope without agreement: no route planning, turn-by-turn navigation, per-service integrations, cloud, accounts, or vector-tile map sources without an explicit decision; desktop geotagged photos stay out of scope (Android-only by decision).
