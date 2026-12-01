
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
// latlong2 exports its own generic Path<T>; the Path under test is
// dart:ui's.
import 'package:latlong2/latlong.dart' hide Path;
import 'package:unvisited/road/road_coverage.dart';
import 'package:unvisited/ui/unvisited_glow_layer.dart';

void main() {
  MapCamera camera({double zoom = 13}) => MapCamera(
        crs: const Epsg3857(),
        center: const LatLng(52.5200, 13.4070),
        zoom: zoom,
        rotation: 0,
        nonRotatedSize: const Size(800, 600),
        size: const Size(800, 600),
      );

  // Two ways crossing the camera's center, each with one stretch.
  List<OverlayWay> ways() => [
        (
          '1001',
          [
            const [LatLng(52.5190, 13.4050), LatLng(52.5210, 13.4050)]
          ]
        ),
        (
          '1002',
          [
            const [LatLng(52.5200, 13.4060), LatLng(52.5200, 13.4080)]
            ]
        ),
      ];

  group('the cached fast path is the camera projection', () {
    test('screenOffsetFor matches projectAtZoom across zooms', () {
      const samples = [
        LatLng(52.5190, 13.4050),
        LatLng(-33.8688, 151.2093),
        LatLng(64.1466, -21.9426),
        LatLng(35.6762, 139.6503),
        LatLng(-54.8019, -68.3030),
      ];
      const zooms = [11.0, 12.5, 13.0, 14.0, 15.0, 16.0];
      final crs = camera().crs;
      for (final zoom in zooms) {
        final c = camera(zoom: zoom);
        final scale = crs.scale(zoom);
        final origin = c.pixelOrigin;
        for (final p in samples) {
          final (unitX, unitY) = crs.latLngToXY(p, 1);
          final fast = UnvisitedGlowPainter.screenOffsetFor(
              unitX, unitY, scale, origin);
          final truth = c.projectAtZoom(p) - origin;
          expect(fast.dx, closeTo(truth.dx, 1e-6),
              reason: 'dx at zoom $zoom for $p');
          expect(fast.dy, closeTo(truth.dy, 1e-6),
              reason: 'dy at zoom $zoom for $p');
        }
      }
    });
  });

  group('UnvisitedGlowPainter paint', () {
    test('paints exactly one wash Path and one core Path, wash first', () {
      final canvas = _CountingCanvas();
      UnvisitedGlowPainter(
        camera: camera(),
        cache: GlowProjectionCache.build(ways(), camera().crs),
      ).paint(canvas, const Size(800, 600));
      expect(canvas.strokes, hasLength(2));
      // The wash first, the core above it: every core sits above every
      // wash, uniform at junctions.
      expect(canvas.strokes.first.width, 11);
      expect(canvas.strokes.first.color.a, closeTo(0.09, 0.001));
      expect(canvas.strokes.last.width, 6.5);
      expect(canvas.strokes.last.color.a, closeTo(0.18, 0.001));
      // Both strokes batch the same stretches: both Path objects carry
      // two sub-paths (one moveTo per stretch).
      expect(canvas.strokes.first.components, 2);
      expect(canvas.strokes.last.components, 2);
    });

    test('an empty overlay paints nothing', () {
      final canvas = _CountingCanvas();
      UnvisitedGlowPainter(
        camera: camera(),
        cache: GlowProjectionCache.build(const [], camera().crs),
      ).paint(canvas, const Size(800, 600));
      expect(canvas.strokes, isEmpty);
    });

    test('a fully off-screen overlay paints nothing', () {
      final paris = [
        (
          '2001',
          [
            const [LatLng(48.8584, 2.2945), LatLng(48.8585, 2.2946)]
          ]
        ),
      ];
      final canvas = _CountingCanvas();
      UnvisitedGlowPainter(
        camera: camera(),
        cache: GlowProjectionCache.build(paris, camera().crs),
      ).paint(canvas, const Size(800, 600));
      expect(canvas.strokes, isEmpty);
    });

    test('dense sub-pixel stretches keep their two-point skeleton', () {
      // Ten points packed into well under a screen pixel at zoom 13:
      // the Path must still carry a moveTo and a lineTo, not a bare
      // moveTo. (The steps stay above the native path's float32
      // epsilon so the contour measures truly non-zero.)
      final dense = [
        (
          '3001',
          [
            [
              for (var i = 0; i < 10; i++)
                LatLng(52.5200 + i * 1e-8, 13.4070 + i * 1e-8),
            ]
          ]
        ),
      ];
      final canvas = _CountingCanvas();
      UnvisitedGlowPainter(
        camera: camera(),
        cache: GlowProjectionCache.build(dense, camera().crs),
      ).paint(canvas, const Size(800, 600));
      expect(canvas.strokes, hasLength(2));
      // A sub-path with only a moveTo reports zero contour length; a
      // moveTo+lineTo pair has positive length.
      expect(canvas.strokes.first.contourLength, greaterThan(0));
    });

    test('shouldRepaint follows the cache identity and the camera', () {
      final cam = camera();
      final cache = GlowProjectionCache.build(ways(), cam.crs);
      final a = UnvisitedGlowPainter(camera: cam, cache: cache);
      expect(
          a.shouldRepaint(
              UnvisitedGlowPainter(camera: cam, cache: cache)),
          isFalse);
      // MapCamera has value ==, so the difference must be real (zoom).
      expect(
          a.shouldRepaint(UnvisitedGlowPainter(
              camera: camera(zoom: 14), cache: cache)),
          isTrue);
      // A rebuilt cache (same content, new identity) repaints.
      expect(
          a.shouldRepaint(UnvisitedGlowPainter(
              camera: cam, cache: GlowProjectionCache.build(ways(), cam.crs))),
          isTrue);
    });
  });

  group('the layer re-projects only when the ways change', () {
    testWidgets('camera moves reuse the cache, a new ways list rebuilds',
        (tester) async {
      final controller = MapController();
      final w = ways();
      Widget tree(List<OverlayWay> ways) => Directionality(
            textDirection: TextDirection.ltr,
            child: FlutterMap(
              mapController: controller,
              options: const MapOptions(
                initialCenter: LatLng(52.5200, 13.4070),
                initialZoom: 13,
              ),
              children: [UnvisitedGlowLayer(ways: ways)],
            ),
          );
      await tester.pumpWidget(tree(w));
      await tester.pump();
      final state = tester.state<UnvisitedGlowLayerState>(
          find.byType(UnvisitedGlowLayer));
      expect(state.cacheBuilds, 1, reason: 'built once on first layout');

      // Panning and zooming (the every-frame camera moves) never
      // re-project.
      controller.move(const LatLng(52.5300, 13.4100), 15);
      await tester.pump();
      controller.move(const LatLng(52.5500, 13.4300), 11.5);
      await tester.pump();
      expect(state.cacheBuilds, 1,
          reason: 'camera moves must reuse the projected cache');

      // A new ways identity (per camera settle) re-projects once.
      await tester.pumpWidget(tree(ways()));
      await tester.pump();
      expect(state.cacheBuilds, 2);
    });
  });
}

/// One recorded stroke: the paint's constants, the Path's sub-path count
/// (how many stretches the batched path holds) and the first contour's
/// length (a bare moveTo reports zero).
class _RecordedStroke {
  _RecordedStroke(this.width, this.color, this.components,
      this.contourLength);

  final double width;
  final Color color;
  final int components;
  final double contourLength;
}

/// A Canvas that records only [Canvas.drawPath] calls; everything else
/// the painter might touch is a no-op through [noSuchMethod].
class _CountingCanvas implements Canvas {
  final strokes = <_RecordedStroke>[];

  @override
  void drawPath(Path path, Paint paint) {
    final metrics = path.computeMetrics().toList();
    strokes.add(_RecordedStroke(paint.strokeWidth, paint.color,
        metrics.length, metrics.isEmpty ? 0 : metrics.first.length));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
