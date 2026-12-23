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
      WidgetTester tester, Map<String, Object> settings) async {
    SharedPreferences.setMockInitialValues(
        {"djiWarningDoNotShow": true, ...settings});
    prefs = await SharedPreferences.getInstance();

    final listenables = ValueListenables()
      ..createCameraPoints = true
      ..photoLocations = [
        for (var i = 0; i < 25; i++) LatLng(1 + i * 0.001, 2)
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
        tester, {"djiSplitByWaypoints": true, "djiSplitMaxWaypoints": 10});
    expect(find.textContaining("Flight "), findsNWidgets(3));

    for (var i = 0; i < 3; i++) {
      await tapSave(tester, find.text("Save").first);
    }
    expect(find.text("Saved"), findsNWidgets(3));

    final coordinates = [
      for (var i = 1; i <= 3; i++)
        readCoordinates(File("${directory.path}/output_${i}_of_3.kmz"))
    ];
    expect(coordinates.map((part) => part.length), [10, 10, 5]);
    expect(coordinates.expand((part) => part), [
      for (final point in listenables.photoLocations)
        "${point.longitude},${point.latitude}"
    ]);
  });

  testWidgets("splits when a limit is enabled and remembers it",
      (tester) async {
    await openDialog(tester, {"djiSplitMaxMinutes": 5});
    await tester.tap(find.text("Limit flight time"));
    await tester.pumpAndSettle();
    expect(find.text("Flight 2"), findsOneWidget);
    expect(prefs.getBool("djiSplitByTime"), true);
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
}
