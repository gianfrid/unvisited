import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:unvisited/recording/geolocator_position_source.dart';

Position _position({
  double altitude = 0,
  double accuracy = 0,
  double heading = 0,
  double speed = 0,
  DateTime? timestamp,
}) => Position(
       longitude: 9.19,
       latitude: 45.46,
       timestamp: timestamp ?? DateTime.utc(2026, 11, 30, 12),
       accuracy: accuracy,
       altitude: altitude,
       altitudeAccuracy: 0,
       heading: heading,
       headingAccuracy: 0,
       speed: speed,
       speedAccuracy: 0,
     );

void main() {
  test('a full fix maps through with every field', () {
    final fix = geolocatorPositionFix(_position(
      altitude: 123.5,
      accuracy: 4.2,
      heading: 270,
      speed: 3.1,
    ));
    expect(fix.lat, 45.46);
    expect(fix.lon, 9.19);
    expect(fix.ele, 123.5);
    expect(fix.accuracy, 4.2);
    expect(fix.heading, 270);
    expect(fix.speed, 3.1);
    expect(fix.time, DateTime.utc(2026, 11, 30, 12));
  });

  test('non-finite and negative sentinels become null', () {
    final fix = geolocatorPositionFix(_position(
      altitude: double.nan,
      accuracy: double.infinity,
      heading: double.negativeInfinity,
      speed: -1,
    ));
    expect(fix.ele, isNull);
    expect(fix.accuracy, isNull);
    expect(fix.heading, isNull);
    expect(fix.speed, isNull);
  });

  test('the timestamp is normalized to UTC', () {
    final local = DateTime(2026, 11, 30, 14); // local zone
    final fix = geolocatorPositionFix(_position(timestamp: local));
    expect(fix.time.isUtc, isTrue);
    expect(fix.time, local.toUtc());
  });
}
