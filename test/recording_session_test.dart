import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:unvisited/geo.dart' show haversineMeters;
import 'package:unvisited/import/track_importer.dart';
import 'package:unvisited/recording/position_source.dart';
import 'package:unvisited/recording/recording_session.dart';
import 'package:unvisited/recording/staging_gpx.dart';
import 'package:unvisited/storage/track_store.dart';

import 'helpers.dart';

/// Synthetic-stream tests for the recording engine (slice 1): filters,
/// segmenting, statistics and the GPX staging round-trip — including the
/// kill-mid-session salvage case. No emulator: fixes are fed by hand.

/// A fix stream the tests push through at will.
class FakeSource implements PositionSource {
  final controller = StreamController<PositionFix>();
  @override
  Stream<PositionFix> get stream => controller.stream;
}

void main() {
  final base = DateTime.utc(2026, 11, 13, 12);

  /// Walking north along the Greenwich meridian, ~11.1 m per 0.0001 deg
  /// of latitude (the re-import compares against TrackData's haversine).
  PositionFix fix(
    int second, {
    double lat = 52.5200,
    double lon = 13.4050,
    double? acc = 5,
    double? speed,
    double? heading,
    double? ele,
  }) =>
      PositionFix(
        lat: lat,
        lon: lon,
        time: base.add(Duration(seconds: second)),
        accuracy: acc,
        speed: speed,
        heading: heading,
        ele: ele,
      );

  RecordingSession newSession(String name) {
    final sink = MemoryStageSink();
    return RecordingSession(stage: GpxStageWriter(sink, name: name));
  }

  test('session moves through its state machine', () {
    final session = newSession('Test ride')..start(FakeSource());
    expect(session.state, RecordingState.recording);
    session.pause();
    expect(session.state, RecordingState.paused);
    session.resume();
    expect(session.state, RecordingState.recording);
    session.stop();
    expect(session.state, RecordingState.stopped);
    expect(() => session.pause(), throwsA(isA<StateError>()),
        reason: 'stop() must end the session for good');
  });

  test('after stop the stream subscription is cancelled: delivered fixes '
      'are no longer processed', () async {
    final source = FakeSource();
    var fixCallbacks = 0;
    final session = RecordingSession(
      stage: GpxStageWriter(MemoryStageSink(), name: 'Stop'),
      onFix: (_) => fixCallbacks++,
    )..start(source);
    source.controller.add(fix(0));
    source.controller.add(fix(1, lat: 52.5201));
    await pumpEventQueue();
    // fix(1) is 11.1 m from the staged fix(0): accepted and ticked, but
    // under the thinning threshold, so not staged.
    expect(session.pointCount, 1);
    expect(fixCallbacks, 2);

    await session.stop();
    // A fix delivered after the stop is neither processed nor announced —
    // the cancellation also ends the Android foreground service's stream.
    source.controller.add(fix(2, lat: 52.5202));
    await pumpEventQueue();
    expect(session.pointCount, 1);
    expect(fixCallbacks, 2);
    expect(session.distanceMeters, closeTo(11.1, 0.2),
        reason: 'the post-stop fix added no distance');
  });

  test('accuracy rejections drop the fix entirely', () {
    final session = newSession('Accuracy')..start(FakeSource());
    expect(session.processFix(fix(0)), FixDisposition.accepted);
    expect(session.processFix(fix(1, acc: 49.9)), FixDisposition.accepted);
    expect(
        session.processFix(fix(3, acc: 50.1)), FixDisposition.rejectedAccuracy);
    // Only fix(0) is staged: fix(1) is 11.1 m from it, under the
    // thinning threshold.
    expect(session.pointCount, 1);
    // A rejected fix must not advance the clock: had the session remembered
    // the bad fix's timestamp, this accurate one at t=2 (older than t=3,
    // newer than the last *accepted* fix at t=1) would be dropped as stale.
    expect(session.processFix(fix(2, lat: 52.5202)), FixDisposition.accepted);
    // 22.2 m from the staged fix(0): past the threshold, so staged.
    expect(session.pointCount, 2);
  });

  test('stale and out-of-order fixes are dropped', () {
    final session = newSession('Stale')..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(5));
    expect(session.processFix(fix(5)), FixDisposition.rejectedStale,
        reason: 'a duplicate timestamp is not a new fix');
    expect(session.processFix(fix(3)), FixDisposition.rejectedStale,
        reason: 'a rewind is not a new fix');
    expect(session.pointCount, 2);
  });

  test('a single speed spike is rejected as an outlier and not recorded', () {
    final session = newSession('Spike')..start(FakeSource());
    // Ride at ~22.2 m/s (0.0002 deg lat per 1 s fix) until the window fills,
    // so the MAD threshold (median ~22.2 m/s), not the 12 m/s floor, binds.
    var lat = 52.5200;
    for (var s = 0; s <= 9; s++) {
      expect(session.processFix(fix(s, lat: lat)), FixDisposition.accepted);
      lat += 0.0002;
    }
    final distanceBefore = session.distanceMeters;
    expect(session.peakSpeed, closeTo(22.2, 0.2),
        reason: 'the ride\'s own step speed is the record so far');
    // The outlier: a 0.0036 deg jump (~40 m) in 1 s = ~40 m/s, far beyond
    // the window's median + 3·1.4826·MAD (~22.2 m/s).
    expect(session.processFix(fix(10, lat: lat + 0.0036)),
        FixDisposition.rejectedSpeed);
    expect(session.pointCount, 10, reason: 'the outlier is not staged');
    expect(session.distanceMeters, distanceBefore,
        reason: 'the outlier adds no distance');
    expect(session.peakSpeed, closeTo(22.2, 0.2),
        reason: 'a rejected outlier is no record either');
    // The window is not polluted by the rejected speed: the next normal
    // fix is still accepted.
    expect(session.processFix(fix(11, lat: lat + 0.00003)),
        FixDisposition.accepted);
  });

  test('the absolute cap rejects a teleport even with an empty window', () {
    final session = newSession('Teleport')..start(FakeSource());
    session.processFix(fix(0));
    // ~5.5 km in 1 s, way past maxSpeedMps (45 m/s), window still empty.
    expect(session.processFix(fix(1, lat: 52.57)), FixDisposition.rejectedSpeed);
    expect(session.pointCount, 1);
  });

  test('the threshold floor keeps a standstill start from eating real '
      'movement', () {
    final session = newSession('Standstill')..start(FakeSource());
    // Ten stationary fixes fill the window with zeros (median = MAD = 0).
    for (var s = 0; s <= 9; s++) {
      session.processFix(fix(s, lat: 52.5200));
    }
    // 11.1 m in 1 s = 11.1 m/s: above the zero window's median+MAD, but
    // below the 12 m/s floor, so a real start is accepted.
    expect(session.processFix(fix(10, lat: 52.5201)), FixDisposition.accepted);
    // Staged: fix(0), then the max-age cadence while stationary (fix(5),
    // fix(10) — 5 s apart), regardless of displacement.
    expect(session.pointCount, 3);
  });

  test('jitter between close fixes accumulates as real distance', () {
    final session = newSession('Jitter')..start(FakeSource());
    // 0.0001 deg of latitude ~ 11.1 m in 1 s steps, i.e. ~11.1 m/s — the
    // fused haversine fallback, exercised with fix.speed absent.
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201));
    session.processFix(fix(2, lat: 52.5202, acc: 4));
    // Thinning stages fix(0) and fix(2) (22.2 m apart); fix(1) is a
    // sub-threshold intermediate. Distance still sums every raw fix.
    expect(session.pointCount, 2);
    expect(session.distanceMeters, closeTo(22.2, 0.2));
    expect(session.elapsed, const Duration(seconds: 2));
    expect(session.currentSpeed, closeTo(11.1, 0.2),
        reason: 'fused fallback: displacement over time');
    expect(session.movingTime, const Duration(seconds: 2));
  });

  test('fix.speed is preferred when reported and sane', () {
    final session = newSession('Speed')..start(FakeSource());
    // 5.5 m in 1 s would be 5.5 m/s by displacement, but the fix says 0.4;
    // the fused value keeps the fix's own report when it is sane.
    session.processFix(fix(0, speed: 0.4));
    session.processFix(fix(1, lat: 52.52005, speed: 0.4));
    expect(session.currentSpeed, 0.4);
    // Below the moving threshold -> time does not count as moving.
    expect(session.movingTime, Duration.zero);
    expect(session.distanceMeters, closeTo(5.5, 0.2),
        reason: 'distance itself stays the haversine sum');
  });

  test('the peak speed tracks the highest fused reading and holds it', () {
    final session = newSession('Peak')..start(FakeSource());
    expect(session.peakSpeed, isNull, reason: 'nothing measured yet');
    session.processFix(fix(0, speed: 2));
    expect(session.peakSpeed, isNull,
        reason: 'a first fix bridges nothing, so it measures no speed');
    session.processFix(fix(1, lat: 52.52005, speed: 6.5));
    expect(session.peakSpeed, 6.5);
    session.processFix(fix(2, lat: 52.5201, speed: 2.5));
    expect(session.currentSpeed, 2.5);
    expect(session.peakSpeed, 6.5, reason: 'the record only ever moves up');
  });

  test('the peak ignores the fix bridging a pause or a fix loss', () {
    final session = newSession('Breaks')..start(FakeSource());
    session.processFix(fix(0, speed: 2));
    session.processFix(fix(1, lat: 52.52005, speed: 2));
    expect(session.peakSpeed, 2);

    // A pause: the fix after the resume bridges parked time, so its speed
    // measures unrecorded time and is no record.
    session.pause();
    session.resume();
    session.processFix(fix(30, lat: 52.5201, speed: 30));
    expect(session.peakSpeed, 2,
        reason: 'the resume bridge spans a pause');
    // The next continuous fix is measured again.
    session.processFix(fix(31, lat: 52.52015, speed: 3));
    expect(session.peakSpeed, 3);

    // A lost-fix gap (> segmentGap) breaks the segment the same way, with
    // no explicit pause.
    session.processFix(fix(70, lat: 52.5202, speed: 30));
    expect(session.peakSpeed, 3, reason: 'the gap bridge spans unrecorded time');
    session.processFix(fix(71, lat: 52.52025, speed: 4));
    expect(session.peakSpeed, 4);
  });

  test('a fused speed beyond the engine cap never becomes a record', () {
    final session = newSession('Sensor spike')..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.52005, speed: 2));
    expect(session.peakSpeed, 2);
    // 60 m/s (216 km/h) of *reported* speed over a sane displacement: the
    // outlier filter judges implied speed, so only the cap holds here.
    session.processFix(fix(2, lat: 52.5201, speed: 60));
    expect(session.peakSpeed, 2);
  });

  test('a pause spans no timer: elapsed and moving time freeze and resume', () {
    final session = newSession('Lunch stop')..start(FakeSource());
    // One second of riding (moving speed).
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201));
    expect(session.elapsed, const Duration(seconds: 1));
    expect(session.movingTime, const Duration(seconds: 1));

    session.pause();
    // No timer machinery to stop: nothing is accepted, nothing accrues —
    // the dashboard's readout must not tick while parked.
    expect(session.elapsed, const Duration(seconds: 1));
    session.processFix(fix(900)); // a paused fix: silently ignored

    session.resume();
    // The resumed fix's gap spans the pause: it contributed no run time
    // (the pause ticks nowhere); only the second after it counts.
    session.processFix(fix(901, lat: 52.5202));
    session.processFix(fix(902, lat: 52.5203));
    expect(session.elapsed, const Duration(seconds: 2),
        reason: 'the parked 900 s tick nowhere');
    expect(session.movingTime, const Duration(seconds: 2));
  });

  test('the timer freeze survives a second pause/resume', () {
    final session = newSession('Errands')..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201));
    session.pause();
    session.resume();
    // The resumed fix bridges the pause: dead time, only the next
    // second accrues.
    session.processFix(fix(600, lat: 52.5202));
    session.processFix(fix(601, lat: 52.5203));
    expect(session.elapsed, const Duration(seconds: 2));
    session.pause();
    session.resume();
    session.processFix(fix(1200, lat: 52.5204));
    session.processFix(fix(1201, lat: 52.5205));
    expect(session.elapsed, const Duration(seconds: 3));
  });

  test('a short pause also ticks nowhere: the 30 s segment gap hides it '
      'from the old guard, not from the timer', () {
    // The bug this fixes: a pause shorter than the segment gap fell
    // under the old `gap <= segmentGap` guard and its seconds leaked
    // into elapsed and moving time.
    final session = newSession('Coffee stop')..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201));
    expect(session.elapsed, const Duration(seconds: 1));
    session.pause();
    session.resume();
    // The resumed fix bridges a 5 s parked stretch: dead time, only the
    // second after it accrues.
    session.processFix(fix(6, lat: 52.5202));
    session.processFix(fix(7, lat: 52.5203));
    expect(session.elapsed, const Duration(seconds: 2),
        reason: 'the parked 5 s tick nowhere, despite staying under the '
            'segment gap');
    expect(session.movingTime, const Duration(seconds: 2));

    // A short pause mid-ride still excludes exactly the parked stretch.
    session.pause();
    session.resume();
    session.processFix(fix(12, lat: 52.5204));
    session.processFix(fix(13, lat: 52.5205));
    expect(session.elapsed, const Duration(seconds: 3),
        reason: 'each parked stretch of 5 s ticks nowhere');
    expect(session.movingTime, const Duration(seconds: 3));
  });

  test('fix loss and pause read the same to the timer', () {
    // A fix-loss gap also crosses a segment break: the dashboard's timer
    // counts only the recorded time, not the drop-out.
    final session = newSession('Tunnel')..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201));
    session.processFix(fix(400, lat: 52.5202));
    session.processFix(fix(401, lat: 52.5203));
    expect(session.elapsed, const Duration(seconds: 2));
    expect(session.movingTime, const Duration(seconds: 2));
  });

  test('the live trace mirrors the staged segments', () {
    final session = newSession('Trace')..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201));
    // The live trace carries staged points only: fix(1) is 11.1 m from
    // the staged fix(0), under the thinning threshold.
    expect(session.liveSegments.length, 1);
    expect(session.liveSegments.single.length, 1);
    // Per-point timestamps mirror the segments one to one (age fade).
    expect(session.liveSegmentTimes.single, [fix(0).time]);

    // A pause opens a fresh segment, like the staged <trkseg>.
    session.pause();
    session.resume();
    session.processFix(fix(60, lat: 52.5202));
    session.processFix(fix(61, lat: 52.5203));
    expect(session.liveSegments.length, 2,
        reason: 'the resumed fix starts a new segment');

    // A fix-loss gap splits it too.
    session.processFix(fix(400, lat: 52.5204));
    expect(session.liveSegments.length, 3);
    expect(session.liveSegments.last.single.latitude, closeTo(52.5204, 1e-9));

    // Paused fixes add nothing. Staged total: fix(0) and fix(1) (the
    // pause flush stages the pending raw fix); fix(60) (segment start)
    // and fix(61) (flushed by the fix-loss break); fix(400) (segment
    // start).
    session.pause();
    session.processFix(fix(500, lat: 52.5299));
    expect(session.liveSegments.fold(0, (n, s) => n + s.length), 5);

    // The getter hands out copies: mutating it does not corrupt the engine.
    session.liveSegments.first.clear();
    expect(session.liveSegments.first.length, 2);
  });

  test('pause/resume breaks the track into two segments', () async {
    final sink = MemoryStageSink();
    final session = RecordingSession(
      stage: GpxStageWriter(sink, name: 'Test ride'),
    )..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201));
    session.pause();
    expect(sink.buffer.toString(), contains('</trkseg>'),
        reason: 'pause closes the segment');
    final distanceAtPause = session.distanceMeters;
    // Fixes while paused: silently ignored, not rejected.
    session.processFix(fix(30));
    expect(session.pointCount, 2, reason: 'paused fixes record nothing');
    session.resume();
    // The resumed point joins the pre-pause last point (a pause is only a
    // segment break, as GPX consumers expect).
    session.processFix(fix(31, lat: 52.5202));
    session.processFix(fix(32, lat: 52.5203));
    expect(session.distanceMeters, closeTo(distanceAtPause + 22.2, 0.5));
    await session.stop();
    final gpx = sink.buffer.toString();
    expect('<trkseg>'.allMatches(gpx).length, 2);
    expect('</trkseg>'.allMatches(gpx).length, 2,
        reason: 'stop finalizes the open one');
  });

  test('course is the fix heading when the device reports one', () {
    final session = newSession('Compass')..start(FakeSource());
    expect(session.currentCourse, isNull,
        reason: 'no heading-bearing fix has been accepted yet');
    expect(session.currentHeading, isNull);
    session.processFix(fix(0, heading: 170));
    expect(session.currentCourse, 170,
        reason: 'one heading-bearing fix is enough');
    expect(session.currentHeading, 170,
        reason: 'a fix that carries a heading sets both getters to it');
    // A subsequent fix without a heading falls back to the bearing.
    session.processFix(fix(1, lat: 52.5201, heading: null));
    expect(session.currentCourse, closeTo(0, 0.5),
        reason: 'bearing fallback: north along the meridian');
    expect(session.currentHeading, isNull,
        reason: 'a heading-less fix leaves currentHeading null');
  });

  test('a standstill fix reports no heading and holds the course', () {
    // Android reports bearing 0.0 (not null) at standstill; feeding that
    // into the course dragged the course-up camera's circular heading
    // mean toward north on every stop (field report 2026-11-19).
    final session = newSession('Standstill')..start(FakeSource());
    session.processFix(fix(0, heading: 170, speed: 1.2));
    expect(session.currentCourse, 170);
    expect(session.currentHeading, 170);
    // The stop: speed under the moving threshold, "heading" 0 (and a
    // GPS-jitter heading that would also be noise at a standstill).
    session.processFix(fix(1, heading: 0, speed: 0.1));
    expect(session.currentCourse, 170,
        reason: 'a standstill fix never updates the course');
    expect(session.currentHeading, isNull,
        reason: "a standstill heading is Android's unknown sentinel");
    // Movement resumes with a new heading: watched again.
    session.processFix(fix(2, lat: 52.5201, heading: 170, speed: 1.2));
    expect(session.currentCourse, 170);
    expect(session.currentHeading, 170);
  });

  test('a standstill first fix leaves the course unset', () {
    final session = newSession('Standstill start')..start(FakeSource());
    // The session opens at a standstill: the sentinel must not read as
    // a due-north course on fix one.
    expect(session.processFix(fix(0, heading: 0, speed: 0.0)),
        FixDisposition.accepted);
    expect(session.currentCourse, isNull);
    expect(session.currentHeading, isNull);
    // A speed-less source measures its speed from displacement: a
    // moving fix's heading is trusted without any sensor speed.
    expect(
      session.processFix(fix(1, lat: 52.5201, heading: 45)),
      FixDisposition.accepted,
    );
    expect(session.currentCourse, 45);
    expect(session.currentHeading, 45);
  });

  test('course falls back to the bearing between fixes', () {
    final session = newSession('Bearing')..start(FakeSource());
    // The very first fix carries no heading: nothing is measured.
    expect(session.processFix(fix(0)), FixDisposition.accepted);
    expect(session.currentCourse, isNull);
    expect(session.currentHeading, isNull);
    // East along a parallel: the displacement's initial bearing.
    session.processFix(fix(1, lon: 13.405173));
    expect(session.currentCourse, closeTo(90, 0.5),
        reason: 'fused fallback: bearing between the fixes');
    expect(session.currentHeading, isNull,
        reason: 'currentHeading stays null; only currentCourse bridges');
  });

  test('a fix-loss gap closes the segment automatically', () async {
    final sink = MemoryStageSink();
    final session = RecordingSession(
      stage: GpxStageWriter(sink, name: 'Gap ride'),
      segmentGap: const Duration(seconds: 30),
    )..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1));
    session.processFix(fix(100, lat: 52.5201)); // 99 s gap
    await session.stop();
    final gpx = sink.buffer.toString();
    expect('<trkseg>'.allMatches(gpx).length, 2,
        reason: 'the gap broke the two fixes into a second segment');
    expect('</trkseg>'.allMatches(gpx).length, 2);
    expect(session.distanceMeters, closeTo(11.1, 0.2),
        reason: 'distance does not bridge the gap');
  });

  test('a full session finalizes valid GPX that re-imports', () async {
    final sink = MemoryStageSink();
    final session = RecordingSession(
      stage: GpxStageWriter(sink, name: 'Morning ride'),
    )..start(FakeSource());
    session.processFix(fix(0, ele: 42.5));
    // 22.2 m from fix(0): past the thinning threshold, so staged.
    session.processFix(fix(1, lat: 52.5202, ele: 43.0));
    await session.stop();

    final gpx = sink.buffer.toString();
    expect(gpx, startsWith('<?xml'));
    expect(gpx, contains('creator="unvisited"'));
    // Schema order: ele before time inside a point.
    final point = RegExp(r'<trkpt.*?</trkpt>', dotAll: true).firstMatch(gpx)!;
    expect(point.group(0)!.indexOf('<ele>'),
        lessThan(point.group(0)!.indexOf('<time>')));
    expect(gpx, endsWith('</gpx>\n'));
    expect(sink.closed, isTrue);
    expect(sink.flushes, greaterThan(0));
    expect(session.pointCount, 2);
    expect(session.elapsed, const Duration(seconds: 1));

    // The unified pipeline reads back exactly what was recorded.
    final data = TrackImporter().import(gpx.codeUnits, filename: 'staged.gpx');
    expect(data.format, 'GPX');
    expect(data.points, hasLength(2));
    expect(data.points.first.ele, closeTo(42.5, 0.01));
    expect(data.distanceMeters, closeTo(session.distanceMeters, 0.1));
  });

  test('kill between writes: salvage repairs the file and it re-imports', () {
    final sink = MemoryStageSink();
    final session = RecordingSession(
      stage: GpxStageWriter(sink, name: 'Killed ride'),
    )..start(FakeSource());
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5201, ele: 43.0));
    session.processFix(fix(2, lat: 52.5202, ele: 43.9));
    // The process dies after the last flushed point: complete points, an
    // open segment, none of the closing tags.
    final killed = sink.buffer
        .toString()
        .substring(0, sink.buffer.length - 1); // byte-level mid-newline cut

    final salvaged = salvageGpx(killed);
    expect(salvaged, isNotNull);
    final data =
        TrackImporter().import(salvaged!.codeUnits, filename: 'salvage.gpx');
    expect(data.format, 'GPX');
    // Thinning staged fix(0) and fix(2) (22.2 m apart); fix(1) was a
    // sub-threshold intermediate. The salvaged file re-imports like any
    // GPX, thinned output included.
    expect(data.points, hasLength(2));
    expect(data.distanceMeters, closeTo(session.distanceMeters, 0.1));
  });

  test('kill mid-point: the half-written point is cut away', () {
    final sink = MemoryStageSink();
    final session = RecordingSession(
      stage: GpxStageWriter(sink, name: 'Killed ride'),
    )..start(FakeSource());
    // 22.2 m steps: every fix clears the thinning threshold, so the
    // staged file has all three points and the cut lands mid-fix(2).
    session.processFix(fix(0));
    session.processFix(fix(1, lat: 52.5202, ele: 43.0));
    session.processFix(fix(2, lat: 52.5204, ele: 43.9));
    final text = sink.buffer.toString();
    // A real flush can cut the file midway through the next point's
    // markup: a point whose attributes were cut halfway through.
    final midPointCut = '${text.substring(0, text.lastIndexOf("</trkpt>"))}'
        '<trkpt lat="52.5206" lon="13.40';
    final salvaged = salvageGpx(midPointCut);
    expect(salvaged, isNotNull);
    final data =
        TrackImporter().import(salvaged!.codeUnits, filename: 'salvage.gpx');
    expect(data.points, hasLength(2),
        reason: 'the half-written point is cut, the flushed ones stay');
    expect(data.points.last.ele, closeTo(43.0, 0.01));
  });

  test('a kill before the first flushed point leaves nothing to salvage',
      () {
    expect(
        salvageGpx('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<gpx version="1.1" creator="unvisited"><trk><trkseg>'),
        isNull);
  });

  test('empty session (no fix ever accepted) finalizes nothing', () async {
    final sink = MemoryStageSink();
    final session =
        RecordingSession(stage: GpxStageWriter(sink, name: 'Bare'));
    session.start(FakeSource());
    await session.stop();
    expect(sink.buffer.toString(), isEmpty,
        reason: 'a session with no fix writes no file at all');
    expect(session.elapsed, Duration.zero);
  });

  group('distance thinning', () {
    // ~4.4 m/s north: 0.00004 deg lat per 1 s fix.
    double rideLat(int second) => 52.5200 + second * 0.00004;

    test('a steady ride stages a fraction of the raw fixes at unchanged '
        'distance', () async {
      final sink = MemoryStageSink();
      final session = RecordingSession(
        stage: GpxStageWriter(sink, name: 'Ride'),
      )..start(FakeSource());
      const n = 60;
      for (var s = 0; s < n; s++) {
        expect(session.processFix(fix(s, lat: rideLat(s))),
            FixDisposition.accepted);
      }
      await session.stop();

      // 4.4 m steps: the 12 m threshold stages every ~3rd fix.
      expect(session.pointCount, lessThan(n ~/ 2),
          reason: 'thinning cuts the raw 1 Hz stream to a fraction');
      expect(session.pointCount, greaterThan(n ~/ 5));
      // Distance is computed from every raw fix either way — identical
      // to the unthinned sum (0.00004 deg ≈ 4.448 m per step).
      expect(session.distanceMeters, closeTo((n - 1) * 4.448, 1.0));
      // The file carries exactly the staged points.
      final data = TrackImporter()
          .import(sink.buffer.toString().codeUnits, filename: 'ride.gpx');
      expect(data.points, hasLength(session.pointCount));
    });

    test('stationary stretches record on the max-age cadence', () async {
      final session = newSession('Parked')..start(FakeSource());
      for (var s = 0; s <= 11; s++) {
        session.processFix(fix(s)); // same spot, 1 s apart
      }
      // fix(0), then the 5 s max-age cadence: fix(5), fix(10).
      expect(session.pointCount, 3);
      expect(session.distanceMeters, 0.0);
    });

    test('a fix-loss break stages the pending last raw fix: segments end '
        'exactly where the raw data ends', () async {
      final sink = MemoryStageSink();
      final session = RecordingSession(
        stage: GpxStageWriter(sink, name: 'Tunnel'),
      )..start(FakeSource());
      session.processFix(fix(0));
      session.processFix(fix(1, lat: 52.5201)); // 11.1 m: unstaged
      session.processFix(fix(100, lat: 52.5202)); // fix loss: new segment
      await session.stop();

      final gpx = sink.buffer.toString();
      expect('<trkseg>'.allMatches(gpx).length, 2);
      // The first segment ends at fix(1) — the last raw fix before the
      // break — not at the last staged one; the jump across the gap is
      // not folded into a point.
      final seg1 = RegExp(r'<trkseg>.*?</trkseg>', dotAll: true).firstMatch(gpx)!;
      expect(seg1.group(0), contains('2026-11-13T12:00:00.000Z'));
      expect(seg1.group(0), contains('2026-11-13T12:00:01.000Z'));
      expect(session.liveSegments.first, hasLength(2));
      expect(session.liveSegments.last.single.latitude, closeTo(52.5202, 1e-9));
    });

    test('fast ride: staged points never gap past the fog corridor '
        '(2 x 15 m unlock radius)', () {
      final session = newSession('Fast')..start(FakeSource());
      // ~15.5 m/s south-north (0.00014 deg lat per 1 s): a fixed-time
      // thinning at 4 s would jump 62 m and split the corridor; the
      // distance rule stages every fix (15.5 m >= 12 m) and the spatial
      // step stays bounded by threshold + one sensor step.
      const stepDeg = 0.00014;
      for (var s = 0; s < 30; s++) {
        expect(session.processFix(fix(s, lat: 52.5200 + s * stepDeg)),
            FixDisposition.accepted);
      }
      expect(session.pointCount, 30,
          reason: 'every fix clears the distance threshold at this speed');
      final pts = session.liveSegments.single;
      for (var i = 0; i < pts.length - 1; i++) {
        final d = haversineMeters(pts[i].latitude, pts[i].longitude,
            pts[i + 1].latitude, pts[i + 1].longitude);
        expect(d, lessThan(30.0),
            reason: 'corridor continuity: staged steps must overlap the '
                '15 m unlock circles');
      }
    });
  });

  group('renameGpxTrack (stop with name)', () {
    String stagedGpx(String trackName) {
      final sink = MemoryStageSink();
      final writer = GpxStageWriter(sink, name: trackName);
      writer.appendPoint(
          lat: 52.5200, lon: 13.4050, time: DateTime.utc(2026, 11, 14, 9));
      writer.finalize();
      return sink.buffer.toString();
    }

    test('the renamed file re-imports under the new name, points intact', () {
      final renamed = renameGpxTrack(stagedGpx('Rena'), 'Morning ride');
      final data = TrackImporter().import(renamed.codeUnits);
      expect(data.name, 'Morning ride');
      expect(data.points, hasLength(1));
    });

    test('escapes XML special characters in the new name', () {
      final renamed = renameGpxTrack(
          stagedGpx('Rena'), 'Ride & <test> "quoted"');
      expect(renamed,
          contains('<name>Ride &amp; &lt;test&gt; "quoted"</name>'));
    });

    test('a GPX without a name element passes through unchanged', () {
      final bare = stagedGpx('Rena').replaceFirst('<name>Rena</name>', '');
      expect(renameGpxTrack(bare, 'Morning ride'), bare);
    });

    test('the first name element only (the header trk name)', () {
      final gpx = stagedGpx('Rena');
      final renamed = renameGpxTrack(gpx, 'Morning ride');
      expect(renamed, isNot(contains('Rena')));
    });
  });


  test('the checked-in writer fixture re-imports (writer to reader)', () {
    // The fixture is produced by the stage writer itself
    // (tool/make_fixtures.dart): an app-shaped recording must satisfy the
    // unified pipeline's reader for as long as the writer exists.
    final data = TrackImporter().import(
      fixture('recorded_ride.gpx'),
      filename: 'recorded_ride.gpx',
    );
    expect(data.format, 'GPX');
    expect(data.name, 'Evening walk');
    expect(data.points, hasLength(5));
    // The catalog track's distance spans all 4 steps joined — unlike the
    // recording engine, which does not count distance across a trkseg
    // break (the pause), the importer joins the segments (4 × 11.1 m).
    expect(data.distanceMeters, closeTo(44.5, 0.3));
    expect(data.points.first.ele, closeTo(42.0, 0.01));
    expect(data.points.first.time, DateTime.parse('2024-05-01T18:00:00Z'));
    expect(data.points.last.ele, closeTo(44.5, 0.01));
  });

  test('the staged file lands under the requested path and re-imports',
      () async {
    // Real file variant of the writer, the way slice 2 wires it: the path
    // is the app root's recording/<timestamp>.gpx in production.
    final dir = Directory.systemTemp.createTempSync('unvisited-rec');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}1721000000.gpx');
    final sink = _FileSink(file);
    final session = RecordingSession(
      stage: GpxStageWriter(sink, name: 'File ride'),
    )..start(FakeSource());
    session.processFix(fix(0, ele: 42));
    // 22.2 m from fix(0): past the thinning threshold, so staged.
    session.processFix(fix(1, lat: 52.5202));
    await session.stop();
    await sink.done;

    final bytes = file.readAsBytesSync();
    expect(bytes, isNotEmpty);
    final store = TrackStore(dir);
    final result = store.importBytes(bytes, filename: 'staged.gpx');
    expect(result.imported, isTrue, reason: 'outcome was ${result.outcome}');
    final stored = store.tracks.single;
    expect(stored.name, 'File ride',
        reason: 'recorder names survive the round-trip');
    expect(result.data!.points, hasLength(2));
  });
}

/// A [StageSink] over a real file. `dart:io` writes are buffered; the
/// flush and close futures are kept and awaited through [done] — in tests
/// by reading the file afterwards — because an un-awaited flush binds the
/// IOSink and a close arriving while it is bound throws.
class _FileSink implements StageSink {
  _FileSink(File file) : _iosink = file.openWrite();

  final IOSink _iosink;
  final List<Future<void>> _pending = [];

  @override
  void write(String s) {
    _iosink.write(s);
  }

  @override
  Future<void> flush() {
    final f = _iosink.flush();
    _pending.add(f);
    return f;
  }

  @override
  Future<void> close() {
    final f = _iosink.close();
    _pending.add(f);
    return f;
  }

  Future<void> get done => Future.wait(_pending);
}
