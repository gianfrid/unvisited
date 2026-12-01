import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../road/road_coverage.dart';

/// The unvisited roads of the settled viewport: every way's unmatched
/// stretches as a soft glow in a neutral ink that reads as "background
/// target" - deliberately outside the exploration tint family, since
/// these are the roads nothing has discovered yet.
///
/// The glow is two stacked strokes: a faint wide wash under a crisper
/// core (mockup-approved values), drawn batched - every wash stroke in
/// one Path, every core stroke above them in a second Path - where the
/// layer it replaced built one Polyline object per stretch and rebuilt
/// them on every map-page build. A dense region view serves tens of
/// thousands of stretches, so the difference is two draw calls versus
/// tens of thousands of per-object paths per frame; batching whole-Path
/// also keeps the old ordering rule, that a crossing road's wash never
/// covers a rival's core, uniform at junctions.
///
/// Zoom is the expensive camera move here: every eased zoom frame used
/// to re-project all ~100k stretch points through full Mercator trig
/// (~5-10 ms/frame). But `projectAtZoom` decomposes into a
/// zoom-independent part and a linear scale (`Crs.latLngToXY` at the
/// scale-1 basis, plus `Crs.scale(zoom)`), so the state below projects
/// each point once per overlay refresh into [GlowProjectionCache] and
/// the painter's per-frame work per point is two flops - see
/// [UnvisitedGlowPainter.paint].
///
/// Camera plumbing mirrors flutter_map's own layers: MapCamera.of
/// rebuilds this widget on every camera move, and MobileLayerTransformer
/// applies the map's rotation around the painted screen space.
class UnvisitedGlowLayer extends StatefulWidget {
  const UnvisitedGlowLayer({super.key, required this.ways});

  /// The settled viewport's unvisited ways
  /// (see [ViewportCoverage.unvisitedIn]). Identity (not content)
  /// changes per camera settle.
  final List<OverlayWay> ways;

  @override
  State<UnvisitedGlowLayer> createState() => UnvisitedGlowLayerState();
}

/// Public for the cache-identity tests; nothing here is useful outside
/// the layer and its tests.
class UnvisitedGlowLayerState extends State<UnvisitedGlowLayer> {
  GlowProjectionCache? _cache;

  /// How many times the projection cache has been (re)built - exposed
  /// so tests can assert that camera moves and unchanged ways never
  /// re-project.
  @visibleForTesting
  int cacheBuilds = 0;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    var cache = _cache;
    if (cache == null ||
        !identical(cache.ways, widget.ways) ||
        !identical(cache.crs, camera.crs)) {
      cache = _cache = GlowProjectionCache.build(widget.ways, camera.crs);
      cacheBuilds++;
    }
    return MobileLayerTransformer(
      child: CustomPaint(
        painter: UnvisitedGlowPainter(camera: camera, cache: cache),
        size: camera.size,
      ),
    );
  }
}

/// One stretch's zoom-independent geometry: flat (x, y) Mercator
/// coordinates at the scale-1 basis (see [GlowProjectionCache]) and the
/// stretch's bbox in the same units, for the mercator-space cull.
/// Public only because it rides the public [GlowProjectionCache];
/// nothing outside this file uses it.
class CachedStretch {
  CachedStretch(this.points, this.minX, this.maxX, this.minY, this.maxY);

  final Float64List points;
  final double minX;
  final double maxX;
  final double minY;
  final double maxY;
}

/// Zoom-independent projected geometry for the glow, built once per
/// overlay refresh (the ways identity changes per camera settle, not per
/// frame) so zooming and panning never re-project.
///
/// flutter_map's projection chain (`geo/crs.dart`) is linear in the zoom
/// scale: `projectAtZoom(p) = Crs.scale(zoom) * latLngToXY(p, 1)`, both
/// components - the transformation's constant rides inside the multiply
/// (Leaflet's `scale * (a*x + b)`), so the scale-1 projection is the
/// whole zoom-independent part. This cache stores it per point (float64
/// to keep the per-frame multiply sub-pixel exact at max zoom), and the
/// painter's per-frame work per point is `scale * unit - origin`: two
/// flops, no trig, no allocations.
class GlowProjectionCache {
  GlowProjectionCache._(this.ways, this.crs, this.stretches);

  /// The ways this cache was built from (identity-checked by the layer).
  final List<OverlayWay> ways;

  /// The CRS the units were projected with (identity-checked).
  final Crs crs;

  /// Every stretch with at least two points, in source order.
  final List<CachedStretch> stretches;

  /// Projects [ways] through [crs] into scale-1 Mercator coordinates.
  static GlowProjectionCache build(List<OverlayWay> ways, Crs crs) {
    final stretches = <CachedStretch>[];
    for (final (_, wayStretches) in ways) {
      for (final stretch in wayStretches) {
        if (stretch.length < 2) continue;
        final points = Float64List(stretch.length * 2);
        var minX = double.infinity;
        var maxX = double.negativeInfinity;
        var minY = double.infinity;
        var maxY = double.negativeInfinity;
        for (var i = 0; i < stretch.length; i++) {
          final (x, y) = crs.latLngToXY(stretch[i], 1);
          points[2 * i] = x;
          points[2 * i + 1] = y;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
        stretches.add(CachedStretch(points, minX, maxX, minY, maxY));
      }
    }
    return GlowProjectionCache._(ways, crs, stretches);
  }
}

/// Paints a [GlowProjectionCache] as two batched strokes.
class UnvisitedGlowPainter extends CustomPainter {
  UnvisitedGlowPainter({required this.camera, required this.cache});

