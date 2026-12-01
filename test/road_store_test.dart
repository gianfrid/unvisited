import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:unvisited/road/road_format.dart';
import 'package:unvisited/road/road_store.dart';

import 'helpers.dart';

void main() {
  group('polyline5 codec', () {
    test('round-trips exact coordinates', () {
      const points = [
        (52.52000, 13.40500),
        (52.52100, 13.40600),
        (52.51950, 13.40450),
      ];
      final decoded = decodePolyline5(encodePolyline5(points));
      expect(decoded.length, points.length);
      for (var i = 0; i < points.length; i++) {
        expect(decoded[i].$1, closeTo(points[i].$1, 1e-5));
        expect(decoded[i].$2, closeTo(points[i].$2, 1e-5));
      }
    });

    test('matches the reference example from the polyline spec', () {
      // The Google documentation's worked example: (38.5, -120.2),
      // (40.7, -120.95), (43.252, -126.453) → the canonical string.
      final encoded = encodePolyline5([
        (38.5, -120.2),
        (40.7, -120.95),
        (43.252, -126.453),
      ]);
      expect(encoded, '_p~iF~ps|U_ulLnnqC_mqNvxq`@');
      final decoded = decodePolyline5(encoded);
      // 1e-5 deg is the format's precision; float rounding can land a hair
      // past it, so compare at 2e-5 (~2 m — still finer than the fog grid).
      expect(decoded.first.$1, closeTo(38.5, 2e-5));
      expect(decoded.first.$2, closeTo(-120.2, 2e-5));
      expect(decoded.last.$1, closeTo(43.252, 2e-5));
      expect(decoded.last.$2, closeTo(-126.453, 2e-5));
    });

    test('handles negative deltas (south/west movement)', () {
      const points = [(52.52, 13.41), (52.51, 13.40)];
      final decoded = decodePolyline5(encodePolyline5(points));
      expect(decoded.last.$1, closeTo(52.51, 2e-5));
      expect(decoded.last.$2, closeTo(13.40, 2e-5));
    });

    test('rejects truncated input', () {
      expect(() => decodePolyline5('!!!'),
          throwsA(isA<RoadFormatException>()));
    });
  });

  group('bucket keys', () {
    test('a tile key is stable and street-scale', () {
      final key = roadBucketKeyFor(52.5200, 13.4050);
      expect(key, roadBucketKeyFor(52.5201, 13.4051));
      // A different city is in a different tile.
      expect(key, isNot(roadBucketKeyFor(48.8584, 2.2945)));
    });
  });

  group('RoadStore', () {
    RoadStore openFixture() =>
        RoadStore.parse(fixture('test_roads.unvisited-roads'));

    test('opens the synthetic fixture and exposes the ways', () {
      final store = openFixture();
      expect(store.bucketCount, 1);
      final ways = store.bucketAt(52.5200, 13.4070);
      final main = ways.singleWhere((w) => w.id == '1001');
      expect(main.name, 'Main Street');
      expect(main.highwayClass, 'residential');
    });

    test('decodes geometry exactly', () {
      final way = openFixture()
          .bucketAt(52.5200, 13.4050)
          .singleWhere((w) => w.id == '1001');
      final pts = way.points;
      expect(pts.length, 2);
      expect(pts.first, const LatLng(52.5200, 13.4050));
      expect(pts.last, const LatLng(52.5200, 13.4100));
    });

    test('buckets contain the ways crossing the tile', () {
      final store = openFixture();
      // All three fixture streets sit inside one z12 tile around Berlin.
      final bucket = store.bucketAt(52.5200, 13.4070);
      expect(bucket.map((w) => w.id), containsAll(['1001', '1002', '1003']));
      // An unrelated position's bucket is empty.
      expect(store.bucketAt(48.8584, 2.2945), isEmpty);
    });

    test('bucketKeysNear covers the tile edges', () {
      final store = openFixture();
      final keys = store.bucketKeysNear(52.5200, 13.4050);
      expect(keys.length, 9);
      expect(keys, contains(roadBucketKeyFor(52.5200, 13.4050)));
      // Querying all near keys finds the ways even from a tile-edge point.
      final found = [
        for (final key in keys) ...store.bucketByKey(key),
      ];
      expect(found.map((w) => w.id), containsAll(['1001', '1002', '1003']));
    });

    test('a bucket is parsed once and served from cache', () {
      final store = openFixture();
      final first = store.bucketAt(52.5200, 13.4070);
      final second = store.bucketAt(52.5200, 13.4070);
      expect(identical(first, second), isTrue,
          reason: 'repeat access must hit the bucket cache');
      final cross = second.singleWhere((w) => w.id == '1002');
      expect(cross.points.first, const LatLng(52.5180, 13.4075));
    });

    test('opens from disk and serves buckets lazily', () {
      final dir = Directory.systemTemp.createTempSync('unvisited-road');
      addTearDown(() {
        try {
          dir.deleteSync(recursive: true);
        } on Exception {
          // Best-effort cleanup.
        }
      });
      final path = '${dir.path}${Platform.pathSeparator}roads.roads';
      File(path).writeAsBytesSync(fixture('test_roads.unvisited-roads'));
      final store = RoadStore.open(path);
      addTearDown(store.close);
      expect(store.bucketCount, 1);
      final ways = store.bucketAt(52.5200, 13.4070);
      expect(ways.map((w) => w.id), containsAll(['1001', '1002', '1003']));
      // Geometry survives the disk round trip.
      expect(ways.singleWhere((w) => w.id == '1001').points.last,
          const LatLng(52.5200, 13.4100));
    });

    test('encodeRoadFile emits a v3 file the store reads back', () {
      // Enough geometry that compression visibly wins on the blob.
      final points = [
        for (var i = 0; i < 200; i++) (52.5200 + i * 1e-4, 13.4050 + i * 1e-4),
      ];
      final key = roadBucketKeyFor(52.5200, 13.4050);
      final buckets = {
        key: [
          {
            'id': '1001',
            'class': 'residential',
            'name': 'Main Street',
            'pts': encodePolyline5(points),
          },
        ],
      };
      final bytes = encodeRoadFile(buckets);
      expect(bytes[8], roadFormatVersion);
      // The directory addresses a zlib stream smaller than the plain JSON
      // a v2 file would store for the same bucket.
      final dlen = bytes[9] |
          (bytes[10] << 8) |
          (bytes[11] << 16) |
          (bytes[12] << 24);
      final directory =
          jsonDecode(utf8.decode(bytes.sublist(13, 13 + dlen))) as Map;
      final entry = directory[key] as List;
      final blob =
          bytes.sublist(13 + dlen + entry[0] as int, 13 + dlen + (entry[1] as int));
      expect(blob.first, 0x78, reason: 'zlib CMF byte: 32 KiB window, deflate');
      final plain = utf8.encode(jsonEncode({'ways': buckets[key]}));
      expect(blob.length, lessThan(plain.length));
      // The store inflates it back to identical ways.
      final store = RoadStore.parse(bytes);
      final way = store.bucketByKey(key).single;
      expect(way.id, '1001');
      expect(way.name, 'Main Street');
      expect(way.highwayClass, 'residential');
      expect(way.points.length, 200);
      expect(way.points.first, const LatLng(52.5200, 13.4050));
      expect(way.points.last,
          const LatLng(52.5200 + 199 * 1e-4, 13.4050 + 199 * 1e-4));
      expect(store.bucketPayloadBytes(key), blob.length);
    });

    test('a v2 file (plain-JSON payloads) still opens', () {
      final blob = utf8.encode(
          '{"ways":[{"id":"1001","class":"residential","name":"Main Street",'
          '"pts":"_yp_IgdypA?g^"}]}');
      final directory =
          utf8.encode('{"${roadBucketKeyFor(52.5200, 13.4050)}": [0, ${blob.length}]}');
      final bytes = [..._header(roadFormatVersionPlainJson, directory), ...blob];
      final store = RoadStore.parse(bytes);
      final way = store.bucketAt(52.5200, 13.4070).single;
      expect(way.id, '1001');
      expect(way.points.last, const LatLng(52.5200, 13.4100));
    });

    test('the committed fixture is v2 and still opens', () {
      final bytes = fixture('test_roads.unvisited-roads');
      expect(bytes[8], roadFormatVersionPlainJson,
          reason: 'the fixture pins the pre-compression format, so the '
              'reader\'s v2 path stays covered');
      final store = RoadStore.parse(bytes);
      expect(store.bucketAt(52.5200, 13.4070).map((w) => w.id),
          containsAll(['1001', '1002', '1003']));
    });

    test('a 3x3 tile walk re-serves all nine buckets from cache', () {
      // The unvisited-roads overlay floor and bucketKeysNear both walk
      // nine z12 tiles; the LRU must hold all nine or every pass evicts
      // a sibling it re-reads on the next settle.
      final buckets = <String, List<Map<String, dynamic>>>{};
      for (var dx = -1; dx <= 1; dx++) {
        for (var dy = -1; dy <= 1; dy++) {
          final key = roadBucketKeyOffset(52.5200, 13.4050, dx, dy);
          buckets[key] = [
            {
              'id': '10${dx + 1}${dy + 1}',
              'class': 'residential',
              'name': 'Street ${dx}_$dy',
              'pts': encodePolyline5(
                  const [(52.5200, 13.4050), (52.5201, 13.4051)]),
            },
          ];
        }
      }
      final store = RoadStore.parse(encodeRoadFile(buckets));
      expect(store.bucketCount, 9);
      for (final key in store.bucketKeys) {
        store.bucketByKey(key);
      }
      expect(store.parsedBucketCount, 9);
      // The second full walk must hit the LRU, not re-parse.
      for (final key in store.bucketKeys) {
        store.bucketByKey(key);
      }
      expect(store.parsedBucketCount, 9);
    });

    test('rejects a wrong magic', () {
      final bytes = <int>[...utf8.encode('NOTAROADS'), 2, 0, 0, 0, 0];
      expect(() => RoadStore.parse(bytes),
          throwsA(isA<RoadFormatException>()));
    });

    test('rejects an unknown version', () {
      final bytes = <int>[...roadMagic, 99, 0, 0, 0, 0];
      expect(() => RoadStore.parse(bytes),
          throwsA(isA<RoadFormatException>()));
    });

    test('rejects a truncated file', () {
      // Directory claims 255 bytes, file has none.
      final bytes = <int>[...roadMagic, 2, 0xFF, 0, 0, 0];
      expect(() => RoadStore.parse(bytes),
          throwsA(isA<RoadFormatException>()));
    });

    test('rejects a corrupt directory', () {
      expect(() => RoadStore.parse(_roadFile('{not json')),
          throwsA(isA<RoadFormatException>()));
    });

    test('rejects a directory pointing past the end of the file', () {
      expect(
          () => RoadStore.parse(_roadFile('{"0_0": [0, 9999]}')),
          throwsA(isA<RoadFormatException>()));
    });

    test('rejects a corrupt bucket payload', () {
      // A valid directory whose bucket blob is not JSON.
      final directory = utf8.encode('{"0_0": [0, 9]}');
      final bytes = <int>[
        ...roadMagic,
        2,
        directory.length & 0xFF,
        (directory.length >> 8) & 0xFF,
        (directory.length >> 16) & 0xFF,
        (directory.length >> 24) & 0xFF,
        ...directory,
        ...utf8.encode('{not json'),
      ];
      final store = RoadStore.parse(bytes);
      expect(() => store.bucketByKey('0_0'),
          throwsA(isA<RoadFormatException>()));
    });

    test('rejects a corrupt v3 bucket payload', () {
      // A valid v3 directory whose bucket blob is not a zlib stream: the
      // inflate failure must surface as the store's own exception type.
      final blob = utf8.encode('{not zlib');
      final directory = utf8.encode('{"0_0": [0, ${blob.length}]}');
      final bytes = [..._header(roadFormatVersion, directory), ...blob];
      final store = RoadStore.parse(bytes);
      expect(() => store.bucketByKey('0_0'),
          throwsA(isA<RoadFormatException>()));
    });

    test('a bucket holding a way without geometry is rejected', () {
      final blob = utf8.encode('{"ways":[{"id":"1"}]}');
      final directory = utf8.encode('{"0_0": [0, ${blob.length}]}');
      final bytes = <int>[
        ...roadMagic,
        2,
        directory.length & 0xFF,
        (directory.length >> 8) & 0xFF,
        (directory.length >> 16) & 0xFF,
        (directory.length >> 24) & 0xFF,
        ...directory,
        ...blob,
      ];
      final store = RoadStore.parse(bytes);
      expect(() => store.bucketByKey('0_0'),
          throwsA(isA<RoadFormatException>()));
    });
  });
}

/// A road file whose directory is [directoryJson] and whose blobs are empty.
List<int> _roadFile(String directoryJson) {
  final directory = utf8.encode(directoryJson);
  return <int>[
    ...roadMagic,
    2,
    directory.length & 0xFF,
    (directory.length >> 8) & 0xFF,
    (directory.length >> 16) & 0xFF,
    (directory.length >> 24) & 0xFF,
    ...directory,
  ];
}

/// Header bytes (magic, [version], directory) for a hand-built road file
/// whose bucket blobs the caller appends.
List<int> _header(int version, List<int> directory) => <int>[
      ...roadMagic,
      version,
      directory.length & 0xFF,
      (directory.length >> 8) & 0xFF,
      (directory.length >> 16) & 0xFF,
      (directory.length >> 24) & 0xFF,
      ...directory,
    ];
