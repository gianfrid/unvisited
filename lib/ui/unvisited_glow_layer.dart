import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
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
/// layer it replaces built one Polyline object per stretch and rebuilt
/// them on every map-page build. A dense region view serves tens of
/// thousands of stretches, so the difference is two draw calls versus
/// tens of thousands of per-object paths per frame; batching whole-Path
/// also keeps the old ordering rule, that a crossing road's wash never
/// covers a rival's core, uniform at junctions.
///
/// Camera plumbing mirrors flutter_map's own layers: MapCamera.of
/// rebuilds this widget on every camera move, and MobileLayerTransformer
/// applies the map's rotation around the painted screen space.
class UnvisitedGlowLayer extends StatelessWidget {
  const UnvisitedGlowLayer({super.key, required this.ways});

  /// The settled viewport's unvisited ways
  /// (see [ViewportCoverage.unvisitedIn]).
  final List<OverlayWay> ways;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return MobileLayerTransformer(
      child: CustomPaint(
        painter: UnvisitedGlowPainter(camera: camera, ways: ways),
        size: camera.size,
      ),
    );
  }
}

/// Paints [UnvisitedGlowLayer.ways] as two batched strokes.
class UnvisitedGlowPainter extends CustomPainter {
  UnvisitedGlowPainter({required this.camera, required this.ways});

  final MapCamera camera;
  final List<OverlayWay> ways;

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

  @override
  void paint(Canvas canvas, Size size) {
    if (ways.isEmpty) return;
    final visible = camera.visibleBounds;
    // The cull rectangle: the visible bounds grown by a quarter per axis
    // - rotation-proof (visibleBounds already covers the rotated view)
    // and generous enough to keep every stretch whose wash stroke bleeds
    // in from just off-screen. The overlay list was clipped for the
    // covered rectangle (the view + 25%); this pass drops what panning
    // moved off screen again.
    final latPad = (visible.north - visible.south) * 0.25;
    final lonPad = (visible.east - visible.west) * 0.25;
    final south = visible.south - latPad;
    final north = visible.north + latPad;
    final west = visible.west - lonPad;
    final east = visible.east + lonPad;
    final origin = camera.pixelOrigin;
    final wash = Path();
    final core = Path();
    var painted = false;
    for (final (_, stretches) in ways) {
      for (final stretch in stretches) {
        if (stretch.length < 2) continue;
        if (!stretchVisible(stretch, south, west, north, east)) continue;
        final pts = decimatedPoints(
            stretch, (p) => camera.projectAtZoom(p) - origin);
        if (pts.length < 2) continue;
        _addStroke(wash, pts);
        _addStroke(core, pts);
        painted = true;
      }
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

  static void _addStroke(Path path, List<Offset> pts) {
    path.moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
  }

  /// Whether the stretch's bbox meets the grown visible rectangle - the
  /// map-space cull that keeps off-screen stretches out of the Path.
  @visibleForTesting
  static bool stretchVisible(
      List<LatLng> stretch, double south, double west, double north, double east) {
    var minLat = 90.0;
    var maxLat = -90.0;
    var minLon = 180.0;
    var maxLon = -180.0;
    for (final p in stretch) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }
    return !(maxLat < south ||
        minLat > north ||
        maxLon < west ||
        minLon > east);
  }

  /// Screen-space points for [stretch] through [project] (isolated so
  /// tests can fake the projection), decimated to ~[_decimatePx]: the
  /// first point always survives, and so does the last - a stretch whose
  /// every point sits within a pixel still paints its two-point
  /// skeleton, never a bare moveTo.
  @visibleForTesting
  static List<Offset> decimatedPoints(
      List<LatLng> stretch, Offset Function(LatLng) project) {
    final out = <Offset>[];
    Offset? last;
    for (final p in stretch) {
      final o = project(p);
      final l = last;
      if (l == null ||
          (o - l).distanceSquared >= _decimatePx * _decimatePx) {
        out.add(o);
        last = o;
      }
    }
    if (out.length == 1 && stretch.length > 1) {
      out.add(project(stretch.last));
    }
    return out;
  }

  @override
  bool shouldRepaint(UnvisitedGlowPainter oldDelegate) =>
      !identical(oldDelegate.ways, ways) || oldDelegate.camera != camera;
}
