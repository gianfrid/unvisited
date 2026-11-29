/// The viewport's answer to "how much road around here is still
/// unvisited", computed from the active road region and the tracks'
/// persisted unlock state.
///
/// The number is length-weighted: sum the way totals across the z12
/// buckets the camera bound spans, subtract what the persisted corridors
/// cover, and report the unvisited share - in meters, not by way count,
/// because a trunk road is worth more than two footways. This is the
/// chip's data feed and the foundation the unvisited-roads overlay
/// (backlog item 2) extends into geometry.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'road_format.dart';
import 'road_store.dart';
import 'way_geometry.dart';

/// One viewport way's still-unmatched geometry: the way's id (stable
/// across re-extracts) and the sub-polylines no corridor covers — the
/// dark remainder the unvisited-roads overlay draws.
typedef OverlayWay = (String id, List<List<LatLng>> stretches);

/// One way's cached scalars: geometry length in meters and its
/// bounding box as (minLat, maxLat, minLon, maxLon) - everything the
/// coverage and overlay passes need per way, without ever holding the
/// geometry itself.
typedef WayBox = (
  double length,
  double minLat,
  double maxLat,
  double minLon,
  double maxLon,
);

/// The viewport's covered/total road question, answered in meters.
class CoverageReport {
  const CoverageReport({
    required this.totalMeters,
    required this.matchedMeters,
    required this.wayCount,
    required this.bucketCount,
  });

  /// Sum of every viewport way's geometry length, meters.
  final double totalMeters;

  /// Sum of the ways' covered spans, meters (per-way capped at total).
  final double matchedMeters;

  /// Ways in the viewport's buckets.
  final int wayCount;

  /// Buckets that contributed ways.
  final int bucketCount;

  /// The unvisited share of the view's road network (0..1); 0.0 when
  /// the view has no roads at all - callers show nothing rather than
  /// report "100% unvisited" over open water.
  double get unvisitedRatio {
    if (totalMeters <= 0) return 0;
    var covered = matchedMeters / totalMeters;
    if (covered > 1) covered = 1;
    if (covered < 0) covered = 0;
    return 1 - covered;
  }
}

/// Aggregates viewport roads against all tracks' unlock state.
///
/// Per-bucket way totals are decoded once per bucket and kept in an LRU
/// of way-id-to-length maps - scalars only, never geometry, so the
/// worst case is tens of MB of maps, not decoded polylines. Reports are
/// memoized by viewport tile rectangle plus unlock epoch, so follow-
/// camera re-centers at an unchanged rectangle skip all work. A pass
/// whose epoch changed mid-walk (invalidate() landed while it awaited)
/// stores nothing, so the memo can never serve a superseded pass's
/// answer under the new epoch.
class ViewportCoverage {
  ViewportCoverage(this._store,
      {this.maxTilesPerAxis = 6, this.overlayMaxTiles = 3,
       this.maxCachedBuckets = 64});

  final RoadStore _store;

  /// The zoom floor: viewports spanning more z12 tiles per axis than
  /// this report nothing - whole-region compute is seconds even on
  /// desktop, and the share is meaningless at that zoom anyway.
  final int maxTilesPerAxis;

  /// The overlay's floor, tighter than the chip's: drawing every
  /// unmatched way across a 6x6-tile city view is dense noise, so the
  /// glow layer only renders when the viewport spans at most this
  /// many z12 tiles per axis. The chip keeps its wider floor.
  final int overlayMaxTiles;

  final int maxCachedBuckets;

  /// Bucket key to way-id-to-[WayBox] (length + bbox), decoded lazily.
  final Map<String, Map<String, WayBox>> _summaries = {};

  /// LRU order over [_summaries]' keys, oldest first.
  final List<String> _lru = [];

  String? _lastRectangle;

  /// The exact corners the memoized report was clipped for: the chip
  /// answers "the roads on screen", so its memo may only serve an
  /// unchanged view - any movement recomputes the scalar walk.
  LatLng? _lastSouthWest;
  LatLng? _lastNorthEast;

  int _corridorVersion = 0;

  int _computedAtVersion = -1;

  CoverageReport? _lastReport;

