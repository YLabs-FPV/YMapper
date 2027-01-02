import 'dart:convert';

import 'package:ymapper/main.dart';
import 'package:ymapper/shared/yaw_mode.dart';
import 'package:dji_waypoint_engine/engine.dart';

class AircraftSettings {
  /// Altitude and ground offset in meters, as they were entered
  double altitude;
  double groundOffset;
  double speed;
  int forwardOverlap;
  int sideOverlap;
  int rotation;
  int delay;

  /// Line run-in in meters
  double lineRunIn;
  int cameraAngle;
  YawMode yawMode;
  int customYawAngle;
  bool litchiTerrainFollow;
  bool djiTerrainFollow;
  FinishAction finishAction;
  RCLostAction rcLostAction;

  AircraftSettings({
    required this.altitude,
    required this.groundOffset,
    required this.speed,
    required this.forwardOverlap,
    required this.sideOverlap,
    required this.rotation,
    required this.delay,
    required this.lineRunIn,
    required this.cameraAngle,
    required this.yawMode,
    required this.customYawAngle,
    required this.litchiTerrainFollow,
    required this.djiTerrainFollow,
    required this.finishAction,
    required this.rcLostAction,
  });

  Map<String, dynamic> toJson() {
    return {
      // Older versions can only read whole meters
      'altitude': altitude.round(),
      'groundOffset': groundOffset.round(),
      'exactAltitude': altitude,
      'exactGroundOffset': groundOffset,
      'speed': speed,
      'forwardOverlap': forwardOverlap,
      'sideOverlap': sideOverlap,
      'rotation': rotation,
      'delay': delay,
      'lineRunIn': lineRunIn,
      'cameraAngle': cameraAngle,
      'yawMode': yawMode.name,
      'customYawAngle': customYawAngle,
      'litchiTerrainFollow': litchiTerrainFollow,
      'djiTerrainFollow': djiTerrainFollow,
      'finishAction': finishAction.name,
      'rcLostAction': rcLostAction.name,
    };
  }

  factory AircraftSettings.fromJson(Map<String, dynamic> json) {
    return AircraftSettings(
      altitude: ((json['exactAltitude'] ?? json['altitude'] ?? 50) as num).toDouble(),
      groundOffset: ((json['exactGroundOffset'] ?? json['groundOffset'] ?? 0) as num)
          .toDouble(),
      speed: json['speed'] ?? 4.0,
      forwardOverlap: json['forwardOverlap'] ?? 60,
      sideOverlap: json['sideOverlap'] ?? 40,
      rotation: json['rotation'] ?? 0,
      delay: json['delay'] ?? 0,
      lineRunIn: ((json['lineRunIn'] ?? 0) as num).toDouble(),
      cameraAngle: json['cameraAngle'] ?? -90,
      yawMode: YawMode.values.firstWhere(
          (e) => e.name == json['yawMode'],
          orElse: () => YawMode.followDroneDirection),
      customYawAngle: json['customYawAngle'] ?? 0,
      litchiTerrainFollow: json['litchiTerrainFollow'] ?? false,
      djiTerrainFollow: json['djiTerrainFollow'] ?? false,
      finishAction: FinishAction.values.firstWhere(
          (e) => e.name == json['finishAction'],
          orElse: () => FinishAction.noAction),
      rcLostAction: RCLostAction.values.firstWhere(
          (e) => e.name == json['rcLostAction'],
          orElse: () => RCLostAction.hover),
    );
  }

  static final _defaultSettings = AircraftSettings(
    altitude: 50,
    groundOffset: 0,
    speed: 5,
    forwardOverlap: 60,
    sideOverlap: 40,
    rotation: 0,
    delay: 0,
    lineRunIn: 0,
    cameraAngle: -90,
    yawMode: YawMode.followDroneDirection,
    customYawAngle: 0,
    litchiTerrainFollow: false,
    djiTerrainFollow: false,
    finishAction: FinishAction.noAction,
    rcLostAction: RCLostAction.hover,
  );

  static AircraftSettings getAircraftSettings() {
    return AircraftSettings.fromJson(jsonDecode(
        prefs.getString("aircraftSettings") ??
            jsonEncode(_defaultSettings.toJson())));
  }

  static void saveAircraftSettings(AircraftSettings settings) {
    prefs.setString("aircraftSettings", jsonEncode(settings.toJson()));
  }
}
