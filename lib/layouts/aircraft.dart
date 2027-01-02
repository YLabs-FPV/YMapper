import 'dart:math' as math;

import 'package:ymapper/shared/aircraft_settings.dart';
import 'package:dji_waypoint_engine/engine.dart';
import 'package:ymapper/components/text_field.dart';
import 'package:ymapper/shared/units.dart';
import 'package:ymapper/shared/value_listeneables.dart';
import 'package:ymapper/shared/yaw_mode.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class AircraftBar extends StatefulWidget {
  const AircraftBar({super.key});

  @override
  State<AircraftBar> createState() => _AircraftBarState();
}

class _AircraftBarState extends State<AircraftBar> {
  void _updateSettings(ValueListenables listenables) {
    AircraftSettings.saveAircraftSettings(AircraftSettings(
      altitude: listenables.exactAltitude,
      groundOffset: listenables.exactGroundOffset,
      speed: listenables.speed,
      forwardOverlap: listenables.forwardOverlap,
      sideOverlap: listenables.sideOverlap,
      rotation: listenables.rotation,
      delay: listenables.delayAtWaypoint,
      lineRunIn: listenables.lineRunIn,
      cameraAngle: listenables.cameraAngle,
      yawMode: listenables.yawMode,
      customYawAngle: listenables.customYawAngle,
      litchiTerrainFollow: listenables.litchiTerrainFollow,
      djiTerrainFollow: listenables.djiTerrainFollow,
      finishAction: listenables.onFinished,
      rcLostAction: listenables.rcLostAction,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<ValueListenables, UnitsManager>(
        builder: (context, listenables, units, child) {
      final system = units.system;
      final speedUnit = units.speedUnit;

      final minAltitude = ceilTo(
          system.fromMeters(math.max(10, listenables.exactGroundOffset + 1)),
          0);
      final maxAltitude = floorTo(system.fromMeters(500), 0);
      final maxGroundOffset =
          floorTo(system.fromMeters(listenables.exactAltitude - 1), 0);

      return SingleChildScrollView(
        child: Column(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // The keys reset the fields when their unit changes
                    CustomTextField(
                        key: ValueKey(("altitude", system)),
                        labelText: "Altitude (${system.symbol})",
                        min: math.min(minAltitude, maxAltitude),
                        max: maxAltitude,
                        onChanged: (value) {
                          listenables.exactAltitude = system.toMeters(value);
                          _updateSettings(listenables);
                        },
                        defaultValue: roundTo(
                            system.fromMeters(listenables.exactAltitude), 0)),
                    CustomTextField(
                        key: ValueKey(("groundOffset", system)),
                        labelText: "Ground offset (${system.symbol})",
                        min: 0,
                        // The altitude can be too low while it's being typed
                        max: math.max(0, maxGroundOffset),
                        onChanged: (value) {
                          listenables.exactGroundOffset =
                              system.toMeters(value);
                          _updateSettings(listenables);
                        },
                        defaultValue: roundTo(
                            system.fromMeters(listenables.exactGroundOffset),
                            0)),
                    CustomTextField(
                        key: ValueKey(("speed", speedUnit)),
                        labelText: "Speed (${speedUnit.symbol})",
                        min: ceilTo(speedUnit.fromMetersPerSecond(0.1), 1),
                        max: floorTo(speedUnit.fromMetersPerSecond(9), 1),
                        defaultValue: roundTo(
                            speedUnit.fromMetersPerSecond(listenables.speed),
                            1),
                        onChanged: (value) {
                          listenables.speed =
                              speedUnit.toMetersPerSecond(value);
                          _updateSettings(listenables);
                        },
                        decimals: 1),
                    SwitchListTile(
                      title: const Text("Terrain follow for DJI Fly (experimental)"),
                      subtitle: Text(listenables.djiTerrainFollow
                          ? "Altitude is above the ground, using approximate elevation data. Put the home point exactly where you will take off. This is not obstacle avoidance"
                          : "Keep the altitude above the ground instead of the takeoff point"),
                      value: listenables.djiTerrainFollow,
                      onChanged: (value) {
                        listenables.djiTerrainFollow = value;
                        _updateSettings(listenables);
                      },
                    ),
                    SwitchListTile(
                      title: const Text("Terrain follow (needs Litchi Fly)"),
                      subtitle: Text(listenables.litchiTerrainFollow
                          ? "Altitude is above the ground at each waypoint, not in between. Turn on photo points for more of them, and check the mission in Litchi before flying"
                          : "Keep the altitude above the ground instead of the takeoff point"),
                      value: listenables.litchiTerrainFollow,
                      onChanged: (value) {
                        listenables.litchiTerrainFollow = value;
                        _updateSettings(listenables);
                      },
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomTextField(
                      labelText: "Overlap (%)",
                      min: 1,
                      max: 90,
                      defaultValue: listenables.forwardOverlap,
                      onChanged: (percent) {
                        listenables.forwardOverlap = percent.round();
                        _updateSettings(listenables);
                      },
                    ),
                    CustomTextField(
                      labelText: "Sidelap (%)",
                      min: 1,
                      max: 90,
                      defaultValue: listenables.sideOverlap,
                      onChanged: (percent) {
                        listenables.sideOverlap = percent.round();
                        _updateSettings(listenables);
                      },
                    ),
                    Container(
                      decoration: BoxDecoration(
                        border:
                            Border.all(color: Theme.of(context).dividerColor),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      margin: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      padding: EdgeInsets.all(8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text("Rotation (°)"),
                              Text("${listenables.rotation}°"),
                            ],
                          ),
                          Slider(
                            value: listenables.rotation.toDouble(),
                            min: -180,
                            max: 180,
                            divisions: 360,
                            label:
                                '${listenables.rotation.toStringAsFixed(0)}°',
                            onChanged: (value) {
                              setState(() {
                                listenables.rotation = value.round();
                                _updateSettings(listenables);
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    CustomTextField(
                      labelText: "Camera angle (deg)",
                      min: -90,
                      max: 0,
                      defaultValue: listenables.cameraAngle,
                      onChanged: (degrees) {
                        listenables.cameraAngle = degrees.round();
                        _updateSettings(listenables);
                      },
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    const Align(
                      child: Text(
                        "Drone Yaw:",
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(spacing: 5.0, runSpacing: 5.0, children: [
                      ChoiceChip(
                          label: const Text('Follow Drone Direction'),
                          selected: listenables.yawMode ==
                              YawMode.followDroneDirection,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.yawMode =
                                  YawMode.followDroneDirection;
                            });
                            _updateSettings(listenables);
                          }),
                      ChoiceChip(
                          label: const Text('Custom Angle'),
                          selected: listenables.yawMode == YawMode.customAngle,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.yawMode = YawMode.customAngle;
                            });
                            _updateSettings(listenables);
                          }),
                    ]),
                    if (listenables.yawMode == YawMode.customAngle) ...[
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                              color: Theme.of(context).dividerColor),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                const Text("Heading (°)"),
                                Text("${listenables.customYawAngle}°"),
                              ],
                            ),
                            Slider(
                              value: listenables.customYawAngle.toDouble(),
                              min: 0,
                              max: 359,
                              divisions: 359,
                              label:
                                  '${listenables.customYawAngle.toStringAsFixed(0)}°',
                              onChanged: (value) {
                                setState(() {
                                  listenables.customYawAngle = value.round();
                                  _updateSettings(listenables);
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Card(
              child: CustomTextField(
                labelText: "Delay at Waypoint (sec)",
                min: 0,
                max: 10,
                defaultValue: listenables.delayAtWaypoint,
                onChanged: (delaySeconds) {
                  listenables.delayAtWaypoint = delaySeconds.round();
                  _updateSettings(listenables);
                },
              ),
            ),
            Card(
              child: CustomTextField(
                key: ValueKey(("lineRunIn", system)),
                labelText: "Line run-in (${system.symbol})",
                helperText: listenables.lineRunIn > 0
                    ? "The drone will fly up to ${system.formatDistance(listenables.lineRunIn)} outside the area. Check for obstacles and airspace limits"
                    : "Fly straight before each line so the turn is finished before the first photo",
                min: 0,
                max: floorTo(system.fromMeters(100), 0),
                defaultValue:
                    roundTo(system.fromMeters(listenables.lineRunIn), 0),
                onChanged: (value) {
                  listenables.lineRunIn = system.toMeters(value);
                  _updateSettings(listenables);
                },
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    const Align(
                      child: Text(
                        "On Finished:",
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(spacing: 5.0, runSpacing: 5.0, children: [
                      ChoiceChip(
                          label: const Text('Hover'),
                          selected:
                              listenables.onFinished == FinishAction.noAction,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.onFinished = FinishAction.noAction;
                            });
                            _updateSettings(listenables);
                          }),
                      ChoiceChip(
                          label: const Text('RTH'),
                          selected:
                              listenables.onFinished == FinishAction.goHome,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.onFinished = FinishAction.goHome;
                            });
                            _updateSettings(listenables);
                          }),
                      ChoiceChip(
                          label: const Text('Land'),
                          selected:
                              listenables.onFinished == FinishAction.autoLand,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.onFinished = FinishAction.autoLand;
                            });
                            _updateSettings(listenables);
                          }),
                      ChoiceChip(
                          label: const Text('Go to first waypoint'),
                          selected: listenables.onFinished ==
                              FinishAction.gotoFirstWaypoint,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.onFinished =
                                  FinishAction.gotoFirstWaypoint;
                            });
                            _updateSettings(listenables);
                          })
                    ]),
                    const Divider(),
                    const SizedBox(height: 10),
                    const Align(
                      child: Text(
                        "On Signal Loss:",
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(spacing: 5.0, runSpacing: 5.0, children: [
                      ChoiceChip(
                          label: const Text('Hover'),
                          selected:
                              listenables.rcLostAction == RCLostAction.hover,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.rcLostAction = RCLostAction.hover;
                            });
                            _updateSettings(listenables);
                          }),
                      ChoiceChip(
                          label: const Text('RTH'),
                          selected:
                              listenables.rcLostAction == RCLostAction.goBack,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.rcLostAction = RCLostAction.goBack;
                            });
                            _updateSettings(listenables);
                          }),
                      ChoiceChip(
                          label: const Text('Land'),
                          selected:
                              listenables.rcLostAction == RCLostAction.landing,
                          onSelected: (bool selected) {
                            setState(() {
                              listenables.rcLostAction = RCLostAction.landing;
                            });
                            _updateSettings(listenables);
                          }),
                    ]),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}
