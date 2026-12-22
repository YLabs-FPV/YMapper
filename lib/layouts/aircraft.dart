import 'package:ymapper/shared/aircraft_settings.dart';
import 'package:dji_waypoint_engine/engine.dart';
import 'package:ymapper/components/text_field.dart';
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
      altitude: listenables.altitude,
      groundOffset: listenables.groundOffset,
      speed: listenables.speed,
      forwardOverlap: listenables.forwardOverlap,
      sideOverlap: listenables.sideOverlap,
      rotation: listenables.rotation,
      delay: listenables.delayAtWaypoint,
      lineRunIn: listenables.lineRunIn,
      cameraAngle: listenables.cameraAngle,
      yawMode: listenables.yawMode,
      customYawAngle: listenables.customYawAngle,
      finishAction: listenables.onFinished,
      rcLostAction: listenables.rcLostAction,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ValueListenables>(builder: (context, listenables, child) {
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
                    CustomTextField(
                        labelText: "Altitude (m)",
                        min: listenables.groundOffset < 10
                            ? 10
                            : listenables.groundOffset + 1,
                        max: 500,
                        onChanged: (m) {
                          listenables.altitude = m.round();
                          _updateSettings(listenables);
                        },
                        defaultValue: listenables.altitude),
                    CustomTextField(
                        labelText: "Ground offset (m)",
                        min: 0,
                        max: listenables.altitude - 1,
                        onChanged: (m) {
                          listenables.groundOffset = m.round();
                          _updateSettings(listenables);
                        },
                        defaultValue: listenables.groundOffset),
                    CustomTextField(
                        labelText: "Speed (m/s)",
                        min: 0.1,
                        max: 9,
                        defaultValue: listenables.speed,
                        onChanged: (speed) {
                          listenables.speed = speed;
                          _updateSettings(listenables);
                        },
                        decimals: 1),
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
                labelText: "Line run-in (m)",
                helperText: listenables.lineRunIn > 0
                    ? "The drone will fly up to ${listenables.lineRunIn} m outside the area. Check for obstacles and airspace limits"
                    : "Fly straight before each line so the turn is finished before the first photo",
                min: 0,
                max: 100,
                defaultValue: listenables.lineRunIn,
                onChanged: (meters) {
                  listenables.lineRunIn = meters.round();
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
