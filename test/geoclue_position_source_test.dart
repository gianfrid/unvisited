import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geoclue/geoclue.dart';
import 'package:unvisited/recording/geoclue_position_source.dart';
import 'package:unvisited/ui/recording_controller.dart';

// The mapper is pure: GeoClueLocation is a plain data class, so these
// tests need no D-Bus. probe() and the live stream are deliberately not
// exercised here — they talk to the real system bus.
void main() {
  test('maps a full GeoClue location onto a PositionFix', () {
    final stamp = DateTime.fromMillisecondsSinceEpoch(
      1767225600000,
      isUtc: false,
    );
    final fix = GeocluePositionSource.positionFixFrom(
      GeoClueLocation(
        latitude: 45.4642,
        longitude: 9.19,
        accuracy: 12.5,
        altitude: 122.0,
        speed: 3.2,
        heading: 87.0,
        timestamp: stamp,
      ),
    );

    expect(fix.lat, 45.4642);
    expect(fix.lon, 9.19);
    expect(fix.ele, 122.0);
    expect(fix.accuracy, 12.5);
    expect(fix.speed, 3.2);
    expect(fix.heading, 87.0);
    // The instant survives the conversion to UTC.
    expect(fix.time.isUtc, isTrue);
    expect(fix.time, stamp.toUtc());
  });

  test('forwards GeoClue unknowns as nulls and guards bad accuracy', () {
    final fix = GeocluePositionSource.positionFixFrom(
      GeoClueLocation(
        latitude: 45.0,
        longitude: 9.0,
        accuracy: -1,
        altitude: null, // GeoClue's -maxFinite sentinel arrives as null
        speed: null, // -1 sentinel arrives as null
        heading: null, // -1 sentinel arrives as null
        timestamp: null,
      ),
    );

    expect(fix.ele, isNull);
    expect(fix.speed, isNull);
    expect(fix.heading, isNull);
    expect(fix.accuracy, isNull); // negative accuracy is not a fix's error
    // No backend timestamp: the receive time, as UTC.
    expect(fix.time.isUtc, isTrue);
    expect(
      DateTime.now().toUtc().difference(fix.time).inSeconds.abs(),
      lessThan(5),
    );
  });

  test('a standstill fix keeps its course handling to the engine', () {
    // GeoClue reports heading -1 at standstill, which arrives here as
    // null; the engine's own speed gate is what holds the last course.
    final fix = GeocluePositionSource.positionFixFrom(
      GeoClueLocation(
        latitude: 45.0,
        longitude: 9.0,
        accuracy: 30,
        speed: 0.0,
        heading: null,
        timestamp: DateTime.now().toUtc(),
      ),
    );
    expect(fix.speed, 0.0);
    expect(fix.heading, isNull);
  });

  test('defaultPositionSource is the GeoClue source on Linux', () {
    if (!Platform.isLinux) return; // CI/dev hosts are Linux
    expect(defaultPositionSource(), isA<GeocluePositionSource>());
  });

  test('the desktop id matches the shipped desktop entry', () {
    // linux/gianfrid.unvisited.desktop is what the polkit agent
    // authorizes against; the id is its basename.
    expect(geoclueDesktopId, 'gianfrid.unvisited.desktop');
  });
}
