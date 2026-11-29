# Tilted / 3D Map View for Unvisited — Research Report

**Question.** How can Unvisited implement the backlog's tilted/"3D" map view? What is the status of upstream flutter_map pitch support (the blocker SPEC.md names for this item), what API will it expose, how can it be consumed before merge, and what are the alternatives for true 3D (buildings/terrain)?

**Date of research:** 2026-11-29. Versions, PR states and package listings current as of this date.

**Decision context.** SPEC.md parks the tilted map view "pending upstream flutter_map pitch support" while the recording dashboard renders in 2D. The app pins `flutter_map: ^8.3.2` with raster OSM/CyclOSM tiles; AGENTS.md forbids vector-tile map sources without an explicit decision and requires asking before adding packages beyond the approved list. The owner wants this report saved and revisited once flutter_map merges the pitch PRs.

## Executive summary

1. **Upstream pitch exists but is not merged.** Tracking issue [fleaflet/flutter_map#1268](https://github.com/fleaflet/flutter_map/issues/1268) ("[FEATURE] tilt/pitch") is still open; older issues #220/#732 are closed as duplicates. Latest stable is **8.3.2**; the newest prerelease **8.4.0-dev.1** (2026-09-02) does **not** include pitch, so the SPEC blocker still stands today.
2. **Active PR stack by collaborator `greensopinion`, all open** (maintainer requested changes on #2283 on 2026-11-20):
   - [#2283](https://github.com/fleaflet/flutter_map/pull/2283) "feat: add camera pitch" — `MapOptions.maxPitch` (default 0, up to 60°), `MapController.pitch`, `BillboardLayerTransformer`
   - [#2282](https://github.com/fleaflet/flutter_map/pull/2282) pitch gestures; [#2284](https://github.com/fleaflet/flutter_map/pull/2284); [#2285](https://github.com/fleaflet/flutter_map/pull/2285) "fit and constrain the camera on a pitched map"; [#2286](https://github.com/fleaflet/flutter_map/pull/2286); [#2301](https://github.com/fleaflet/flutter_map/pull/2301) pitch-0 refactor (maps with `maxPitch: 0` behave exactly as before)
3. **API shape once merged:** `MapOptions(maxPitch: 60)` opts in; the user pitches with a **two-finger vertical drag** on touch and **Ctrl+drag** on desktop (vertical = pitch, horizontal = rotate, MapLibre-GL-JS-style; a pitch drag does not also pan/zoom). Ground layers (raster tiles) draw in perspective; markers/labels can render flat-to-map or as billboards facing the viewer. Camera fits (`fitBounds` etc.) account for pitch per #2285.
4. **Consuming it pre-merge:** flutter_map's own installation docs bless git-ref dependencies for "a specific branch or fork". Point pubspec at the fork's stack head, e.g. `flutter_map: { git: { url: https://github.com/greensopinion/flutter_map.git, ref: pitch-N-<slug> } }` (branches are named `pitch-1-camera`, `pitch-4-aborted-tile-loads`, …) — or simply wait for an 8.4.x stable and bump the version. Re-verify the exact API against the released changelog before implementing; the PRs are still in review and the API is not frozen.
5. **True 3D (extruded buildings, terrain) is a different engine, not flutter_map.** Pitch over raster tiles gives perspective only. Real 3D needs vector tiles + a GL renderer: [maplibre/flutter-maplibre](https://github.com/maplibre/flutter-maplibre) (native MapLibre via FFI, all platforms, full style spec incl. `fill-extrusion` and terrain) or [markschmale/vmap](https://github.com/markschmale/vmap) with the `vmap_flutter_map` drop-in layer. Both imply vector-tile sources, which AGENTS.md rules out without an explicit owner decision, plus a new package — **out of scope for now**.
6. **App-specific implications of the flutter_map route:** the follow-camera (recording/replay) gains a pitch parameter composing with bearing; the fog-of-war circles, road corridors, photo pins and recording marker are ground layers/markers and get perspective for free (markers should use billboard mode when tilted); the SPEC's "two fingers release the follow" gesture collides with the two-finger pitch drag and needs a redesign (e.g. release follow on horizontal two-finger movement only); Ctrl+drag pitch works on the Linux desktop dev build.

## Methodology

Search angles: pub.dev version/changelog pages for flutter_map (8.3.2 stable, 8.4.0-dev.1 prerelease contents); GitHub pages for fleaflet/flutter_map issue #1268 and PRs #2281–#2301 (titles, states, review activity, branch naming, gesture semantics quoted from PR descriptions); web search for the vmap/vmap_flutter_map and maplibre/flutter-maplibre packages and docs; flutter_map installation docs for the git-ref dependency mechanism. Package and PR states were read on 2026-11-29. Limitations: PR merge dates and final API are not fixed (under review); git-ref dependencies on a fork are explicitly unstable per flutter_map's docs, so a pre-merge prototype must be re-based onto the stable release once pitch ships.

## Findings

### 1. Upstream flutter_map pitch — status as of 2026-11-29

| Item | State |
|---|---|
| Issue #1268 "[FEATURE] tilt/pitch (map perspective)" | Open |
| Issue #220 "Tilt camera" (2019), #732 "Tilt and bearing" | Closed (superseded) |
| flutter_map stable on pub.dev | 8.3.2 (2026-08-27) — no pitch |
| flutter_map prerelease | 8.4.0-dev.1 (2026-09-02) — changelog lists mouse-wheel scrolling and meter-sized markers only, **no pitch** |
| PR #2281 "feat: add camera pitch" | Closed (folded into the stack) |
| PR #2282 pitch gestures, #2283 camera pitch, #2284, #2285 camera fit/constrain, #2286 aborted tile loads, #2301 pitch-0 refactor | **Open**; #2283 has maintainer "changes requested" (2026-11-20); stacked via #2284 |

PR #2283 description (verbatim): "`MapOptions.maxPitch` (default 0) allows pitch up to 60°. Ground layers draw in perspective; markers and labels face the viewer. Adds `MapController.pitch` and `BillboardLayerTransformer`." PR #2301 commit notes: "A map whose maxPitch is above 0 can now be pitched by the user: with a two-finger vertical drag on a touch screen, and with Ctrl-drag on a desktop, which then rotates with horizontal movement and pitches with vertical movement, as in MapLibre GL JS. While pitch gestures are enabled, a two-finger gesture doesn't zoom, rotate or move the map until the map has decided whether it is a pitch gesture… Maps that keep maxPitch at 0 behave as before."

### 2. Consuming the pitch work before it ships

flutter_map's installation docs ([docs.fleaflet.dev/getting-started/installation](https://docs.fleaflet.dev/getting-started/installation)): "If you urgently need the latest version, a specific branch, or a specific fork, you can use this method" (git dependency), with the caveat that commits from Git may not be stable. For this repo that means either:

```yaml
dependencies:
  flutter_map:
    git:
      url: https://github.com/greensopinion/flutter_map.git
      ref: pitch-5-<head-slug>   # head branch of the open PR stack; branch names follow pitch-N-<slug>
```

or the zero-risk route: keep `flutter_map: ^8.3.2` and adopt pitch as a plain version bump when it lands in an 8.4.x stable. Given AGENTS.md's "ask before adding packages / keep scope" rules, the version-bump route is the default; the git ref is only for an early prototype.

### 3. Alternatives for true 3D (scored, deferred)

| Option | Pitch | 3D buildings / terrain | Verdict for Unvisited |
|---|---|---|---|
| flutter_map pitch PR stack | ✅ up to 60° | ❌ (raster stays flat, perspective only) | **Intended path** — pure Flutter, keeps OSM/CyclOSM raster tiles, fog circles and road corridors are ground layers and tilt for free |
| [maplibre/flutter-maplibre](https://github.com/maplibre/flutter-maplibre) | ✅ | ✅ (native MapLibre via FFI on Android/iOS/macOS/Windows/Linux/web; full style spec, `fill-extrusion`, terrain, hillshade) | Requires vector-tile sources — AGENTS.md scope boundary ("no vector-tile map sources without an explicit decision") + new package approval |
| [markschmale/vmap](https://github.com/markschmale/vmap) + `vmap_flutter_map` | ✅ | ✅ (GPU map engine on every platform; flutter_map compat layer drops in where a `TileLayer` goes) | Same vector-tile scope problem; experimental ecosystem |

OsmAnd precedent (from the earlier recording research): raster maps tilt, 3D buildings only exist in its vector engine — i.e. the "Google Maps look" with extruded buildings is inherently a vector-tile decision, separate from tilt.

### 4. What implementing tilt touches in this app

- **Gesture arbitration.** SPEC.md's "two fingers pan/zoom/rotate and release the follow" conflicts with pitch's two-finger vertical drag. The PR disambiguates pitch vs. pan, so the follow-release needs a new trigger (horizontal two-finger move, or an explicit UI affordance); the peek/heal and long-press re-arm logic is otherwise unchanged.
- **Follow-camera.** The shared follow module (recording + replay) extends with a pitch value; `MapController.pitch` plus the pitch-aware camera fits from #2285 keep framing correct; course-up bearing composes with pitch exactly as it composes with rotation today.
- **Layers.** Fog-of-war circles, road-corridor polylines and the recording track ride the ground transform; photo pins and the recording marker should use billboard rendering when pitched so they stay readable.
- **Desktop.** Ctrl+drag pitch works on Linux dev builds, which fits the desktop debug-recording setup; production recording stays Android-only.
- **Re-verification gate.** When flutter_map merges the stack, re-read the released changelog and the final `MapOptions`/`MapController` API before writing code — the PRs are under active review and neither merge date nor API shape is frozen.
