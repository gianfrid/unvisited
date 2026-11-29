/// A debug-only [PositionSource] for desktop Linux: it emits one fix per
/// [interval] along a circle of [radius] around ([startLat], [startLon])
/// at a constant [speed], so the whole recording pipeline — engine
/// filters, staging GPX, dashboard, follow-camera, stop-with-name,
/// unified import, startup salvage — can be exercised without a real
/// location source (e.g. on a machine without the geoclue service). It
/// is reachable only through the Settings "Debug recording" switch on
/// desktop Linux, where it replaces the GeoClue source; on Android
/// sessions always use the geolocator-backed source.
///
/// Pure Dart like the rest of `lib/recording/` (no Flutter, no latlong2),
/// and deterministic per tick: fix `i` sits at circle angle
/// `speed * i * interval / radius`, so unit tests need no clock mocking.
library;

import 'dart:math' as math;

import 'position_source.dart';

/// Meters per degree of latitude in the local flat-earth approximation the
/// circle uses — at the default 25 m radius the error is sub-millimeter.
const _metersPerDegreeLat = 111320.0;

class SimulatedPositionSource implements PositionSource {
  const SimulatedPositionSource({
    this.startLat = 45.4642,
    this.startLon = 9.1900,
    this.radius = 25.0,
    this.speed = 1.5,
    this.interval = const Duration(seconds: 1),
    this.accuracy = 5.0,
    this.ele = 10.0,
  });

  /// Circle center (the map's center when the session starts, in the UI).
  final double startLat;
  final double startLon;

  /// Circle radius in meters.
  final double radius;

  /// Ground speed along the circle in m/s — above the session's
  /// moving-speed threshold, so fixes carry a real heading.
  final double speed;

  /// Time between fixes.
  final Duration interval;

  /// Reported horizontal accuracy in meters — well below the session's
  /// ~50 m drop threshold, so no fix is filtered out.
  final double accuracy;

  /// Constant reported elevation, or null.
  final double? ele;

  @override
  Stream<PositionFix> get stream => _fixes();

  Stream<PositionFix> _fixes() async* {
    final start = DateTime.now().toUtc();
    final intervalSeconds = interval.inMicroseconds / 1e6;
    final lonScale =
        _metersPerDegreeLat * math.cos(startLat * math.pi / 180);
    var tick = 0;
    while (true) {
      if (tick > 0) await Future<void>.delayed(interval);
      // Circle angle at this tick; the velocity's bearing is the tangent,
      // 90° ahead of the position angle.
      final phi = speed * tick * intervalSeconds / radius;
      yield PositionFix(
        lat: startLat + radius * math.cos(phi) / _metersPerDegreeLat,
        lon: startLon + radius * math.sin(phi) / lonScale,
        time: start.add(interval * tick),
        ele: ele,
        accuracy: accuracy,
        speed: speed,
        heading: (phi * 180 / math.pi + 90) % 360,
      );
      tick++;
    }
  }
}
