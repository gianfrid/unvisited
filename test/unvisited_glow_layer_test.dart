import 'dart:ui';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
// latlong2 exports its own generic Path<T>; the Path under test is
// dart:ui's.
import 'package:latlong2/latlong.dart' hide Path;
import 'package:unvisited/road/road_coverage.dart';
import 'package:unvisited/ui/unvisited_glow_layer.dart';

void main() {
  group('UnvisitedGlowPainter helpers', () {
    Offset project(LatLng p) => Offset(p.longitude * 100, -p.latitude * 100);

    test('decimatedPoints keeps endpoints and sheds sub-pixel points', () {
      // Ten points 5 px apart: everything survives.
      final spread = UnvisitedGlowPainter.decimatedPoints(
          [for (var i = 0; i < 10; i++) LatLng(0, i * 0.05)], project);
      expect(spread, hasLength(10));

      // Three points 0.5 px apart: the middle one collapses into its
      // neighbor (first and last survive, so a visible segment remains).
      final dense = UnvisitedGlowPainter.decimatedPoints([
        const LatLng(0, 0),
        const LatLng(0, 0.005),
        const LatLng(0, 0.01),
      ], project);
      expect(dense.first, const Offset(0, 0));
      expect(dense.last, const Offset(1, 0));
    });

    test('a stretch inside one pixel still paints two points', () {
      // Every point within 1 px of the first: the fallback keeps the
      // last point too, never a bare moveTo.
      final tiny = UnvisitedGlowPainter.decimatedPoints([
        const LatLng(0, 0),
        const LatLng(0, 0.002),
        const LatLng(0, 0.004),
      ], project);
      expect(tiny, hasLength(2));
      expect(tiny.first, const Offset(0, 0));
      expect(tiny.last, const Offset(0.4, 0));
    });

    test('stretchVisible keeps what meets the rectangle, drops the rest', () {
      // Berlin-scale rectangle.
      const south = 52.5, west = 13.4, north = 52.55, east = 13.45;
      final inside = [const LatLng(52.52, 13.41), const LatLng(52.53, 13.42)];
      expect(UnvisitedGlowPainter.stretchVisible(inside, south, west, north, east),
          isTrue);
      // Straddling the west edge still counts (the conservative bbox rule).
      final straddling = [
        const LatLng(52.52, 13.39),
        const LatLng(52.52, 13.42),
      ];
      expect(
          UnvisitedGlowPainter.stretchVisible(
              straddling, south, west, north, east),
          isTrue);
      // Paris is not in the rectangle.
      final away = [const LatLng(48.85, 2.29), const LatLng(48.86, 2.30)];
      expect(UnvisitedGlowPainter.stretchVisible(away, south, west, north, east),
          isFalse);
    });
  });

  group('UnvisitedGlowPainter paint', () {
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

    test('paints exactly one wash Path and one core Path, wash first', () {
      final canvas = _CountingCanvas();
      UnvisitedGlowPainter(camera: camera(), ways: ways())
          .paint(canvas, const Size(800, 600));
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
      UnvisitedGlowPainter(camera: camera(), ways: const [])
          .paint(canvas, const Size(800, 600));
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
      UnvisitedGlowPainter(camera: camera(), ways: paris)
          .paint(canvas, const Size(800, 600));
      expect(canvas.strokes, isEmpty);
    });

    test('shouldRepaint follows the ways identity and the camera', () {
      final cam = camera();
      final w = ways();
      final a = UnvisitedGlowPainter(camera: cam, ways: w);
      expect(a.shouldRepaint(UnvisitedGlowPainter(camera: cam, ways: w)),
          isFalse);
      // MapCamera has value ==, so the difference must be real (zoom).
      expect(
          a.shouldRepaint(
              UnvisitedGlowPainter(camera: camera(zoom: 14), ways: w)),
          isTrue);
      expect(a.shouldRepaint(UnvisitedGlowPainter(camera: cam, ways: ways())),
          isTrue);
    });
  });
}

/// One recorded stroke: the paint's constants plus the Path's sub-path
/// count (how many stretches the batched path holds).
class _RecordedStroke {
  _RecordedStroke(this.width, this.color, this.components);

  final double width;
  final Color color;
  final int components;
}

/// A Canvas that records only [Canvas.drawPath] calls; everything else
/// the painter might touch is a no-op through [noSuchMethod].
class _CountingCanvas implements Canvas {
  final strokes = <_RecordedStroke>[];

  @override
  void drawPath(Path path, Paint paint) {
    strokes.add(_RecordedStroke(
        paint.strokeWidth, paint.color, path.computeMetrics().length));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
