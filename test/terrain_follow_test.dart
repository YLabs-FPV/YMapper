import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ymapper/core/mission_splitter.dart';
import 'package:ymapper/core/mission_waypoint.dart';
import 'package:ymapper/core/terrain/elevation_source.dart';
import 'package:ymapper/core/terrain/terrain_follow.dart';

class FakeElevation implements ElevationSource {
  FakeElevation(this.elevation);

  final double Function(LatLng) elevation;

  @override
  Future<List<double>> elevations(List<LatLng> positions) async =>
      positions.map(elevation).toList();
}

// About 445 m apart
const start = LatLng(0, 0);
const end = LatLng(0, 0.004);

Future<TerrainMission> follow(double Function(LatLng) elevation,
        {List<MissionWaypoint> waypoints = const [
          MissionWaypoint(start),
          MissionWaypoint(end)
        ]}) =>
    followTerrain(
        waypoints: waypoints,
        takeoff: start,
        altitude: 50,
        source: FakeElevation(elevation));

void main() {
  test("keeps the altitude on flat ground without adding points", () async {
    final mission = await follow((_) => 300);
    expect(mission.waypoints.map((w) => w.height), [50, 50]);
    expect(mission.addedPoints, 0);
  });

  test("adds no points on an even slope", () async {
    final mission = await follow((p) => 100 + p.longitude * 10000);
    expect(mission.waypoints.map((w) => w.height), [50, 90]);
  });

  test("climbs over a ridge between two waypoints", () async {
    // 60 m high in the middle of the leg
    double ridge(LatLng p) => 100 + 60 - (p.longitude - 0.002).abs() * 30000;
    final mission = await follow(ridge);

    expect(mission.addedPoints, greaterThan(0));
    expect(mission.maxHeight, closeTo(110, 2));
    expect(mission.highestGround, closeTo(60, 2));

    // Every straight leg keeps the wanted clearance
    final takeoff = ridge(start);
    for (var i = 0; i < mission.waypoints.length - 1; i++) {
      final a = mission.waypoints[i];
      final b = mission.waypoints[i + 1];
      for (var t = 0.0; t <= 1; t += 0.05) {
        final longitude = a.position.longitude +
            (b.position.longitude - a.position.longitude) * t;
        final height = a.height! + (b.height! - a.height!) * t;
        final clearance =
            height - (ridge(LatLng(0, longitude)) - takeoff);
        expect(clearance, greaterThan(46));
      }
    }
  });

  test("stays above the sea, not the sea floor", () async {
    final mission =
        await follow((p) => p.longitude > 0.001 ? -200 : 0);
    expect(mission.minHeight, 50);
  });

  test("keeps run-ins in the same part as their line", () async {
    final mission = await follow((p) => (p.longitude * 20000 % 30),
        waypoints: const [
          MissionWaypoint(start),
          MissionWaypoint(LatLng(0, 0.001), isRunIn: true),
          MissionWaypoint(end)
        ]);
    const splitter = MissionSplitter(
        homePoint: start,
        speed: 5,
        delayAtWaypoint: 2,
        shareBoundaryWaypoint: false);

    for (var limit = 10; limit < mission.waypoints.length; limit++) {
      final parts = splitter.split(mission.waypoints, maxWaypoints: limit);
      expect(parts.expand((p) => p.waypoints), mission.waypoints);
    }
  });

  testWidgets("decodes Terrarium tiles", (tester) async {
    await tester.runAsync(() async {
      // Every pixel is 32768 + 1234.5 m
      final pixels = Uint8List(256 * 256 * 4);
      for (var i = 0; i < pixels.length; i += 4) {
        pixels.setAll(i, [132, 210, 128, 255]);
      }
      final descriptor = ui.ImageDescriptor.raw(
          await ui.ImmutableBuffer.fromUint8List(pixels),
          width: 256,
          height: 256,
          pixelFormat: ui.PixelFormat.rgba8888);
      final frame = await (await descriptor.instantiateCodec()).getNextFrame();
      final png =
          await frame.image.toByteData(format: ui.ImageByteFormat.png);

      var fetched = 0;
      final tiles = TerrainTiles(fetchTile: (zoom, x, y) async {
        fetched++;
        return png!.buffer.asUint8List();
      });
      expect(await tiles.elevations(const [LatLng(45, 7), LatLng(45, 7)]),
          [1234.5, 1234.5]);
      expect(fetched, 1);
    });
  });
}
