import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ymapper/core/drone_mapping_engine.dart';
import 'package:ymapper/core/mission_waypoint.dart';

const _polygon = [
  LatLng(50.0, 8.0),
  LatLng(50.0, 8.003),
  LatLng(50.002, 8.003),
  LatLng(50.002, 8.0),
];

// Comes to a point, so some lines only contain a single photo
const _triangle = [
  LatLng(50.0, 8.0),
  LatLng(50.0, 8.003),
  LatLng(50.002, 8.0015),
];

DroneMappingEngine _engine(double runIn, {double angle = 0}) =>
    DroneMappingEngine(
      altitude: 50,
      forwardOverlap: 0.6,
      sideOverlap: 0.4,
      sensorWidth: 13.2,
      sensorHeight: 8.8,
      focalLength: 8.8,
      imageWidth: 4000,
      imageHeight: 3000,
      angle: angle,
      groundOffset: 0,
      runInDistance: runIn,
    );

double _meters(LatLng a, LatLng b) =>
    const Distance(roundResult: false).as(LengthUnit.Meter, a, b);

double _bearing(MissionWaypoint a, MissionWaypoint b) =>
    const Distance().bearing(a.position, b.position);

double _angleBetween(double a, double b) =>
    ((a - b + 540) % 360 - 180).abs();

void main() {
  const homes = <LatLng?>[
    null,
    LatLng(49.999, 7.999),
    LatLng(50.003, 8.004),
    LatLng(50.001, 8.0015),
  ];

  for (final polygon in [_polygon, _triangle]) {
    for (final home in homes) {
      for (final grid in [false, true]) {
        for (final angle in [0.0, 37.0]) {
          final name = '${polygon.length} corners, home $home, '
              'grid $grid, angle $angle';

          test('run-ins only add points before lines ($name)', () {
            final base =
                _engine(0, angle: angle).generateWaypoints(polygon, true, grid, home);
            final withRunIn =
                _engine(20, angle: angle).generateWaypoints(polygon, true, grid, home);

            expect(base.any((w) => w.isRunIn), isFalse);
            expect(withRunIn.where((w) => !w.isRunIn).map((w) => w.position),
                base.map((w) => w.position));
            expect(withRunIn.first.isRunIn, isTrue);
            expect(withRunIn.last.isRunIn, isFalse);

            for (var i = 0; i < withRunIn.length; i++) {
              if (!withRunIn[i].isRunIn) continue;
              final first = withRunIn[i + 1];
              expect(first.isRunIn, isFalse);
              expect(_meters(withRunIn[i].position, first.position),
                  closeTo(20, 0.2));

              // The run-in must point along the line that follows it
              if (i + 2 < withRunIn.length && !withRunIn[i + 2].isRunIn) {
                expect(
                    _angleBetween(_bearing(withRunIn[i], first),
                        _bearing(first, withRunIn[i + 2])),
                    lessThan(1));
              }
            }
          });
        }
      }
    }
  }

  test('without photo points the line start is moved, not added', () {
    final base = _engine(0).generateWaypoints(_polygon, false);
    final withRunIn = _engine(20).generateWaypoints(_polygon, false);

    expect(withRunIn.length, base.length);
    expect(withRunIn.any((w) => w.isRunIn), isFalse);
    for (var i = 0; i < base.length; i += 2) {
      expect(_meters(base[i].position, withRunIn[i].position),
          closeTo(20, 0.2));
      expect(withRunIn[i + 1].position, base[i + 1].position);
    }
  });
}
