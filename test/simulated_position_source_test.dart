import 'package:flutter_test/flutter_test.dart';
import 'package:unvisited/geo.dart';
import 'package:unvisited/recording/simulated_position_source.dart';

void main() {
  test('emits deterministic fixes along a constant-speed circle', () async {
    const source = SimulatedPositionSource(
      startLat: 45.0,
      startLon: 9.0,
      radius: 25,
      speed: 1.5,
      interval: Duration(milliseconds: 50),
      accuracy: 5,
      ele: 10,
    );
    // take() also proves the infinite stream cancels cleanly.
    final fixes = await source.stream.take(20).toList();

    expect(fixes, hasLength(20));

    // Monotonic UTC timestamps spaced exactly by the interval.
    for (var i = 0; i < fixes.length; i++) {
      expect(fixes[i].time.isUtc, isTrue);
      if (i > 0) {
        expect(
          fixes[i].time.difference(fixes[i - 1].time),
          const Duration(milliseconds: 50),
        );
      }
    }

    // Every fix sits on the circle around the start point.
    for (final f in fixes) {
      expect(haversineMeters(45.0, 9.0, f.lat, f.lon), closeTo(25, 0.5));
    }

    // Consecutive fixes move at the configured speed along the arc
    // (chord vs arc differ negligibly at 1.5 m/s * 50 ms per step).
    for (var i = 1; i < fixes.length; i++) {
      final step = haversineMeters(
        fixes[i - 1].lat,
        fixes[i - 1].lon,
        fixes[i].lat,
        fixes[i].lon,
      );
      expect(step, closeTo(1.5 * 0.05, 0.005));
    }

    // Field values the engine filters on: accuracy below the ~50 m drop
    // threshold, speed above the moving threshold, heading always known.
    var lastHeading = fixes.first.heading!;
    for (final f in fixes) {
      expect(f.accuracy, 5);
      expect(f.speed, 1.5);
      expect(f.ele, 10);
      expect(f.heading, inInclusiveRange(0, 360));
      lastHeading = f.heading!;
    }
    // The circle turns: headings actually change across the stream.
    expect(fixes.last.heading, isNot(closeTo(fixes.first.heading!, 1)));
    expect(lastHeading, greaterThanOrEqualTo(0));
  });

  test('the first fix is immediate, at the circle\'s north point heading east', () async {
    const source = SimulatedPositionSource();
    // Tick 0 is yielded without waiting for the interval.
    final first = await source.stream.first;
    expect(first.lat, closeTo(45.4642 + 25 / 111320, 1e-9));
    expect(first.lon, closeTo(9.19, 1e-9));
    expect(first.heading, closeTo(90, 1e-9));
    expect(first.accuracy, lessThan(50)); // under the session's drop threshold
    expect(first.speed, greaterThan(0.5)); // over the moving threshold
  });
}
