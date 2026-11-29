/// The desktop Linux [PositionSource]: GeoClue2 over the system D-Bus
/// (via `package:geoclue`, which wraps the org.freedesktop.GeoClue2
/// service that ships with desktop distributions), plugged into the same
/// seam as the geolocator-backed Android source — the engine, staging
/// and dashboard never know which one feeds them.
///
/// GeoClue authorizes per desktop entry through the session's polkit
/// agent, so the client presents [geoclueDesktopId] — the basename of
/// `linux/gianfrid.unvisited.desktop`, installed user-locally by
/// `linux/desktop-entry.sh install` (the AppImage bundles it). Without
/// an installed entry the agent denies [probe] and the session never
/// starts; that denial is the Linux counterpart of Android's permission
/// gate. GeoClue works while-in-use only — the client starts with the
/// Record action and stops when the session's stream subscription is
/// cancelled (`GeoClue.getLocationUpdates` stops its client in the
/// stream's `finally`), so nothing location-related runs in the
/// background.
///
/// Pure Dart like the rest of `lib/recording/` (no Flutter imports);
/// construct it only on Linux — the D-Bus client throws on other
/// platforms, and nothing there references this class.
library;

import 'dart:io';

import 'package:geoclue/geoclue.dart';

import 'position_source.dart';

/// The desktop entry id the GeoClue polkit agent authorizes against
/// (see `linux/gianfrid.unvisited.desktop`).
const String geoclueDesktopId = 'gianfrid.unvisited.desktop';

class GeocluePositionSource implements PositionSource {
  const GeocluePositionSource({this.desktopId = geoclueDesktopId});

  /// Passed to the GeoClue client before start, for polkit authorization.
  final String desktopId;

  @override
  Stream<PositionFix> get stream =>
      GeoClue.getLocationUpdates(desktopId: desktopId).map(positionFixFrom);

  /// One GeoClue location through the engine's seam. GeoClue already
  /// reports its unknown sentinels as null/-1 (heading, speed, altitude),
  /// which the mapper forwards as null — the engine then falls back to
  /// displacement-derived values exactly as it does for Android fixes;
  /// the standstill rule (a sub-threshold fix reports no heading) is the
  /// engine's own speed gate, not the source's.
  static PositionFix positionFixFrom(GeoClueLocation location) =>
      PositionFix(
        lat: location.latitude,
        lon: location.longitude,
        ele: location.altitude,
        accuracy: location.accuracy.isFinite && location.accuracy >= 0
            ? location.accuracy
            : null,
        speed: location.speed,
        heading: location.heading,
        // GeoClue's timestamp is the fix's own UTC instant (µs since
        // epoch); fall back to the receive time when a backend reports
        // none. Either way the engine's staleness test sees a UTC time.
        time: (location.timestamp ?? DateTime.now()).toUtc(),
      );

  /// The Linux permission gate: can this app start a GeoClue client at
  /// all? Starting the client is where the polkit agent asks — a missing
  /// geoclue service or a denial throws here, so [startRecording] fails
  /// closed (the record-declined toast) instead of opening a session no
  /// source can feed. Never called off Linux.
  static Future<bool> probe({
    String desktopId = geoclueDesktopId,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (!Platform.isLinux) return false;
    GeoClueManager? manager;
    try {
      manager = GeoClueManager();
      await manager.connect().timeout(timeout);
      final client = await manager.getClient().timeout(timeout);
      await client.setDesktopId(desktopId).timeout(timeout);
      await client.start().timeout(timeout);
      await client.stop().timeout(timeout);
      return true;
    } catch (_) {
      // No system bus / no geoclue service / polkit denied / timed out:
      // all read as "no location here".
      return false;
    } finally {
      try {
        await manager?.close();
      } catch (_) {
        // Teardown of a failed connect must not mask the probe's answer.
      }
    }
  }
}