  /// Drop memoized reports - unlock data changed, so an unchanged
  /// viewport still needs a fresh answer.
  void invalidate() {
    _corridorVersion++;
    _lastReport = null;
    _lastSouthWest = null;
    _lastNorthEast = null;
    _lastOverlay = const [];
    _coveredSouthWest = null;
    _coveredNorthEast = null;
  }

  String? _lastOverlayRectangle;

  /// The covered rectangle (the view grown by a quarter per axis) the
  /// memoized overlay was clipped for: a later view inside it is
  /// provably covered by the same list, so the geometry pass still
  /// skips recenters and small pans - but a pan beyond the margin
  /// recomputes, and no view is served roads it cannot see.
  LatLng? _coveredSouthWest;
  LatLng? _coveredNorthEast;

  int _computedOverlayAtVersion = -1;

  List<OverlayWay> _lastOverlay = const [];

  /// The still-unvisited stretches of every way in the viewport, for
  /// the glow overlay layer (see [coverage] for the corner semantics
  /// and the corridor merge). Geometry reads go through the store's own
  /// bucket LRU: one transient decode per settle, no second geometry
  /// cache here. Ways fully covered by some corridor draw nothing, so
  /// they stay out. Below the [overlayMaxTiles] floor the list is
  /// empty - the chip keeps the wider view, the overlay abstains. The
  /// clip targets the covered rectangle (the view plus a 25% margin)
  /// and the memo serves it to any later view inside that rectangle,
  /// so a recenter or a small pan skips the geometry pass while every
  /// road on screen is guaranteed to be in the served list.
  Future<List<OverlayWay>> unvisitedIn(
    LatLng southWest,
    LatLng northEast,
    Map<String, List<List<LatLng>>> corridorsByWay,
  ) async {
    // Same epoch rule as coverage(): a pass invalidated mid-walk stores
    // nothing, so the memo can never serve its stale list.
    final enteredVersion = _corridorVersion;
    final rectangle = _rectangleFor(southWest, northEast,
        maxTiles: overlayMaxTiles);
    if (rectangle == null) {
      if (identical(_lastOverlay, const [])) return _lastOverlay;
      _lastOverlay = const [];
      _lastOverlayRectangle = null;
      _coveredSouthWest = null;
      _coveredNorthEast = null;
      return _lastOverlay;
    }
    final (x0, y0, x1, y1) = rectangle;
    final memoKey = '$x0,$y0,$x1,$y1';
    // The clip runs against the covered rectangle (the view grown by a
    // quarter per axis), and the memo serves this list only while the
    // incoming view stays inside that rectangle - a stale answer can
    // never miss roads the screen just gained. What the margin added
    // beyond the screen is culled at paint.
    final covered = _expanded(southWest, northEast);
    final coveredSouthWest = _coveredSouthWest;
    final coveredNorthEast = _coveredNorthEast;
    if (memoKey == _lastOverlayRectangle &&
        _computedOverlayAtVersion == _corridorVersion &&
        coveredSouthWest != null &&
        coveredNorthEast != null &&
        coveredSouthWest.latitude <= southWest.latitude &&
        coveredNorthEast.latitude >= northEast.latitude &&
        coveredSouthWest.longitude <= southWest.longitude &&
        coveredNorthEast.longitude >= northEast.longitude) {
      return _lastOverlay;
    }
    _lastOverlayRectangle = memoKey;
    _coveredSouthWest = covered.$1;
    _coveredNorthEast = covered.$2;

    // Multi-bucket ways register in every bucket their bbox touches -
    // deduplicate by id; the stretches would be identical anyway.
    final seen = <String>{};
    final out = <OverlayWay>[];
    for (var x = x0; x <= x1; x++) {
      for (var y = y0; y <= y1; y++) {
        final tileKey = _tileKey(x, y);
        if (!_hasBucket(tileKey)) continue;
        for (final way in _store.bucketByKey(tileKey)) {
          if (!seen.add(way.id)) continue;
          final pts = way.points;
          if (pts.length < 2) continue;
          // The clip for the covered rectangle (see the memo above):
          // a way whose bbox reaches it is in the list even when only
          // the margin holds it - the screen culls that at paint, and
          // a small pan into the margin finds it already glowing.
          var minLat = double.infinity;
          var maxLat = double.negativeInfinity;
          var minLon = double.infinity;
          var maxLon = double.negativeInfinity;
          for (final p in pts) {
            if (p.latitude < minLat) minLat = p.latitude;
            if (p.latitude > maxLat) maxLat = p.latitude;
            if (p.longitude < minLon) minLon = p.longitude;
            if (p.longitude > maxLon) maxLon = p.longitude;
          }
          if (minLat > covered.$2.latitude ||
              maxLat < covered.$1.latitude ||
              minLon > covered.$2.longitude ||
              maxLon < covered.$1.longitude) {
            continue;
          }
          final stretches =
              unvisitedStretches(pts, corridorsByWay[way.id] ?? const []);
          if (stretches.isNotEmpty) out.add((way.id, stretches));
        }
      }
      await Future<void>.delayed(Duration.zero);
    }
    if (_corridorVersion == enteredVersion) {
      _computedOverlayAtVersion = _corridorVersion;
      _lastOverlay = out;
    }
    return out;
  }

