import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ymapper/core/terrain/terrain_follow.dart';
import 'package:ymapper/shared/units.dart';

/// What to check before flying a mission which follows the terrain
class TerrainNote extends StatelessWidget {
  const TerrainNote(this.mission, {super.key});

  final TerrainMission mission;

  @override
  Widget build(BuildContext context) {
    final system = context.watch<UnitsManager?>()?.system;
    String format(int meters) =>
        system?.formatDistance(meters.toDouble()) ?? "$meters m";

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            "Terrain follow: waypoints are ${format(mission.minHeight)} to ${format(mission.maxHeight)} relative to takeoff, with ${mission.addedPoints} points added to follow the ground."),
        const SizedBox(height: 8),
        Text(
            "The highest ground under the survey lines is ${format(mission.highestGround)} relative to takeoff. The flights to and from the area are not checked, so set your return-to-home altitude well above it."),
        const SizedBox(height: 8),
        const Text(
            "Elevation data can be wrong by several meters and may miss trees and buildings."),
        TextButton(
            onPressed: () => launchUrl(Uri.parse(
                "https://github.com/tilezen/joerd/blob/master/docs/attribution.md")),
            child: const Text("Elevation data: Terrain Tiles attribution")),
      ],
    );
  }
}
