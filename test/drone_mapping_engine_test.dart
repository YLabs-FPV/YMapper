import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ymapper/core/drone_mapping_engine.dart';
import 'package:ymapper/shared/value_listeneables.dart';
import 'package:ymapper/shared/yaw_mode.dart';

const metersPerDegree = 40075000 / 360;

/// At 100 m this has a 150 x 100 m footprint. With 60% forward and 40% side
/// overlap, nose-first spacing is 40 m between photos and 90 m between lines.
DroneMappingEngine engine(
        {double? yaw, double angle = 0, double groundOffset = 0}) =>
    DroneMappingEngine(
      altitude: 100,
      forwardOverlap: 0.6,
      sideOverlap: 0.4,
      sensorWidth: 15,
      sensorHeight: 10,
      focalLength: 10,
      imageWidth: 6000,
      imageHeight: 4000,
      angle: angle,
      groundOffset: groundOffset,
      yaw: yaw,
    );

extension on DroneMappingEngine {
  List<LatLng> positions(List<LatLng> polygon, bool createCameraPoints,
          [bool fillGrid = false, LatLng? homePoint]) =>
      generateWaypoints(polygon, createCameraPoints, fillGrid, homePoint)
          .map((w) => w.position)
          .toList();
}

/// Rectangle on the equator with its south-west corner at (0, 0)
List<LatLng> rectangle(double width, double height) => [
      const LatLng(0, 0),
      LatLng(0, width / metersPerDegree),
      LatLng(height / metersPerDegree, width / metersPerDegree),
      LatLng(height / metersPerDegree, 0),
    ];

/// East/north offset in meters between two points
Point<double> offset(LatLng a, LatLng b) => Point(
    (b.longitude - a.longitude) * metersPerDegree,
    (b.latitude - a.latitude) * metersPerDegree);

/// Distances between consecutive waypoints that run in the given direction
Iterable<double> steps(List<LatLng> points, {required bool eastWest}) sync* {
  for (var i = 1; i < points.length; i++) {
    final d = offset(points[i - 1], points[i]);
    if (eastWest && d.y.abs() < 0.01) yield d.x.abs();
    if (!eastWest && d.x.abs() < 0.01) yield d.y.abs();
  }
}

/// Distinct sorted values, ignoring floating point noise
List<double> distinct(Iterable<double> values) {
  final result = <double>[];
  for (final v in values.toList()..sort()) {
    if (result.isEmpty || v - result.last > 0.01) result.add(v);
  }
  return result;
}

void expectSpacing(DroneMappingEngine e,
    {required List<double> main, required List<double> cross}) {
  expect(e.horizontalWaypointSpacing, closeTo(main[0], 1e-6));
  expect(e.horizontalLineSpacing, closeTo(main[1], 1e-6));
  expect(e.verticalWaypointSpacing, closeTo(cross[0], 1e-6));
  expect(e.verticalLineSpacing, closeTo(cross[1], 1e-6));
}

void main() {
  group('spacing as [between photos, between lines]', () {
    test('is nose-first on both passes when following the flight direction', () {
      expectSpacing(engine(), main: [40, 90], cross: [40, 90]);
      expectSpacing(engine(angle: 37), main: [40, 90], cross: [40, 90]);
    });

    test('swaps the footprint on the pass flown sideways', () {
      for (final yaw in [0.0, 180.0]) {
        expectSpacing(engine(yaw: yaw), main: [60, 60], cross: [40, 90]);
      }
      for (final yaw in [90.0, 270.0]) {
        expectSpacing(engine(yaw: yaw), main: [40, 90], cross: [60, 60]);
      }
    });

    test('measures custom yaw relative to the rotated grid', () {
      expectSpacing(engine(yaw: 120, angle: 30),
          main: [40, 90], cross: [60, 60]);
      expectSpacing(engine(yaw: 30, angle: 30),
          main: [60, 60], cross: [40, 90]);
    });

    test('uses the footprint chord at diagonal yaw', () {
      // The 100 m side limits both directions at 45 degrees
      final chord = 100 * sqrt2;
      expectSpacing(engine(yaw: 45),
          main: [chord * 0.4, chord * 0.6], cross: [chord * 0.4, chord * 0.6]);
    });

    test('takes the ground offset into account', () {
      expectSpacing(engine(groundOffset: 50), main: [20, 45], cross: [20, 45]);
    });
  });

  group('generated waypoints', () {
    final area = rectangle(1000, 600);
    const home = LatLng(-0.001, -0.001);

    for (final homePoint in [null, home]) {
      final label = homePoint == null ? 'without home' : 'with home';

      test('match the spacing when following the flight direction, $label', () {
        final points = engine().positions(area, true, false, homePoint);
        final lines =
            distinct(points.map((p) => p.latitude * metersPerDegree));
        expect(steps(points, eastWest: true), everyElement(closeTo(40, 0.01)));
        expect(lines.length, greaterThan(3));
        for (var i = 1; i < lines.length; i++) {
          expect(lines[i] - lines[i - 1], closeTo(90, 0.01));
        }
      });

      test('match the spacing when flying sideways, $label', () {
        final points =
            engine(yaw: 0).positions(area, true, false, homePoint);
        final lines =
            distinct(points.map((p) => p.latitude * metersPerDegree));
        // The last photo of a line may be squeezed in at the polygon edge
        expect(steps(points, eastWest: true).reduce(max), closeTo(60, 0.01));
        for (var i = 1; i < lines.length; i++) {
          expect(lines[i] - lines[i - 1], closeTo(60, 0.01));
        }
      });
    }

    test('fly the main pass at the bearing yaw is compared against', () {
      for (final angle in [0.0, 30.0]) {
        final points = engine(angle: angle).positions(area, true);
        final d = offset(points[0], points[1]);
        // Lines alternate direction, which leaves the footprint unchanged
        final bearing = (atan2(d.x, d.y) * 180 / pi) % 180;
        expect(bearing, closeTo(90 + angle, 0.01));
      }
    });

    test('apply yaw to each fill grid pass', () {
      final points =
          engine(yaw: 90).positions(area, true, true, home);
      expect(steps(points, eastWest: true).where((d) => (d - 40).abs() < 0.01),
          isNotEmpty);
      expect(steps(points, eastWest: false).where((d) => (d - 60).abs() < 0.01),
          isNotEmpty);
    });

    test('do not throw when the area is smaller than the line spacing', () {
      for (final homePoint in [null, home]) {
        for (final fillGrid in [false, true]) {
          for (final size in [5.0, 30.0, 60.0]) {
            expect(
                () => engine().positions(
                    rectangle(size, size), true, fillGrid, homePoint),
                returnsNormally);
          }
        }
      }
    });
  });

  group('photo time interval', () {
    test('matches the distance between photo points', () {
      expect(engine().photoTimeInterval(droneSpeed: 5), closeTo(8, 1e-6));
      expect(
          engine(yaw: 0).photoTimeInterval(droneSpeed: 5), closeTo(12, 1e-6));
    });

    test('uses the more demanding pass with fill grid', () {
      expect(engine(yaw: 0).photoTimeInterval(droneSpeed: 5, fillGrid: true),
          closeTo(8, 1e-6));
    });
  });

  test('settings only pass yaw to the engine in custom angle mode', () {
    final settings = ValueListenables()..customYawAngle = 45;
    expect(settings.mappingEngine.yaw, isNull);
    settings.yawMode = YawMode.customAngle;
    expect(settings.mappingEngine.yaw, 45);
  });
}
