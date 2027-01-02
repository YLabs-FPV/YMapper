import 'package:latlong2/latlong.dart';

class MissionWaypoint {
  final LatLng position;

  /// Whether this point only lines the drone up with the next flight line.
  /// No photo is taken and no delay applies here.
  final bool isRunIn;

  /// Whether this point was only added to follow the ground. The drone flies
  /// through it without taking a photo or stopping.
  final bool isTerrainPoint;

  /// Meters above the takeoff point, or null to use the mission altitude
  final int? height;

  const MissionWaypoint(this.position,
      {this.isRunIn = false, this.isTerrainPoint = false, this.height});

  /// Whether the drone takes its photo and waits here
  bool get isStop => !isRunIn && !isTerrainPoint;
}
