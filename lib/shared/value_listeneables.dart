import 'package:ymapper/core/mission_waypoint.dart';
import 'package:ymapper/presets/camera_preset.dart';
import 'package:ymapper/core/drone_mapping_engine.dart';
import 'package:ymapper/shared/yaw_mode.dart';
import 'package:dji_waypoint_engine/engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class ValueListenables extends ChangeNotifier {
  /// Altitude in meters, as it was entered
  ///
  /// Values entered in feet are usually not whole meters. They are kept to
  /// show the same value back, but missions only use whole meters.
  final _exactAltitude = ValueNotifier<double>(50);
  double get exactAltitude => _exactAltitude.value;
  set exactAltitude(double value) {
    _exactAltitude.value = value;
    notifyListeners();
  }

  /// Altitude in whole meters, used for calculations and exports
  int get altitude => exactAltitude.round();

  /// Ground offset in metres (e.g., rooftop height above ground), as it was entered
  ///
  /// Values entered in feet are usually not whole meters. They are kept to
  /// show the same value back, but missions only use whole meters.
  final _exactGroundOffset = ValueNotifier<double>(0);
  double get exactGroundOffset => _exactGroundOffset.value;
  set exactGroundOffset(double value) {
    _exactGroundOffset.value = value;
    notifyListeners();
  }

  /// Ground offset in whole meters, used for calculations and exports
  int get groundOffset => exactGroundOffset.round();

  /// Forward overlap in percentage
  final _forwardOverlap = ValueNotifier<int>(60);
  int get forwardOverlap => _forwardOverlap.value;
  set forwardOverlap(int value) {
    _forwardOverlap.value = value;
    notifyListeners();
  }

  /// Side overlap in percentage
  final _sideOverlap = ValueNotifier<int>(40);
  int get sideOverlap => _sideOverlap.value;
  set sideOverlap(int value) {
    _sideOverlap.value = value;
    notifyListeners();
  }

  final _rotation = ValueNotifier<int>(0);
  int get rotation => _rotation.value;
  set rotation(int value) {
    _rotation.value = value;
    notifyListeners();
  }

  /// Speed in m/s
  final _speed = ValueNotifier<double>(4.0);
  double get speed => _speed.value;
  set speed(double value) {
    _speed.value = value;
    notifyListeners();
  }

  final _cameraAngle = ValueNotifier<int>(-90);
  int get cameraAngle => _cameraAngle.value;
  set cameraAngle(int value) {
    _cameraAngle.value = value;
    notifyListeners();
  }

  /// How the drone's nose/yaw is controlled during the mission
  final _yawMode = ValueNotifier<YawMode>(YawMode.followDroneDirection);
  YawMode get yawMode => _yawMode.value;
  set yawMode(YawMode value) {
    _yawMode.value = value;
    notifyListeners();
  }

  /// Fixed compass heading in degrees (0-359), used when yawMode == customAngle
  final _customYawAngle = ValueNotifier<int>(0);
  int get customYawAngle => _customYawAngle.value;
  set customYawAngle(int value) {
    _customYawAngle.value = value;
    notifyListeners();
  }

  /// Mapping engine configured with the current settings
  DroneMappingEngine get mappingEngine => DroneMappingEngine(
        altitude: altitude.toDouble(),
        forwardOverlap: forwardOverlap / 100,
        sideOverlap: sideOverlap / 100,
        sensorWidth: sensorWidth,
        sensorHeight: sensorHeight,
        focalLength: focalLength,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        angle: rotation.toDouble(),
        groundOffset: groundOffset.toDouble(),
        runInDistance: lineRunIn,
        yaw: yawMode == YawMode.customAngle ? customYawAngle.toDouble() : null,
      );

  /// Sensor width in mm
  final _sensorWidth = ValueNotifier<double>(13.2);
  double get sensorWidth => _sensorWidth.value;
  set sensorWidth(double value) {
    _sensorWidth.value = value;
    notifyListeners();
  }

  /// Sensor height in mm
  final _sensorHeight = ValueNotifier<double>(8.8);
  double get sensorHeight => _sensorHeight.value;
  set sensorHeight(double value) {
    _sensorHeight.value = value;
    notifyListeners();
  }

  /// Focal length in mm
  final _focalLength = ValueNotifier<double>(8.8);
  double get focalLength => _focalLength.value;
  set focalLength(double value) {
    _focalLength.value = value;
    notifyListeners();
  }

  /// Image width in pixels
  final _imageWidth = ValueNotifier<int>(4000);
  int get imageWidth => _imageWidth.value;
  set imageWidth(int value) {
    _imageWidth.value = value;
    notifyListeners();
  }

  /// Image height in pixels
  final _imageHeight = ValueNotifier<int>(3000);
  int get imageHeight => _imageHeight.value;
  set imageHeight(int value) {
    _imageHeight.value = value;
    notifyListeners();
  }

  /// Delay at waypoint in seconds
  final _delayAtWaypoint = ValueNotifier<int>(0);
  int get delayAtWaypoint => _delayAtWaypoint.value;
  set delayAtWaypoint(int value) {
    _delayAtWaypoint.value = value;
    notifyListeners();
  }

  /// Straight run-in before each flight line in meters
  final _lineRunIn = ValueNotifier<double>(0);
  double get lineRunIn => _lineRunIn.value;
  set lineRunIn(double value) {
    _lineRunIn.value = value;
    notifyListeners();
  }

  /// Show point locations
  final _showPoints = ValueNotifier<bool>(false);
  bool get showPoints => _showPoints.value;
  set showPoints(bool value) {
    _showPoints.value = value;
    notifyListeners();
  }

  /// fill the generated flight grid with a crosshatch flight pattern
  final _fillGrid = ValueNotifier<bool>(false);
  bool get fillGrid => _fillGrid.value;
  set fillGrid(bool value) {
    _fillGrid.value = value;
    notifyListeners();
  }

  /// Create camera point locations
  final _createCameraPoints = ValueNotifier<bool>(false);
  bool get createCameraPoints => _createCameraPoints.value;
  set createCameraPoints(bool value) {
    _createCameraPoints.value = value;
    notifyListeners();
  }

  /// Whether Litchi keeps the altitude above the ground instead of above the
  /// takeoff point
  final _litchiTerrainFollow = ValueNotifier<bool>(false);
  bool get litchiTerrainFollow => _litchiTerrainFollow.value;
  set litchiTerrainFollow(bool value) {
    _litchiTerrainFollow.value = value;
    notifyListeners();
  }

  /// Whether DJI Fly exports set waypoint heights from the ground elevation
  final _djiTerrainFollow = ValueNotifier<bool>(false);
  bool get djiTerrainFollow => _djiTerrainFollow.value;
  set djiTerrainFollow(bool value) {
    _djiTerrainFollow.value = value;
    notifyListeners();
  }

  /// What to do when the mission is finished
  final _onFinished = ValueNotifier<FinishAction>(FinishAction.noAction);
  FinishAction get onFinished => _onFinished.value;
  set onFinished(FinishAction value) {
    _onFinished.value = value;
    notifyListeners();
  }

  /// What to do when the drone loses connection
  final _rcLostAction = ValueNotifier<RCLostAction>(RCLostAction.hover);
  RCLostAction get rcLostAction => _rcLostAction.value;
  set rcLostAction(RCLostAction value) {
    _rcLostAction.value = value;
    notifyListeners();
  }

  /// Polygon of the area to map
  final _polygon = ValueNotifier<List<LatLng>>([]);
  List<LatLng> get polygon => _polygon.value;
  set polygon(List<LatLng> value) {
    _polygon.value = value;
    notifyListeners();
  }

  /// User defined home point
  final _homePoint = ValueNotifier<LatLng?>(null);
  LatLng? get homePoint => _homePoint.value;
  set homePoint(LatLng? value) {
    _homePoint.value = value;
    notifyListeners();
  }

  /// Mission waypoints in flight order, including run-ins
  final _waypoints = ValueNotifier<List<MissionWaypoint>>([]);
  List<MissionWaypoint> get waypoints => _waypoints.value;
  set waypoints(List<MissionWaypoint> value) {
    _waypoints.value = value;
    notifyListeners();
  }

  /// Flight line
  final _flightLine = ValueNotifier<Polyline?>(null);
  Polyline? get flightLine => _flightLine.value;
  set flightLine(Polyline? value) {
    _flightLine.value = value;
    notifyListeners();
  }

  /// Takeoff line from home to first waypoint
  final _takeoffPath = ValueNotifier<Polyline?>(null);
  Polyline? get takeoffLine => _takeoffPath.value;
  set takeoffLine(Polyline? value) {
    _takeoffPath.value = value;
    notifyListeners();
  }

  /// Return line from last waypoint to home
  final _returnPath = ValueNotifier<Polyline?>(null);
  Polyline? get returnLine => _returnPath.value;
  set returnLine(Polyline? value) {
    _returnPath.value = value;
    notifyListeners();
  }

  final _selectedCameraPreset = ValueNotifier<CameraPreset?>(null);
  CameraPreset? get selectedCameraPreset => _selectedCameraPreset.value;
  set selectedCameraPreset(CameraPreset? value) {
    _selectedCameraPreset.value = value;
  }

  void notify() => notifyListeners();
}
