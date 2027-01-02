import 'package:latlong2/latlong.dart';
import 'package:ymapper/core/drone_mapping_engine.dart';
import 'package:ymapper/core/mission_waypoint.dart';

/// A section of a mission which is flown as a separate flight
class MissionPart {
  final List<MissionWaypoint> waypoints;

  /// Estimated time, including the trips from and to the home point
  final Duration flightTime;

  const MissionPart({required this.waypoints, required this.flightTime});
}

/// Splits a mission into consecutive parts that can be flown one by one
class MissionSplitter {
  /// A mission needs at least a start and an end
  static const minWaypoints = 2;

  final LatLng? homePoint;

  /// Speed in m/s
  final double speed;

  /// Delay at each waypoint in seconds, except for run-ins
  final int delayAtWaypoint;

  /// Start each part at the last waypoint of the previous one.
  ///
  /// Necessary when the waypoints are only the ends of the survey lines,
  /// otherwise the line between two parts would never be flown.
  final bool shareBoundaryWaypoint;

  const MissionSplitter({
    required this.homePoint,
    required this.speed,
    required this.delayAtWaypoint,
    required this.shareBoundaryWaypoint,
  });

  /// Fills each part up to the given limits, a `null` limit is ignored.
  /// A run-in is kept in the same part as the line it leads to.
  ///
  /// [maxFlightTime] can be exceeded if even the shortest possible part takes
  /// longer, for example when the area is too far from the home point.
  List<MissionPart> split(List<MissionWaypoint> waypoints,
      {int? maxWaypoints, Duration? maxFlightTime}) {
    assert(maxWaypoints == null || maxWaypoints >= minWaypoints);
    if (waypoints.isEmpty) return [];

    final maxSeconds = maxFlightTime == null
        ? double.infinity
        : maxFlightTime.inMilliseconds / 1000;

    // Start (inclusive) and end (exclusive) indexes of each part
    final ranges = <(int, int)>[];
    var start = 0;
    while (true) {
      var end = start + 1;
      var seconds = _tripSeconds(homePoint, waypoints[start].position) +
          _delaySeconds(waypoints[start]);

      while (end < waypoints.length) {
        final count = end - start;
        if (maxWaypoints != null && count >= maxWaypoints) break;

        final next = seconds +
            _tripSeconds(
                waypoints[end - 1].position, waypoints[end].position) +
            _delaySeconds(waypoints[end]);
        final total = next + _tripSeconds(waypoints[end].position, homePoint);
        // The shortest part can't end with a run-in, as it's moved below
        final canEnd = count > minWaypoints ||
            (count == minWaypoints && !waypoints[end - 1].isRunIn);
        if (canEnd && total > maxSeconds) break;

        seconds = next;
        end++;
      }

      // Move a run-in at the end to the next part, where its line is
      while (end < waypoints.length &&
          end - start > minWaypoints &&
          waypoints[end - 1].isRunIn) {
        end--;
      }

      ranges.add((start, end));
      if (end >= waypoints.length) break;
      start = shareBoundaryWaypoint ? end - 1 : end;
    }

    // Avoid finishing with a single waypoint, borrow one from the previous part
    if (ranges.length > 1) {
      final (lastStart, lastEnd) = ranges.last;
      final (previousStart, previousEnd) = ranges[ranges.length - 2];
      // Together with its run-in, if the borrowed waypoint has one
      var borrowed = 1;
      while (lastStart > borrowed &&
          waypoints[lastStart - borrowed - 1].isRunIn) {
        borrowed++;
      }
      if (lastEnd - lastStart < minWaypoints &&
          previousEnd - previousStart - borrowed >= minWaypoints) {
        ranges[ranges.length - 2] = (previousStart, previousEnd - borrowed);
        ranges.last = (lastStart - borrowed, lastEnd);
      }
    }

    return [
      for (final (start, end) in ranges) _part(waypoints.sublist(start, end))
    ];
  }

  MissionPart _part(List<MissionWaypoint> waypoints) {
    final positions = [for (final w in waypoints) w.position];
    final seconds = _tripSeconds(homePoint, positions.first) +
        DroneMappingEngine.calculateTotalDistance(positions) / speed +
        waypoints.fold(0, (sum, w) => sum + _delaySeconds(w)) +
        _tripSeconds(positions.last, homePoint);
    return MissionPart(
        waypoints: waypoints,
        flightTime: Duration(milliseconds: (seconds * 1000).round()));
  }

  int _delaySeconds(MissionWaypoint waypoint) =>
      waypoint.isStop ? delayAtWaypoint : 0;

  double _tripSeconds(LatLng? from, LatLng? to) => from == null || to == null
      ? 0
      : DroneMappingEngine.calculateTotalDistance([from, to]) / speed;
}
