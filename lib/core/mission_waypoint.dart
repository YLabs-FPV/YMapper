import 'package:latlong2/latlong.dart';

class MissionWaypoint {
  final LatLng position;

  /// Whether this point only lines the drone up with the next flight line.
  /// No photo is taken and no delay applies here.
  final bool isRunIn;

  const MissionWaypoint(this.position, {this.isRunIn = false});
}
