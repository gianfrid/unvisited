# Glow zoom lag: cache the Mercator projection, transform per frame

Implements: —

Panning is smooth after `682ff9e`, but zooming still janks. Diagnosis:
every zoom animation frame (60+/s during pinch/scroll easing) the painter
calls `camera.projectAtZoom(p)` — full `tan`/`log` Mercator — for **every**
stretch point (~100k at a 10 km Sardinia view, measured), then allocates a
`List<Offset>` per stretch. That is ~5–10 ms of trig plus GC churn, per
frame, at every zoom level change; panning avoided it because offsets
shift without rescaling.

flutter_map's own `projectAtZoom` decomposition (`geo/crs.dart`):

```
projectAtZoom(p) = transformation(SphericalMercator.projectLng/Lat(p),
                                  scale = 256 * 2^zoom)
                 = scale * mercatorUnits(p) + bias
```

The `mercatorUnits(p)` part — all the trig — is **zoom-independent**.
`Crs.latLngToXY(latlng, 1)` (public API) returns `bias + mercatorUnits`;
the bias is `latLngToXY(LatLng(0, 0), 1)` (Epsg3857's is (0.5, 0.5), but
derive it, don't hardcode). So:

- **once per overlay refresh** (the `ways` list identity changes per
  camera settle, not per frame): project every stretch point to
  zoom-independent units, stored as flat `Float32List`s + per-stretch
  mercator bboxes. One-time ~10–15 ms, off the per-frame path, and the
  cache survives zooms (units don't depend on zoom).
- **per frame**: `screenX = scale * u + biasX - pixelOrigin.dx` — two
  flops per point, no trig, no allocations (points go straight into the
  two batched Paths; cull in mercator units against the camera's
  rotation-aware visibleBounds, decimation unchanged at ~1 px).

Per-frame cost at the 10 km view drops from ~5–10 ms to well under
1 ms — smooth zoom easing.

## Steps

1. **`lib/ui/unvisited_glow_layer.dart`**:
   - `UnvisitedGlowLayer` becomes stateful; `didUpdateWidget` rebuilds a
     private `_GlowCache` when the `ways` identity changes (and lazily
     on first build). The cache holds, per stretch: a `Float32List` of
     (x, y) mercator units at the scale-1 basis, the stretch's mercator
     bbox, and the derived (biasX, biasY); built through
     `camera.crs.latLngToXY(p, 1)` — never `dart:math` trig of our own.
   - `UnvisitedGlowPainter` takes the cache instead of the raw ways; per
     `paint()`:
     - compute `scale = camera.crs.scale(camera.zoom)` (public),
       `bx = biasX - pixelOrigin.dx`, `by` likewise;
     - convert `camera.visibleBounds` corners to mercator units (2
       projection calls — negligible) and grow 25% per axis as today;
     - per stretch: bbox cull in mercator units → per point `x = scale*u
       + bx` → ~1 px decimation → straight into the wash/core Paths;
     - wash-then-core two draw calls, unchanged; empty result → no draw
       calls (unchanged).
   - The pure helpers (`stretchVisible`, `decimatedPoints`) are replaced
     by cache/mercator-space equivalents kept `@visibleForTesting`.
2. **`test/unvisited_glow_layer_test.dart`**:
   - exactness: for sample points across zooms 11–16, the fast path's
     screen offsets match `camera.projectAtZoom(p) - pixelOrigin`
     within 1e-6 px;
   - the existing painter tests (2 draw calls, wash-first order, both
     Paths carry per-stretch sub-paths, empty/off-screen cases,
     `shouldRepaint`) keep passing with the cache in place;
   - cache identity: same `ways` instance → cache not rebuilt (spy a
     counter `@visibleForTesting`), new list → rebuilt.
3. **Perf probe (dev-time, not committed)**: time 1,000 paints over a
   synthetic 17k-way overlay before/after — expect per-frame paint an
   order of magnitude cheaper; report the number in the commit.
4. **ARCHITECTURE.md**: the glow sentence gains "zoom-independent
   Mercator units cached per overlay refresh; per frame is a 2-flop
   transform, not a trig projection".

Out of scope: the fog-circle/corridor layers (their zoom behavior is
unchanged and separate), any flutter_map upgrade, decimation tuning.

One commit: `Unvisited-roads glow: cache Mercator units, zoom no longer re-projects`.
