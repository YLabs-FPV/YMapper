import 'package:ymapper/core/drone_mapping_engine.dart';
import 'package:ymapper/shared/units.dart';
import 'package:ymapper/shared/value_listeneables.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class Info extends StatefulWidget {
  const Info({super.key});

  @override
  State<Info> createState() => _InfoState();
}

class _InfoState extends State<Info> {
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(child:
        Consumer2<ValueListenables, UnitsManager>(
            builder: (context, listenables, units, child) {
      var totalDistance = 0.0;
      var area = 0.0;
      var recommendedShutterSpeed = "0";
      var photoTimeInterval = 0.0;
      // Run-ins have no photo and no delay
      var runInCount = listenables.waypoints.where((w) => w.isRunIn).length;
      var pointCount = listenables.waypoints.length - runInCount;

      if (listenables.polygon.length > 2) {
        var mainDistance = DroneMappingEngine.calculateTotalDistance(
            listenables.flightLine?.points ?? []);
        var takeoffDistance = DroneMappingEngine.calculateTotalDistance(
            listenables.takeoffLine?.points ?? []);
        var returnDistance = DroneMappingEngine.calculateTotalDistance(
            listenables.returnLine?.points ?? []);
        totalDistance = mainDistance + takeoffDistance + returnDistance;
        area = DroneMappingEngine.calculateArea(listenables.polygon);
        recommendedShutterSpeed =
            DroneMappingEngine.calculateRecommendedShutterSpeed(
          altitude: listenables.altitude - listenables.groundOffset,
          sensorWidth: listenables.sensorWidth,
          focalLength: listenables.focalLength,
          imageWidth: listenables.imageWidth,
          droneSpeed: listenables.speed,
        );
        photoTimeInterval = listenables.mappingEngine.photoTimeInterval(
          droneSpeed: listenables.speed,
          fillGrid: listenables.fillGrid,
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
              title: const Text("Create Photo Points"),
              value: listenables.createCameraPoints,
              onChanged: (value) {
                setState(() {
                  listenables.createCameraPoints = value;
                });
              }),
          SwitchListTile(
              title: Text((listenables.createCameraPoints)
                  ? "Show Photo Points"
                  : "Show Waypoints"),
              value: listenables.showPoints,
              onChanged: (value) {
                setState(() {
                  listenables.showPoints = value;
                });
              }),
          SwitchListTile(
              title: const Text("Fill Grid"),
              value: listenables.fillGrid,
              onChanged: (value) {
                setState(() {
                  listenables.fillGrid = value;
                });
              }),
          Card(
              child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (listenables.createCameraPoints)
                Text(
                    "Number of photos: $pointCount${runInCount > 0 ? " (+ $runInCount run-in waypoints)" : ""}",
                    style: const TextStyle(fontSize: 16))
              else
                Text(
                    "Number of waypoints: $pointCount",
                    style: const TextStyle(fontSize: 16)),
              const Divider(),
              Text(
                  "Flight distance: ${units.system.formatDistance(totalDistance)}",
                  style: const TextStyle(fontSize: 16)),
              const Divider(),
              Text("Area: ${units.system.formatArea(area)}",
                  style: const TextStyle(fontSize: 16)),
              const Divider(),
              Text(
                  "Estimated flight time: ${(((totalDistance / listenables.speed) + (pointCount * listenables.delayAtWaypoint)) / 60).round()} minutes",
                  style: const TextStyle(fontSize: 16)),
              const Divider(),
              Text(
                  "Recommended shutter speed: $recommendedShutterSpeed or faster",
                  style: const TextStyle(fontSize: 16)),
              const Divider(),
              Text(
                  "Forward Overlap time interval: ${photoTimeInterval.toStringAsFixed(1)} seconds",
                  style: const TextStyle(fontSize: 16)),
            ]),
          ))
        ],
      );
    }));
  }
}
