import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ymapper/core/mission_splitter.dart';
import 'package:ymapper/core/mission_waypoint.dart';

/// Waypoints in a straight line, about 111 m apart
List<MissionWaypoint> line(int count, {Set<int> runIns = const {}}) => [
      for (var i = 0; i < count; i++)
        MissionWaypoint(LatLng(i * 0.001, 0), isRunIn: runIns.contains(i))
    ];

MissionSplitter splitter(
        {LatLng? home, int delay = 0, bool shareBoundary = false}) =>
    MissionSplitter(
        homePoint: home,
        speed: 5,
        delayAtWaypoint: delay,
        shareBoundaryWaypoint: shareBoundary);

List<int> sizes(List<MissionPart> parts) =>
    [for (final part in parts) part.waypoints.length];

void main() {
  test('does not split without limits', () {
    final parts = splitter().split(line(500));
    expect(sizes(parts), [500]);
  });

  test('returns nothing without waypoints', () {
    expect(splitter().split([], maxWaypoints: 10), isEmpty);
  });

  test('splits by waypoints, keeping all of them in order', () {
    final waypoints = line(500);
    final parts = splitter().split(waypoints, maxWaypoints: 200);
    expect(sizes(parts), [200, 200, 100]);
    expect([for (final part in parts) ...part.waypoints], waypoints);
  });

  test('does not split when exactly at the waypoint limit', () {
    expect(sizes(splitter().split(line(200), maxWaypoints: 200)), [200]);
    expect(
        sizes(splitter(shareBoundary: true).split(line(200), maxWaypoints: 200)),
        [200]);
  });

  test('does not leave a single waypoint in the last part', () {
    final waypoints = line(201);
    final parts = splitter().split(waypoints, maxWaypoints: 200);
    expect(sizes(parts), [199, 2]);
    expect([for (final part in parts) ...part.waypoints], waypoints);
  });

  test('shares the boundary waypoint so that no line is skipped', () {
    final parts =
        splitter(shareBoundary: true).split(line(10), maxWaypoints: 4);
    expect(sizes(parts), [4, 4, 4]);
    for (var i = 1; i < parts.length; i++) {
      expect(parts[i].waypoints.first, parts[i - 1].waypoints.last);
    }
  });

  test('splits by flight time, including delays and home trips', () {
    const limit = Duration(minutes: 10);
    final waypoints = line(50);
    final parts = splitter(home: const LatLng(0, 0.001), delay: 2)
        .split(waypoints, maxFlightTime: limit);
    expect(parts.length, greaterThan(1));
    expect([for (final part in parts) ...part.waypoints], waypoints);

    // The later parts are too far away to stay within the limit
    expect(parts.first.flightTime, lessThanOrEqualTo(limit));
    expect(parts.first.waypoints.length,
        greaterThan(parts.last.waypoints.length));
  });

  test('estimates the flight time', () {
    // 0.001 degrees = 111.19 m: home > first > second > home at 5 m/s
    final part = splitter(home: const LatLng(0, 0), delay: 3)
        .split(line(3).sublist(1)).single;
    expect(part.flightTime.inSeconds, closeTo(4 * 111.19 / 5 + 6, 1));
  });

  test('still finishes when the time limit is impossible', () {
    for (final share in [true, false]) {
      final parts = splitter(home: const LatLng(1, 1), shareBoundary: share)
          .split(line(9), maxFlightTime: const Duration(minutes: 1));
      expect(parts.last.waypoints.last.position, line(9).last.position);
      expect(parts.first.flightTime, greaterThan(const Duration(minutes: 1)));
    }
  });

  test('keeps run-ins in the same part as their line', () {
    // Would otherwise be split right after the run-in at index 9
    final waypoints = line(20, runIns: {0, 9});
    final parts = splitter().split(waypoints, maxWaypoints: 10);
    expect(sizes(parts), [9, 9, 2]);
    expect(parts[1].waypoints.first.isRunIn, isTrue);
    expect([for (final part in parts) ...part.waypoints], waypoints);
  });

  test('borrows a waypoint together with its run-in', () {
    final waypoints = line(11, runIns: {0, 8});
    final parts = splitter().split(waypoints, maxWaypoints: 10);
    expect(sizes(parts), [8, 3]);
    expect(parts.last.waypoints.first.isRunIn, isTrue);
  });

  test('never ends a part with a run-in when limited by time', () {
    final waypoints = line(40, runIns: {for (var i = 0; i < 40; i += 4) i});
    for (final home in [null, const LatLng(0, 0.001), const LatLng(1, 1)]) {
      for (var seconds = 10; seconds < 600; seconds += 7) {
        final parts = splitter(home: home, delay: 2)
            .split(waypoints, maxFlightTime: Duration(seconds: seconds));
        expect([for (final part in parts) ...part.waypoints], waypoints);
        expect(parts.any((part) => part.waypoints.last.isRunIn), isFalse);
      }
    }
  });

  test('does not count delays at run-ins', () {
    Duration time(Set<int> runIns) =>
        splitter(delay: 3).split(line(4, runIns: runIns)).single.flightTime;
    expect(time({}) - time({0}), const Duration(seconds: 3));
  });

  test('applies both limits', () {
    final parts = splitter().split(line(100),
        maxWaypoints: 10, maxFlightTime: const Duration(minutes: 60));
    expect(sizes(parts), everyElement(10));
  });
}