  final MapCamera camera;
  final GlowProjectionCache cache;

  /// The wash: wide and faint.
  static const double _washWidth = 11;
  static const double _washAlpha = 0.09;

  /// The core: crisper, above every wash.
  static const double _coreWidth = 6.5;
  static const double _coreAlpha = 0.18;

  /// Points closer than this (screen px) collapse into their last kept
  /// neighbor: invisible at rest (sub-pixel) but at low zoom a dense OSM
  /// way sheds almost every point before it reaches a Path.
  static const double _decimatePx = 1;

  /// The per-frame screen transform for one cached (unitX, unitY) pair
  /// (see [GlowProjectionCache]'s decomposition comment) - isolated as
  /// a function so the exactness test can pin it against
  /// [MapCamera.projectAtZoom] itself.
  @visibleForTesting
  static Offset screenOffsetFor(
    double unitX,
    double unitY,
    double scale,
    Offset pixelOrigin,
  ) =>
      Offset(
        scale * unitX - pixelOrigin.dx,
        scale * unitY - pixelOrigin.dy,
      );

  @override
  void paint(Canvas canvas, Size size) {
    final stretches = cache.stretches;
    if (stretches.isEmpty) return;
    final crs = camera.crs;
    final scale = crs.scale(camera.zoom);
    final origin = camera.pixelOrigin;
    final bx = -origin.dx;
    final by = -origin.dy;
    // The cull rectangle at the same scale-1 basis: the camera's
    // rotation-aware visible bounds (this covers the rotated viewport,
    // whatever the course-up angle), grown a quarter per axis as the
    // LatLng pass always did - generous enough that a stretch's wide
    // wash bleeding in from just off-screen still draws.
    final (xSW, ySW) =
        crs.latLngToXY(camera.visibleBounds.southWest, 1);
    final (xNE, yNE) =
        crs.latLngToXY(camera.visibleBounds.northEast, 1);
    final xPad = (xNE - xSW) * 0.25;
    final yPad = (ySW - yNE) * 0.25;
    final minX = xSW - xPad;
    final maxX = xNE + xPad;
    final minY = yNE - yPad;
    final maxY = ySW + yPad;
    final wash = Path();
    final core = Path();
    var painted = false;
    for (final stretch in stretches) {
      if (stretch.maxX < minX ||
          stretch.minX > maxX ||
          stretch.maxY < minY ||
          stretch.minY > maxY) {
        continue;
      }
      if (_strokeInto(wash, stretch.points, scale, bx, by) < 2) continue;
      _strokeInto(core, stretch.points, scale, bx, by);
      painted = true;
    }
    // Nothing survived the cull: no draw calls at all (the overlay is
    // allowed to end up empty when the view has no unvisited roads).
    if (!painted) return;
    final washPaint = _stroke(_washWidth, _washAlpha);
    final corePaint = _stroke(_coreWidth, _coreAlpha);
    // Wash first: every core sits above every wash, uniform at junctions.
    canvas.drawPath(wash, washPaint);
    canvas.drawPath(core, corePaint);
  }

  Paint _stroke(double width, double alpha) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = Colors.blueGrey.withValues(alpha: alpha);

  /// Transforms and decimates one cached stretch into [path], straight
  /// from the flat unit list - no per-frame allocations. Returns the
  /// number of path commands that landed; under 2 means the stretch
  /// paints nothing. The first point always survives, and so does the
  /// last: a stretch whose every point sits within a pixel still paints
  /// its two-point skeleton, never a bare moveTo.
  static int _strokeInto(
      Path path, Float64List points, double scale, double bx, double by) {
    var commands = 0;
    var lastX = 0.0;
    var lastY = 0.0;
    var haveLast = false;
    final limit = _decimatePx * _decimatePx;
    for (var i = 0; i < points.length; i += 2) {
      final x = scale * points[i] + bx;
      final y = scale * points[i + 1] + by;
      if (!haveLast) {
        path.moveTo(x, y);
        lastX = x;
        lastY = y;
        haveLast = true;
        commands++;
      } else {
        final dx = x - lastX;
        final dy = y - lastY;
        if (dx * dx + dy * dy >= limit) {
          path.lineTo(x, y);
          lastX = x;
          lastY = y;
          commands++;
        }
      }
    }
    if (commands == 1) {
      path.lineTo(
          scale * points[points.length - 2] + bx,
          scale * points[points.length - 1] + by);
      commands++;
    }
    return commands;
  }

  @override
  bool shouldRepaint(UnvisitedGlowPainter oldDelegate) =>
      !identical(oldDelegate.cache, cache) || oldDelegate.camera != camera;
}