  String _tileKey(int x, int y) => '${x}_$y';

  /// The view grown by 25% per axis: the covered rectangle an overlay
  /// answer is clipped for and memoized under. Small enough that a
  /// deliberate pan crosses it and recomputes; wide enough that a
  /// follow-camera recenter stays inside and skips the geometry pass.
  (LatLng, LatLng) _expanded(LatLng southWest, LatLng northEast) {
    final lat = (northEast.latitude - southWest.latitude) * 0.25;
    final lon = (northEast.longitude - southWest.longitude) * 0.25;
    return (
      LatLng(southWest.latitude - lat, southWest.longitude - lon),
      LatLng(northEast.latitude + lat, northEast.longitude + lon),
    );
  }

  /// The x/y of the z12 tile containing [p] - the numbering
  /// [roadBucketKeyFor] buckets by, y growing southward.
  (int, int) _tileOf(LatLng p) {
    final parts = roadBucketKeyFor(p.latitude, p.longitude).split('_');
    return (int.parse(parts[0]), int.parse(parts[1]));
  }

  /// The z12 tile rectangle (x0, y0, x1, y1) covering the viewport from
  /// its [southWest] to its [northEast] corner, or null when it is
  /// wider or taller than [maxTiles] tiles (the caller's floor).
  (int, int, int, int)? _rectangleFor(LatLng southWest, LatLng northEast,
      {int? maxTiles}) {
    final (swX, swY) = _tileOf(southWest);
    final (neX, neY) = _tileOf(northEast);
    final x0 = math.min(swX, neX);
    final y0 = math.min(swY, neY);
    final x1 = math.max(swX, neX);
    final y1 = math.max(swY, neY);
    final floor = maxTiles ?? maxTilesPerAxis;
    if (x1 - x0 + 1 > floor || y1 - y0 + 1 > floor) {
      return null;
    }
    return (x0, y0, x1, y1);
  }

  /// Whether the store's directory has a payload for [key] - missing
  /// buckets (ocean, outside the extract) are skipped without a read.
  bool _hasBucket(String key) => _store.bucketPayloadBytes(key) > 0;

