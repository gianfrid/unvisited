/// The geolocator [PositionSource] for the platforms that are neither
/// Android (which has its own foreground-service source,
/// `AndroidPositionSource`) nor desktop Linux (GeoClue2 over D-Bus,
/// `GeocluePositionSource`): macOS, Windows and the other geolocator
/// platforms. On macOS geolocator_apple drives CoreLocation while-in-use;
/// on Windows geolocator_windows drives the Windows Location API. Either
/// way the Record action starts the session in the foreground and the
/// stream lives exactly as long as the session's subscription, so nothing
/// location-related ever runs in the background (SPEC's recording rule;
/// `allowBackgroundLocationUpdates` stays false).
library;

import 'dart:io';

import 'package:geolocator/geolocator.dart';

import 'position_source.dart';

/// One geolocator fix through the engine's seam; shared by every
/// geolocator-backed source ([AndroidPositionSource] included). geolocator
/// packs the same numbers the engine filters on (accuracy/speed/heading in
/// SI); non-finite or negative sentinels become null and the engine
/// degrades per field.
PositionFix geolocatorPositionFix(Position p) => PositionFix(
      lat: p.latitude,
      lon: p.longitude,
      ele: p.altitude.isFinite ? p.altitude : null,
      accuracy: p.accuracy.isFinite && p.accuracy >= 0 ? p.accuracy : null,
      speed: p.speed.isFinite && p.speed >= 0 ? p.speed : null,
      heading: p.heading.isFinite && p.heading >= 0 ? p.heading : null,
      time: p.timestamp.toUtc(),
    );

/// Fixes flowing from geolocator with platform-appropriate settings: best
/// accuracy and no distance filter — the engine's own filters decide
/// acceptance, a plugin-level distance filter would silently drop real
/// fixes the engine must judge. On Apple platforms the settings also carry
/// the fitness activity type and explicitly no background updates;
/// CoreLocation has no interval knob, so the 1 Hz-ish cadence is the
/// engine's distance thinning's job, same as on Android's no-filter stream.
class GeolocatorPositionSource implements PositionSource {
  const GeolocatorPositionSource();

  @override
  Stream<PositionFix> get stream => Geolocator.getPositionStream(
        locationSettings: (Platform.isMacOS || Platform.isIOS)
            ? AppleSettings(
                accuracy: LocationAccuracy.best,
                distanceFilter: 0,
                activityType: ActivityType.fitness,
                allowBackgroundLocationUpdates: false,
              )
            : const LocationSettings(accuracy: LocationAccuracy.best),
      ).map(geolocatorPositionFix);
}
