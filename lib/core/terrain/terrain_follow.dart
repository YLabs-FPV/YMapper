import 'dart:math';

import 'package:latlong2/latlong.dart';
import 'package:ymapper/core/mission_waypoint.dart';
import 'package:ymapper/core/terrain/elevation_source.dart';

class TerrainMission {
  /// The mission waypoints with their heights, and the points added between
  /// them to follow the ground
  final List<MissionWaypoint> waypoints;

  /// Highest ground under the mission in meters, relative to the takeoff point
  final int highestGround;

  const TerrainMission(
      {required this.waypoints, required this.highestGround});

  int get addedPoints => waypoints.where((w) => w.isTerrainPoint).length;
  int get minHeight => waypoints.map((w) => w.height!).reduce(min);
  int get maxHeight => waypoints.map((w) => w.height!).reduce(max);
}

/// Distance in meters between the places where the ground is checked
const _sampleSpacing = 10.0;

/// How far in meters a straight leg may stray from the wanted altitude before a
/// point is added
const _tolerance = 3.0;

/// Sets the height of every waypoint, so the drone stays [altitude] meters
/// above the ground. Heights are relative to the [takeoff] point.
///
/// The drone flies straight from one waypoint to the next, so points are added
/// where the ground in between rises or falls too much.
Future<TerrainMission> followTerrain({
  required List<MissionWaypoint> waypoints,
  required LatLng takeoff,
  required int altitude,
  required ElevationSource source,
}) async {
  const distance = Distance();

  // Positions along each leg, with both of its ends
  final legs = <List<LatLng>>[
    for (var i = 0; i < waypoints.length - 1; i++)
      _sample(
          waypoints[i].position,
          waypoints[i + 1].position,
          max(
              1,
              (distance.as(LengthUnit.Meter, waypoints[i].position,
                          waypoints[i + 1].position) /
                      _sampleSpacing)
                  .ceil())),
  ];

  final positions = [
    takeoff,
    if (waypoints.length == 1) waypoints.single.position,
    for (final leg in legs) ...leg
  ];
  final elevations = await source.elevations(positions);
  final takeoffElevation = elevations.first;

  // The data has the depth of the sea floor, but the drone has to stay above
  // the water. Takeoff points below sea level are left as they are.
  final ground = [
    for (final elevation in elevations.skip(1))
      (takeoffElevation >= 0 ? max(0.0, elevation) : elevation) -
          takeoffElevation
  ];

  final result = <MissionWaypoint>[];
  var offset = 0;

  MissionWaypoint at(MissionWaypoint waypoint, double groundHeight) =>
      MissionWaypoint(waypoint.position,
          isRunIn: waypoint.isRunIn,
          height: (altitude + groundHeight).round());

  if (waypoints.length == 1) result.add(at(waypoints.single, ground.single));

  for (var i = 0; i < legs.length; i++) {
    final leg = legs[i];
    final legGround = ground.sublist(offset, offset + leg.length);
    offset += leg.length;

    if (i == 0) result.add(at(waypoints.first, legGround.first));

    for (final index in _pointsToKeep(legGround, 0, leg.length - 1)) {
      result.add(MissionWaypoint(leg[index],
          // Keeps a run-in together with its line when the mission is split
          isRunIn: waypoints[i].isRunIn,
          isTerrainPoint: true,
          height: (altitude + legGround[index]).round()));
    }

    result.add(at(waypoints[i + 1], legGround.last));
  }

  return TerrainMission(
      waypoints: result,
      highestGround: ground.isEmpty ? 0 : ground.reduce(max).round());
}

/// [count] equal steps from [from] to [to], including both
List<LatLng> _sample(LatLng from, LatLng to, int count) => [
      for (var i = 0; i <= count; i++)
        LatLng(from.latitude + (to.latitude - from.latitude) * i / count,
            from.longitude + (to.longitude - from.longitude) * i / count)
    ];

/// Indexes between [start] and [end] which are needed, so that straight lines
/// through them stay within the tolerance of the ground
List<int> _pointsToKeep(List<double> ground, int start, int end) {
  var worst = start;
  var worstError = _tolerance;
  for (var i = start + 1; i < end; i++) {
    final straight = ground[start] +
        (ground[end] - ground[start]) * (i - start) / (end - start);
    final error = (ground[i] - straight).abs();
    if (error > worstError) {
      worst = i;
      worstError = error;
    }
  }
  if (worst == start) return const [];
  return [
    ..._pointsToKeep(ground, start, worst),
    worst,
    ..._pointsToKeep(ground, worst, end)
  ];
}
