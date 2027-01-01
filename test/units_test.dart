import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ymapper/components/popups/units_dialog.dart';
import 'package:ymapper/layouts/aircraft.dart';
import 'package:ymapper/layouts/info.dart';
import 'package:ymapper/main.dart';
import 'package:ymapper/shared/aircraft_settings.dart';
import 'package:ymapper/shared/units.dart';
import 'package:ymapper/shared/value_listeneables.dart';

void main() {
  const metric = MeasurementSystem.metric;
  const imperial = MeasurementSystem.imperial;

  Future<void> setPrefs(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    prefs = await SharedPreferences.getInstance();
  }

  test("converts between units", () {
    expect(imperial.toMeters(400), 121.92);
    expect(imperial.fromMeters(121.92), closeTo(400, 1e-9));
    expect(SpeedUnit.milesPerHour.toMetersPerSecond(10), 4.4704);
    for (var speed = 1; speed <= 9; speed++) {
      expect(SpeedUnit.kilometersPerHour.toMetersPerSecond(speed * 3.6), speed);
    }
  });

  test("every value that can be entered is shown back unchanged", () {
    for (var feet = 0; feet <= 1640; feet++) {
      expect(
          roundTo(imperial.fromMeters(imperial.toMeters(feet.toDouble())), 0),
          feet);
    }
    for (final unit in SpeedUnit.values) {
      for (var i = 1; i <= 324; i++) {
        final value = i / 10;
        expect(
            roundTo(unit.fromMetersPerSecond(unit.toMetersPerSecond(value)), 1),
            value);
      }
    }
  });

  test("formats distances and areas", () {
    expect(metric.formatDistance(1234.4), "1234 m");
    expect(metric.formatArea(5000.4), "5000 m²");
    expect(imperial.formatDistance(100), "328 ft");
    expect(imperial.formatDistance(1609.344), "1.00 mi");
    expect(imperial.formatArea(100), "1076 ft²");
    expect(imperial.formatArea(4046.8564224), "1.00 acres");
  });

  test("loads settings saved by older versions", () {
    final settings =
        AircraftSettings.fromJson({"altitude": 60, "groundOffset": 5});
    expect(settings.altitude, 60);
    expect(settings.groundOffset, 5);

    settings.altitude = 50.292;
    final json = settings.toJson();
    expect(json["altitude"], 50);
    expect(AircraftSettings.fromJson(json).altitude, 50.292);
  });

  group("aircraft settings", () {
    late ValueListenables listenables;
    late UnitsManager units;

    Future<void> pump(WidgetTester tester, Map<String, Object> values,
        {Widget child = const AircraftBar()}) async {
      await setPrefs(values);
      listenables = ValueListenables();
      units = UnitsManager();
      await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: listenables),
            ChangeNotifierProvider.value(value: units),
          ],
          child: MaterialApp(home: Scaffold(body: child))));
    }

    Finder field(String label) => find.widgetWithText(TextField, label);
    String text(WidgetTester tester, String label) =>
        tester.widget<TextField>(field(label)).controller!.text;

    testWidgets("default to metric", (tester) async {
      await pump(tester, {});
      expect(text(tester, "Altitude (m)"), "50");
      expect(text(tester, "Speed (m/s)"), "4.0");

      await tester.enterText(field("Altitude (m)"), "80");
      await tester.enterText(field("Speed (m/s)"), "5.5");
      expect(listenables.altitude, 80);
      expect(listenables.exactAltitude, 80);
      expect(listenables.speed, 5.5);
    });

    testWidgets("are entered in imperial but stored in metric",
        (tester) async {
      await pump(tester, {"unitSystem": "imperial", "speedUnit": "milesPerHour"});
      expect(text(tester, "Altitude (ft)"), "164");

      // Typed digit by digit, the first ones are below the minimum
      for (final value in ["", "1", "16", "165"]) {
        await tester.enterText(field("Altitude (ft)"), value);
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      expect(text(tester, "Altitude (ft)"), "165");
      expect(listenables.altitude, 50);

      await tester.enterText(field("Speed (mph)"), "10");
      await tester.pump();
      expect(listenables.speed, 4.4704);
      expect(AircraftSettings.getAircraftSettings().altitude, 50.292);
    });

    testWidgets("line run-in follows the selected units", (tester) async {
      await pump(tester, {"unitSystem": "imperial"});
      await tester.ensureVisible(field("Line run-in (ft)"));
      await tester.enterText(field("Line run-in (ft)"), "50");
      await tester.pump();
      expect(listenables.lineRunIn, 15.24);
      expect(listenables.mappingEngine.runInDistance, 15.24);
      expect(AircraftSettings.getAircraftSettings().lineRunIn, 15.24);
      expect(find.textContaining("up to 50 ft outside"), findsOneWidget);

      units.system = metric;
      await tester.pump();
      expect(text(tester, "Line run-in (m)"), "15");
      expect(listenables.lineRunIn, 15.24);
    });

    testWidgets("can be stepped by one foot", (tester) async {
      await pump(tester, {"unitSystem": "imperial"});
      final increase = find
          .descendant(
              of: find.byKey(const ValueKey(("altitude", imperial))),
              matching: find.byIcon(Icons.add))
          .first;
      for (var feet = 165; feet <= 170; feet++) {
        await tester.tap(increase);
        await tester.pump();
        expect(text(tester, "Altitude (ft)"), "$feet");
      }
      expect(listenables.altitude, 52);
    });

    testWidgets("changing units keeps the mission unchanged", (tester) async {
      await pump(tester, {});
      listenables.exactAltitude = 500;
      listenables.exactGroundOffset = 499;
      units.system = imperial;
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(text(tester, "Altitude (ft)"), "1640");
      expect(text(tester, "Speed (mph)"), "8.9");

      units.speedUnit = SpeedUnit.kilometersPerHour;
      await tester.pump();
      expect(text(tester, "Speed (km/h)"), "14.4");
      expect(listenables.altitude, 500);
      expect(listenables.groundOffset, 499);
      expect(listenables.speed, 4);
    });

    testWidgets("info is shown in the selected units", (tester) async {
      await pump(tester, {}, child: const Info());
      listenables.polygon = const [
        LatLng(0, 0),
        LatLng(0, 0.01),
        LatLng(0.01, 0.01)
      ];
      listenables.flightLine =
          Polyline(points: const [LatLng(0, 0), LatLng(0, 0.02)]);
      await tester.pump();
      expect(find.text("Flight distance: 2224 m"), findsOneWidget);
      expect(find.textContaining(" m²"), findsOneWidget);

      units.system = imperial;
      await tester.pump();
      expect(find.text("Flight distance: 1.38 mi"), findsOneWidget);
      expect(find.textContaining(" acres"), findsOneWidget);
    });

    testWidgets("units dialog saves the selection", (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 600);
      addTearDown(tester.view.reset);
      await pump(tester, {}, child: const UnitsDialog());
      await tester.tap(find.text("Imperial"));
      await tester.pump();
      expect(units.speedUnit, SpeedUnit.milesPerHour);

      await tester.tap(find.text("m/s"));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final restored = UnitsManager();
      expect(restored.system, imperial);
      expect(restored.speedUnit, SpeedUnit.metersPerSecond);
    });
  });
}
