import 'package:archive/archive.dart';
// ignore: implementation_imports
import 'package:file_picker/src/platform/file_picker_platform_interface.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_io/io.dart';
import 'package:xml/xml.dart';
import 'package:ymapper/core/mission_waypoint.dart';
import 'package:ymapper/core/terrain/elevation_source.dart';
import 'package:ymapper/layouts/export.dart';
import 'package:ymapper/main.dart';
import 'package:ymapper/shared/value_listeneables.dart';

class FakeFilePicker extends FilePickerPlatform {
  FakeFilePicker(this.directory);

  final Directory directory;
  bool cancel = false;

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async =>
      cancel ? null : "${directory.path}/$fileName";
}

/// Reads the coordinates and checks that the indexes restart in each file
List<String> readCoordinates(File file) {
  final archive = ZipDecoder().decodeBytes(file.readAsBytesSync());
  final wpml = XmlDocument.parse(String.fromCharCodes(
      archive.findFile("waylines.wpml")!.content as List<int>));
  final placemarks = wpml.findAllElements("Placemark").toList();

  for (var i = 0; i < placemarks.length; i++) {
    String text(String tag) =>
        placemarks[i].findAllElements(tag).single.innerText;
    expect(text("wpml:index"), "$i");
    expect(text("wpml:actionGroupStartIndex"), "$i");
    expect(text("wpml:actionGroupEndIndex"), "$i");
  }

  // Every flight has to point the camera down by itself
  expect(placemarks.first.toXmlString(), contains("gimbalEvenlyRotate"));

  return [
    for (final placemark in placemarks)
      placemark.findAllElements("coordinates").single.innerText
  ];
}

