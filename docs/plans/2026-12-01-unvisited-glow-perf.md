# Unvisited-roads glow: batched painter + store LRU at the overlay floor

Implements: —

Measured against the real Sardinia region: a dense 10 km view serves
17,097 overlay ways → `map_page.dart:_buildUnvisitedPolylines()` builds
**~34,000 `Polyline` objects** (wash + core per stretch), rebuilt on every map
page `build`, and PolylineLayer re-projects and re-paths them per frame while
panning — that is the glow lag. The recompute pass itself memoizes well
(0 ms on small pans); file decompression (v3) is irrelevant here.

Second, real but smaller: `RoadStore._bucketCacheLimit` is 8 while both the
overlay floor (`ViewportCoverage.overlayMaxTiles = 3` → 3×3 = 9 buckets)
and `bucketKeysNear` walk 9 tiles — a full pass always evicts one bucket, so
every settle re-parses and re-decodes geometry.

## Fix

### 1. Batched glow layer — `lib/ui/unvisited_glow_layer.dart` (new)

- `UnvisitedGlowLayer` (stateless): takes `List<OverlayWay>`; `build` reads
  `MapCamera.of(context)` (an `InheritedModel` — the layer rebuilds on every
  camera move, same trigger PolylineLayer uses) and returns
  `MobileLayerTransformer(child: CustomPaint(painter: …, size: camera.size))`
  — the transformer applies map rotation, exactly as PolylineLayer does.
- `UnvisitedGlowPainter.paint`: project each stretch's points once
  (`camera.project(p) - camera.pixelOrigin`), then build **two** `ui.Path`s —
  every stretch's wash and every stretch's core, `moveTo`-joined per stretch —
  and make **two draw calls** (wash first, preserving the today's
  every-core-above-every-wash junction rule). No per-stroke objects.
  - Cull: skip a stretch whose LatLng bbox misses `camera.visibleBounds`
    grown by the wash width; per-point screen-rect check inside.
  - Decimate: drop points closer than ~1 px (screen) to the last kept point;
    endpoints always kept. Sub-pixel lossless at rest; big cut on dense OSM
    geometry at low zoom.
  - Visual constants preserved verbatim (mockup-approved): wash
    `blueGrey.withValues(alpha: 0.09)` @ 11 px, core 0.18 @ 6.5 px, round
    cap/join as PolylineLayer defaults.
  - `shouldRepaint`: ways identity or camera change.
- `map_page.dart`: replace the glow's `PolylineLayer` with this layer at the
  same stack position (above tiles, below fog); delete
  `_buildUnvisitedPolylines()` and its per-build 34k-object churn. The
  `unvisited.isNotEmpty` guard becomes `viewportOverlay.isNotEmpty`.
- Corridors/fog/trace layers stay on PolylineLayer (per-track counts are
  small); the chip is untouched.

### 2. `RoadStore._bucketCacheLimit` 8 → 9

With a comment tying it to the 3×3 walk (overlay floor and
`bucketKeysNear`); a full-floor pass then serves all 9 from cache, keeping
decoded geometry warm across settles.

### 3. Tests

- `test/unvisited_glow_layer_test.dart` (new):
  - pure-helper tests for cull + decimate with a fake projector (endpoints
    kept, sub-pixel midpoints dropped, off-rect stretches culled);
  - painter test on a real `FlutterMap` harness (as in map_page_test):
    a recording-canvas subclass asserts **exactly 2 `drawPath` calls** for a
    multi-stretch synthetic overlay, and no exception on empty overlay;
  - existing glow tests in map_page_test (roads fixture + "Show unvisited
    roads") now exercise the new layer — update any PolylineLayer-specific
    expectation found there.
- `test/road_store_test.dart`: nine buckets built via `encodeRoadFile`;
  walking all 9 with `bucketByKey` twice leaves `parsedBucketCount == 9`
  (not 18) — the LRU actually holds the full floor.

### 4. Docs

ARCHITECTURE.md glow sentence: the glow now paints as two batched Path draw
calls via a custom painter (was per-stretch PolylineLayer objects), and the
store LRU matches the 9-tile walk.

## Verification

1. `flutter analyze` clean; full `flutter test` green.
2. Probe rerun on the Sardinia file (same glow-probe approach): pan *beyond*
   the 25% memo margin so the geometry pass re-runs; before the LRU fix
   `parsedBucketCount` grows on every pass, after it stays flat across
   passes over the same 9 tiles.
3. Manual smoke left to the user's desktop run (no headless GPU here): pan
   with the glow on at a 10 km view — the painter path should hold frames
   where 34k polylines did not.

Out of scope: corridors/fog batching, `overlayMaxTiles` floor change
(product call), decimation threshold tuning beyond the 1 px default.

One commit: `Unvisited-roads glow: two-Path batched painter; store LRU at the overlay floor`.