  /// Way-id-to-[WayBox] for [key], from cache or by decoding the
  /// bucket's ways once. Length and bbox come from one walk over the
  /// way's geometry. Ways register in every bucket their bbox touches,
  /// so a way's summary is identical in each of its buckets.
  Map<String, WayBox> _bucketSummaries(String key) {
    final cached = _summaries[key];
    if (cached != null) {
      _lru.remove(key);
      _lru.add(key);
      return cached;
    }
    final map = <String, WayBox>{};
    final distance = const Distance();
    for (final way in _store.bucketByKey(key)) {
      final pts = way.points;
      if (pts.length < 2) continue;
      var length = 0.0;
      var minLat = double.infinity;
      var maxLat = double.negativeInfinity;
      var minLon = double.infinity;
      var maxLon = double.negativeInfinity;
      for (var i = 0; i < pts.length; i++) {
        final p = pts[i];
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLon) minLon = p.longitude;
        if (p.longitude > maxLon) maxLon = p.longitude;
      }
      for (var i = 1; i < pts.length; i++) {
        length += distance.distance(pts[i - 1], pts[i]);
      }
      if (length > 0) {
        map[way.id] = (length, minLat, maxLat, minLon, maxLon);
      }
    }
    _summaries[key] = map;
    _lru.add(key);
    while (_lru.length > maxCachedBuckets) {
      _summaries.remove(_lru.removeAt(0));
    }
    return map;
  }

  /// Whether a way bbox intersects the camera's lat/lon rectangle - the
  /// clip that makes the pass answer "the roads on screen", not "the
  /// whole touched tiles". A way straddling an edge still counts, same
  /// conservatism as bucket registration itself.
  bool _intersects(
    WayBox box,
    LatLng southWest,
    LatLng northEast,
  ) =>
      box.$2 <= northEast.latitude &&
      box.$3 >= southWest.latitude &&
      box.$4 <= northEast.longitude &&
      box.$5 >= southWest.longitude;

  /// The covered/uncovered road lengths over the viewport from its
  /// [southWest] to its [northEast] corner, from [corridorsByWay]
  /// (way id to corridor polylines, already merged across tracks by
  /// the caller). The pass yields between tile
  /// columns so a big first pass keeps the UI responsive; the result
  /// lands in one state update. Returns null below the zoom floor or
  /// when the view holds no roads.
  Future<CoverageReport?> coverage(
    LatLng southWest,
    LatLng northEast,
    Map<String, List<List<LatLng>>> corridorsByWay,
  ) async {
    // The corridor epoch this pass entered at. The memo stores at the
    // end of the walk are written only if the epoch is unchanged by
    // then: a pass superseded mid-walk by invalidate() must not poison
    // the memo with its stale answer under the new epoch, where a later
    // call at the same view would memo-hit it.
    final enteredVersion = _corridorVersion;
    final rectangle = _rectangleFor(southWest, northEast);
    if (rectangle == null) return null;
    final (x0, y0, x1, y1) = rectangle;
    final key = '$x0,$y0,$x1,$y1';
    // The chip answers "the roads on screen", so the memo serves only
    // an unchanged view: duplicate settles (a rotation tap, a camera
    // settle that moved nothing) skip, while any real movement walks
    // the cached scalar summaries again - the number never answers an
    // older viewport.
    if (key == _lastRectangle &&
        _computedAtVersion == _corridorVersion &&
        _lastSouthWest == southWest &&
        _lastNorthEast == northEast) {
      return _lastReport;
    }
    _lastRectangle = key;
    _lastSouthWest = southWest;
    _lastNorthEast = northEast;

    // Way summaries for the viewport, deduplicated across tiles: a way
    // registers in every bucket its bbox touches, so it must count
    // once, by its full length. Roads whose bbox misses the camera's
    // rectangle (the rest of the touched tiles) stay out of both sums.
    final wayBoxes = <String, WayBox>{};
    var bucketCount = 0;
    for (var x = x0; x <= x1; x++) {
      for (var y = y0; y <= y1; y++) {
        final tileKey = _tileKey(x, y);
        if (!_hasBucket(tileKey)) continue;
        final summaries = _bucketSummaries(tileKey);
        if (summaries.isEmpty) continue;
        bucketCount++;
        for (final entry in summaries.entries) {
          if (!_intersects(entry.value, southWest, northEast)) continue;
          wayBoxes.putIfAbsent(entry.key, () => entry.value);
        }
      }
      await Future<void>.delayed(Duration.zero);
    }
    if (wayBoxes.isEmpty) {
      if (_corridorVersion == enteredVersion) {
        _computedAtVersion = _corridorVersion;
        _lastReport = null;
      }
      return null;
    }

    var totalMeters = 0.0;
    var coveredMeters = 0.0;
    final distance = const Distance();
    for (final entry in wayBoxes.entries) {
      final total = entry.value.$1;
      totalMeters += total;
      final corridors = corridorsByWay[entry.key];
      if (corridors == null) continue;
      var covered = 0.0;
      for (final corridor in corridors) {
        for (var i = 1; i < corridor.length; i++) {
          covered += distance.distance(corridor[i - 1], corridor[i]);
        }
      }
      coveredMeters += covered.clamp(0.0, total);
    }
    final report = CoverageReport(
      totalMeters: totalMeters,
      matchedMeters: coveredMeters,
      wayCount: wayBoxes.length,
      bucketCount: bucketCount,
    );
    if (_corridorVersion == enteredVersion) {
      _computedAtVersion = _corridorVersion;
      _lastReport = report;
    }
    return report;
  }
}