void main() {
  late Directory directory;
  late FakeFilePicker picker;

  setUp(() {
    directory = Directory.systemTemp.createTempSync("ymapper_test");
    picker = FakeFilePicker(directory);
    FilePickerPlatform.instance = picker;
  });
  tearDown(() => directory.deleteSync(recursive: true));

  Future<ValueListenables> openDialog(
      WidgetTester tester, Map<String, Object> settings,
      {int waypoints = 25, Set<int> runIns = const {}}) async {
    // Tall enough to show a few flights, since they are built lazily
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues(
        {"djiWarningDoNotShow": true, ...settings});
    prefs = await SharedPreferences.getInstance();

    final listenables = ValueListenables()
      ..createCameraPoints = true
      ..waypoints = [
        for (var i = 0; i < waypoints; i++)
          MissionWaypoint(LatLng(1 + i * 0.001, 2),
              isRunIn: runIns.contains(i))
      ];
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: listenables,
        child: const MaterialApp(home: Scaffold(body: ExportBar()))));
    await tester.tap(find.text("Save as DJI Fly Waypoint Mission"));
    await tester.pumpAndSettle();
    return listenables;
  }

  Future<void> tapSave(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(button);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  testWidgets("saves the full mission in a single file", (tester) async {
    await openDialog(tester, {});
    expect(find.text("Full mission"), findsOneWidget);

    await tapSave(tester, find.text("Save"));
    expect(find.text("Saved"), findsOneWidget);
    expect(
        readCoordinates(File("${directory.path}/output.kmz")), hasLength(25));

    await tester.tap(find.text("Close"));
    await tester.pumpAndSettle();
    expect(find.text("Mission exported successfully"), findsOneWidget);
  });

  testWidgets("saves each part in its own file", (tester) async {
    final listenables = await openDialog(
        tester, {"djiSplitByWaypoints": true, "djiSplitMaxWaypoints": 20},
        waypoints: 50);
    expect(find.textContaining("Flight "), findsNWidgets(3));

    for (var i = 1; i <= 3; i++) {
      await tapSave(
          tester,
          find.descendant(
              of: find.widgetWithText(ListTile, "Flight $i"),
              matching: find.text("Save")));
    }
    expect(find.text("Saved"), findsNWidgets(3));

    final coordinates = [
      for (var i = 1; i <= 3; i++)
        readCoordinates(File("${directory.path}/output_${i}_of_3.kmz"))
    ];
    expect(coordinates.map((part) => part.length), [20, 20, 10]);
    expect(coordinates.expand((part) => part), [
      for (final waypoint in listenables.waypoints)
        "${waypoint.position.longitude},${waypoint.position.latitude}"
    ]);
  });

  testWidgets("takes no photos and does not wait at run-ins", (tester) async {
    final listenables = await openDialog(tester, {}, runIns: {0, 10});
    listenables.delayAtWaypoint = 2;
    await tester.pumpAndSettle();
    await tapSave(tester, find.text("Save"));

    final file = File("${directory.path}/output.kmz");
    expect(readCoordinates(file), hasLength(25));
    final wpml = XmlDocument.parse(String.fromCharCodes(ZipDecoder()
        .decodeBytes(file.readAsBytesSync())
        .findFile("waylines.wpml")!
        .content as List<int>));
    final placemarks = wpml.findAllElements("Placemark").toList();
    for (var i = 0; i < placemarks.length; i++) {
      final actions = placemarks[i]
          .findAllElements("wpml:actionActuatorFunc")
          .map((e) => e.innerText);
      final isRunIn = i == 0 || i == 10;
      expect(actions.contains("takePhoto"), !isRunIn);
      expect(actions.contains("hover"), !isRunIn);
    }
  });

  testWidgets("splits when a limit is enabled and remembers it",
      (tester) async {
    await openDialog(tester, {"djiSplitMaxMinutes": 5});
    await tester.tap(find.text("Limit flight time"));
    await tester.pumpAndSettle();
    expect(find.text("Flight 2"), findsOneWidget);
    expect(prefs.getBool("djiSplitByTime"), true);
  });

  testWidgets("allows typing through values below the minimum",
      (tester) async {
    await openDialog(tester, {"djiSplitByWaypoints": true}, waypoints: 250);
    final field = find.byType(TextField);
    FilledButton saveButton() => tester.widget(find
        .ancestor(
            of: find.text("Save").first,
            matching: find.bySubtype<FilledButton>())
        .first);

    for (final text in ["", "1", "10"]) {
      await tester.enterText(field, text);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, text);
      expect(find.text("Too low, enter at least 20"), findsOneWidget);
      expect(saveButton().onPressed, isNull);
      expect(prefs.getInt("djiSplitMaxWaypoints"), isNull);
    }

    await tester.enterText(field, "100");
    await tester.pumpAndSettle();
    expect(find.textContaining("Too low"), findsNothing);
    expect(saveButton().onPressed, isNotNull);
    expect(prefs.getInt("djiSplitMaxWaypoints"), 100);
    expect(find.text("Flight 3"), findsOneWidget);
  });

  testWidgets("restores the last valid limit when leaving the field",
      (tester) async {
    await openDialog(tester, {"djiSplitByTime": true});
    await tester.enterText(find.byType(TextField), "2");
    await tester.pumpAndSettle();
    expect(find.text("Too low, enter at least 5"), findsOneWidget);

    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(find.textContaining("Too low"), findsNothing);
    expect(find.text("25"), findsOneWidget);
  });

  testWidgets("only builds the visible flights, and raises old low limits",
      (tester) async {
    await openDialog(
        tester, {"djiSplitByWaypoints": true, "djiSplitMaxWaypoints": 2},
        waypoints: 10000);
    expect(find.text("20"), findsOneWidget);
    expect(find.text("Flight 1"), findsOneWidget);
    expect(find.byType(ListTile).evaluate().length, lessThan(30));
  });

  testWidgets("does not report success when cancelled", (tester) async {
    picker.cancel = true;
    await openDialog(tester, {});
    await tapSave(tester, find.text("Save"));
    expect(find.text("Saved"), findsNothing);

    await tester.tap(find.text("Close"));
    await tester.pumpAndSettle();
    expect(find.text("Mission exported successfully"), findsNothing);
  });

  testWidgets("rounds the Litchi speed to whole m/s", (tester) async {
    SharedPreferences.setMockInitialValues({"litchiWarningDoNotShow": true});
    prefs = await SharedPreferences.getInstance();
    final listenables = ValueListenables()
      ..waypoints = const [
        MissionWaypoint(LatLng(1, 2)),
        MissionWaypoint(LatLng(1.001, 2))
      ];
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: listenables,
        child: const MaterialApp(home: Scaffold(body: ExportBar()))));

    // 8.9 mph, 10 mph and a metric value
    for (final (speed, exported) in [(3.9787, "4"), (4.4704, "4"), (4.5, "5")]) {
      listenables.speed = speed;
      await tester.pump();
      await tapSave(tester, find.textContaining("Litchi"));

      final rows = File("${directory.path}/litchi_mission.csv")
          .readAsStringSync()
          .split("\r\n")
          .map((row) => row.split(","))
          .toList();
      final column = rows.first.indexOf("speed(m/s)");
      expect(rows.skip(1).map((row) => row[column]), [exported, exported]);
    }
  });

  testWidgets("sets the Litchi altitude mode for terrain follow",
      (tester) async {
    SharedPreferences.setMockInitialValues({"litchiWarningDoNotShow": true});
    prefs = await SharedPreferences.getInstance();
    final listenables = ValueListenables()
      ..waypoints = const [
        MissionWaypoint(LatLng(1, 2)),
        MissionWaypoint(LatLng(1.001, 2))
      ];
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: listenables,
        child: const MaterialApp(home: Scaffold(body: ExportBar()))));

    for (final (terrainFollow, mode) in [(false, "0"), (true, "1")]) {
      listenables.litchiTerrainFollow = terrainFollow;
      await tester.pump();
      await tapSave(tester, find.textContaining("Litchi"));

      final rows = File("${directory.path}/litchi_mission.csv")
          .readAsStringSync()
          .split("\r\n")
          .map((row) => row.split(","))
          .toList();
      final column = rows.first.indexOf("altitudemode");
      expect(rows.skip(1).map((row) => row[column]), [mode, mode]);
    }
  });

  testWidgets("follows the terrain in DJI Fly missions", (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({"djiWarningDoNotShow": true});
    prefs = await SharedPreferences.getInstance();
    final listenables = ValueListenables()
      ..createCameraPoints = true
      ..djiTerrainFollow = true
      ..waypoints = const [
        MissionWaypoint(LatLng(1, 2)),
        MissionWaypoint(LatLng(1.004, 2))
      ];
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: listenables,
        child: MaterialApp(
            home: Scaffold(body: ExportBar(elevationSource: Ridge())))));
    final export = find.text("Save as DJI Fly Waypoint Mission");

    // Heights are relative to the takeoff point, so it has to be known
    await tester.tap(export);
    await tester.pumpAndSettle();
    expect(find.textContaining("needs a home point"), findsOneWidget);
    expect(find.text("Export for DJI Fly"), findsNothing);

    listenables.homePoint = const LatLng(1, 2);
    await tester.pump();
    await tester.tap(export);
    await tester.pumpAndSettle();
    expect(find.textContaining("Terrain follow:"), findsOneWidget);
    await tapSave(tester, find.text("Save"));

    final wpml = XmlDocument.parse(String.fromCharCodes(ZipDecoder()
        .decodeBytes(File("${directory.path}/output.kmz").readAsBytesSync())
        .findFile("waylines.wpml")!
        .content as List<int>));
    final placemarks = wpml.findAllElements("Placemark").toList();
    String text(XmlElement e, String tag) =>
        e.findAllElements(tag).single.innerText;

    expect(placemarks.length, greaterThan(2));
    expect(text(placemarks.first, "wpml:executeHeight"), "50");
    expect(text(placemarks.last, "wpml:executeHeight"), "50");
    for (final added in placemarks.sublist(1, placemarks.length - 1)) {
      expect(added.findAllElements("wpml:actionGroup"), isEmpty);
      expect(text(added, "wpml:waypointTurnMode"),
          "toPointAndPassWithContinuityCurvature");
    }
  });
}

/// A hill between the two waypoints
class Ridge implements ElevationSource {
  @override
  Future<List<double>> elevations(List<LatLng> positions) async => [
        for (final p in positions)
          p.latitude > 1.001 && p.latitude < 1.003 ? 140 : 100
      ];
}
