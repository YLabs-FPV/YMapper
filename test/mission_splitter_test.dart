import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ymapper/core/mission_splitter.dart';

/// Waypoints in a straight line, about 111 m apart
List<LatLng> line(int count) =>
    [for (var i = 0; i < count; i++) LatLng(i * 0.001, 0)];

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
        .split([const LatLng(0.001, 0), const LatLng(0.002, 0)]).single;
    expect(part.flightTime.inSeconds, closeTo(4 * 111.19 / 5 + 6, 1));
  });

  test('still finishes when the time limit is impossible', () {
    for (final share in [true, false]) {
      final parts = splitter(home: const LatLng(1, 1), shareBoundary: share)
          .split(line(9), maxFlightTime: const Duration(minutes: 1));
      expect(parts.last.waypoints.last, line(9).last);
      expect(parts.first.flightTime, greaterThan(const Duration(minutes: 1)));
    }
  });

  test('applies both limits', () {
    final parts = splitter().split(line(100),
        maxWaypoints: 10, maxFlightTime: const Duration(minutes: 60));
    expect(sizes(parts), everyElement(10));
  });
}
