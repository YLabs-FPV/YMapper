import 'package:ymapper/core/drone_mapper_format.dart';
import 'package:ymapper/core/mission_splitter.dart';
import 'package:ymapper/core/mission_waypoint.dart';
import 'package:ymapper/core/terrain/elevation_source.dart';
import 'package:ymapper/core/terrain/terrain_follow.dart';
import 'package:ymapper/components/popups/terrain_note.dart';
import 'package:ymapper/shared/map_provider.dart';
import 'package:flutter_map/flutter_map.dart' hide Polygon;
import 'package:geoxml/geoxml.dart';
import 'package:latlong2/latlong.dart';
import 'package:universal_io/io.dart';
import 'package:ymapper/components/popups/dji_export_dialog.dart';
import 'package:ymapper/components/popups/dji_load_alert.dart';
import 'package:ymapper/components/popups/litchi_load_alert.dart';
import 'package:ymapper/main.dart';
import 'package:litchi_waypoint_engine/engine.dart' as litchi;
import 'package:universal_html/html.dart' as html;
import 'package:archive/archive.dart';
import 'package:dji_waypoint_engine/engine.dart';
import 'package:ymapper/shared/value_listeneables.dart';
import 'package:ymapper/shared/yaw_mode.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Action;
import 'package:provider/provider.dart';

class ExportBar extends StatefulWidget {
  const ExportBar({super.key, this.elevationSource});

  /// Where terrain follow gets the ground elevation from, if not the default
  final ElevationSource? elevationSource;

  @override
  State<ExportBar> createState() => ExportBarState();
}

class ExportBarState extends State<ExportBar> {
  late final ElevationSource _elevationSource =
      widget.elevationSource ?? TerrainTiles();
  bool _loadingTerrain = false;

  Future<void> _exportForDJIFly(ValueListenables listenables) async {
    // Copied because the list can be regenerated while the dialog is open
    var waypoints = List.of(listenables.waypoints);

    if (waypoints.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("No waypoints to export. Please add waypoints first")));
      return;
    }

    TerrainMission? terrain;
    if (listenables.djiTerrainFollow) {
      terrain = await _followTerrain(listenables, waypoints);
      if (terrain == null || !mounted) return;
      waypoints = terrain.waypoints;
    }

    final savedCount = await showDialog<int>(
        context: context,
        builder: (context) => DjiExportDialog(
            waypoints: waypoints,
            note: terrain == null ? null : TerrainNote(terrain),
            splitter: MissionSplitter(
                homePoint: listenables.homePoint,
                speed: listenables.speed,
                delayAtWaypoint: listenables.delayAtWaypoint,
                shareBoundaryWaypoint: !listenables.createCameraPoints),
            onSave: (waypoints, fileName) =>
                _saveKmz(_buildDjiKmz(listenables, waypoints), fileName)));

    if (!mounted || savedCount == null || savedCount == 0) return;

    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Mission exported successfully")));

    if (!(prefs.getBool("djiWarningDoNotShow") ?? false)) {
      showDialog(context: context, builder: (context) => const DjiLoadAlert());
    }
  }

  /// Returns null, after telling the user why, if it isn't possible. A mission
  /// is never exported without the terrain follow that was asked for.
  Future<TerrainMission?> _followTerrain(
      ValueListenables listenables, List<MissionWaypoint> waypoints) async {
    final takeoff = listenables.homePoint;
    final messenger = ScaffoldMessenger.of(context);
    void fail(String message) =>
        messenger.showSnackBar(SnackBar(content: Text(message)));

    if (takeoff == null) {
      fail("Terrain follow needs a home point where you will take off");
      return null;
    }

    setState(() => _loadingTerrain = true);
    try {
      final mission = await followTerrain(
          waypoints: waypoints,
          takeoff: takeoff,
          altitude: listenables.altitude,
          source: _elevationSource);
      // The range of heights DJI accepts
      if (mission.minHeight < -200 || mission.maxHeight > 500) {
        fail(
            "The terrain is too steep: heights must stay between -200 and 500 m from takeoff");
        return null;
      }
      return mission;
    } catch (e) {
      debugPrint("Could not load the terrain elevation: $e");
      fail(
          "Could not load the terrain elevation, nothing was exported. Check your connection");
      return null;
    } finally {
      if (mounted) setState(() => _loadingTerrain = false);
    }
  }

  /// Creates a DJI Fly mission which flies through the [waypoints]
  Uint8List _buildDjiKmz(
      ValueListenables listenables, List<MissionWaypoint> waypoints) {
    var missionConfig = MissionConfig(

        /// Always fly safely
        /// This is the default for DJI Fly anyway
        flyToWaylineMode: FlyToWaylineMode.safely,

        /// This will be added later
        finishAction: listenables.onFinished,

        /// To comply with EU regulations
        /// Always execute lost action on RC signal lost
        /// do not continue the mission
        exitOnRCLost: ExitOnRCLost.executeLostAction,

        /// For now it's deafult to go back home on RC signal lost
        rcLostAction: listenables.rcLostAction,

        /// The speed to the first waypoint
        /// For now this is the general speed of the mission
        globalTransitionalSpeed: listenables.speed,

        /// Drone information for DJI Fly is default at 68
        /// Unsure what other values there can be
        /// Can't find official documentation
        droneInfo: DroneInfo(droneEnumValue: 68));

    var template = TemplateKml(
        document: KmlDocumentElement(

            /// The author is always `fly` for now
            author: "fly",
            creationTime: DateTime.now(),
            modificationTime: DateTime.now(),

            /// The template and waylines take the same mission config
            /// Not sure why duplication is necessary
            missionConfig: missionConfig));

    var placemarks = _generateDjiPlacemarks(listenables, waypoints);

    var waylines = WaylinesWpml(
        document: WpmlDocumentElement(
            missionConfig: missionConfig,
            folderElement: FolderElement(
                templateId: 0, // Only one mission, so this is always 0
                waylineId: 0, // Only one wayline, so this is always 0
                speed: listenables.speed,
                placemarks: placemarks)));

    var templateString = template.toXmlString(pretty: true);
    var waylinesString = waylines.toXmlString(pretty: true);

    var encoder = ZipEncoder();
    var archive = Archive();

    archive.addFile(ArchiveFile('template.kml', templateString.length,
        Uint8List.fromList(templateString.codeUnits)));

    archive.addFile(ArchiveFile('waylines.wpml', waylinesString.length,
        Uint8List.fromList(waylinesString.codeUnits)));

    var zipData = encoder.encode(archive);
    return Uint8List.fromList(zipData!);
  }

  /// Returns `false` if the user cancelled
  Future<bool> _saveKmz(Uint8List bytes, String fileName) async {
    if (kIsWeb) {
      final blob = html.Blob([bytes], 'application/octet-stream');
      final url = html.Url.createObjectUrlFromBlob(blob);
      html.AnchorElement(href: url)
        ..setAttribute("download", fileName)
        ..click();
      html.Url.revokeObjectUrl(url);
      return true;
    }

    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    var outputPath = await FilePicker.saveFile(
        type: FileType.custom,
        fileName: fileName,
        allowedExtensions: ["kmz"],
        dialogTitle: "Save Mission",

        // Mobile platforms write the file themselves and require the bytes,
        // on desktop it's written below to ensure it has the right extension
        bytes: isDesktop ? null : bytes);

    if (outputPath == null) return false;

    if (isDesktop) {
      if (!outputPath.endsWith(".kmz")) {
        outputPath += ".kmz";
      }
      await File(outputPath).writeAsBytes(bytes);
    }
    return true;
  }

  Future<void> _exportForLithi(ValueListenables listenables) async {
    final waypoints = _generateLitchiWaypoints(listenables);

    if (waypoints.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("No waypoints to export. Please add waypoints first")));
      return;
    }

    String csvContent = litchi.LitchiCsv.generateCsv(waypoints);

    String? outputPath;

    if (!kIsWeb) {
      outputPath = await FilePicker.saveFile(
          type: FileType.custom,
          fileName: "litchi_mission",
          allowedExtensions: ["csv"],
          dialogTitle: "Save Mission");

      if (outputPath == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Mission export cancelled")));
        }
        return;
      }

      // File Saver does not save the file on Desktop platforms
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        if (!outputPath.endsWith(".csv")) {
          outputPath += ".csv";
        }
        // Save file for non-web platforms
        final file = File(outputPath);
        await file.writeAsString(csvContent);
      }
    } else {
      // Save file for web platform
      outputPath = "output.csv";
      final blob = html.Blob([csvContent], 'text/csv');
      final url = html.Url.createObjectUrlFromBlob(blob);
      html.AnchorElement(href: url)
        ..setAttribute("download", "litchi_mission.csv")
        ..click();
      html.Url.revokeObjectUrl(url);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Mission exported successfully")));
      if (!(prefs.getBool("litchiWarningDoNotShow") ?? false)) {
        showDialog(
            context: context, builder: (context) => const LitchiLoadAlert());
      }
    }
  }

  List<litchi.Waypoint> _generateLitchiWaypoints(ValueListenables listenables) {
    var waypoints = <litchi.Waypoint>[];
    var locations = listenables.waypoints;

    // Litchi has no native "follow course" heading mode; each row takes a
    // literal compass value, so the bearing to the next waypoint is computed
    // manually to emulate the drone's nose following the flight direction.
    const distanceCalc = Distance();
    double lastBearing = 0.0;

    for (var i = 0; i < locations.length; i++) {
      var isRunIn = locations[i].isRunIn;
      var photoLocation = locations[i].position;

      double heading;
      if (listenables.yawMode == YawMode.customAngle) {
        heading = listenables.customYawAngle.toDouble();
      } else if (i < locations.length - 1) {
        heading = normalizeBearing(
            distanceCalc.bearing(photoLocation, locations[i + 1].position));
        lastBearing = heading;
      } else {
        heading = lastBearing;
      }

      waypoints.add(litchi.Waypoint(
          latitude: photoLocation.latitude,
          longitude: photoLocation.longitude,
          altitude: listenables.altitude,
          altitudeMode: listenables.litchiTerrainFollow
              ? litchi.AltitudeMode.aboveGround
              : litchi.AltitudeMode.aboveTakeoff,
          speed: listenables.speed.round(),
          heading: heading,
          gimbalPitch: listenables.cameraAngle,
          gimbalMode: litchi.GimbalMode.interpolate,
          actions: [
            if (!isRunIn && listenables.delayAtWaypoint > 0)
              litchi.Action(
                  actionType: litchi.ActionType.stayFor,

                  // Litchi uses milliseconds for delay time
                  actionParam: listenables.delayAtWaypoint.toDouble() * 1000),
            if (!isRunIn && listenables.createCameraPoints)
              litchi.Action(actionType: litchi.ActionType.takePhoto)
          ]));
    }

    return waypoints;
  }

  HeadingParam _buildHeadingParam(ValueListenables listenables) {
    // The UI stores a 0-359 compass heading, but WPML's waypointHeadingAngle
    // only accepts [-180, 180], so headings past 180 are wrapped to negative.
    var angle = listenables.customYawAngle;
    var wpmlAngle = angle > 180 ? angle - 360 : angle;

    return listenables.yawMode == YawMode.customAngle
        ? HeadingParam(
            headingMode: HeadingMode.smoothTransition,
            headingAngle: wpmlAngle,
            headingAngleEnable: true,
            headingPathMode: HeadingPathMode.followBadArc)
        : HeadingParam(
            headingMode: HeadingMode.followWayline,
            headingPathMode: HeadingPathMode.followBadArc);
  }

  List<Placemark> _generateDjiPlacemarks(
      ValueListenables listenables, List<MissionWaypoint> waypoints) {
    var placemarks = <Placemark>[];

    for (var id = 0; id < waypoints.length; id++) {
      var waypoint = waypoints[id];
      var photoLocation = waypoint.position;
      var actions = [
        if (id == 0)
          Action(
              id: id,
              actionFunction: ActionFunction.gimbalEvenlyRotate,
              actionParams: GimbalRotateParams(
                  pitch: listenables.cameraAngle.toDouble(),
                  payloadPosition: 0)),
        if (waypoint.isStop && listenables.delayAtWaypoint > 0)
          Action(
              id: id,
              actionFunction: ActionFunction.hover,
              actionParams:
                  HoverParams(hoverTime: listenables.delayAtWaypoint)),
        if (waypoint.isStop && listenables.createCameraPoints)
          Action(
              id: id,
              actionFunction: ActionFunction.takePhoto,
              actionParams: CameraControlParams(payloadPosition: 0)),
      ];
      placemarks.add(Placemark(
          point: WaypointPoint(
              longitude: photoLocation.longitude,
              latitude: photoLocation.latitude),
          index: id,
          height: waypoint.height ?? listenables.altitude,
          speed: listenables.speed,
          headingParam: _buildHeadingParam(listenables),
          turnParam: TurnParam(
              waypointTurnMode: waypoint.isTerrainPoint
                  ? WaypointTurnMode.toPointAndPassWithContinuityCurvature
                  : WaypointTurnMode.toPointAndStopWithDiscontinuityCurvature,
              turnDampingDistance: 0),
          useStraightLine: true,
          actionGroup: waypoint.isTerrainPoint && actions.isEmpty
              ? null
              : ActionGroup(
                  id: 0,
                  startIndex: id,
                  endIndex: id,
                  actions: actions,
                  mode: ActionMode.sequence,
                  trigger: ActionTriggerType.reachPoint)));
    }

    return placemarks;
  }

  Future<void> _importFromKml(ValueListenables listenables) async {
    var file = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ["kml"],
        dialogTitle: "Load Area");

    if (file == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("No file selected. Import cancelled")));
      }
      return;
    }

    late DroneMapperXml kml;

    if (kIsWeb) {
      kml = await DroneMapperXml.fromKmlString(
          String.fromCharCodes(file.files.first.bytes!));
    } else {
      kml = await DroneMapperXml.fromKmlString(
          await File(file.files.single.path!).readAsString());
    }

    if (kml.polygons.isEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("No polygons found in KML. Import cancelled")));
      return;
    } else if (kml.polygons.length > 1) {
      if (mounted) {
        int selectedPolygon = 0;
        showDialog(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text("Select Polygon"),
              content: StatefulBuilder(
                builder: (context, setState) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                          "Multiple polygons found in the KML file, please select one"),
                      const Divider(),
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.5,
                        width: 400,
                        child: ListView.separated(
                          itemCount: kml.polygons.length,
                          itemBuilder: (context, index) => CheckboxListTile(
                            value: selectedPolygon == index,
                            onChanged: (value) {
                              setState(() {
                                selectedPolygon = index;
                              });
                            },
                            title: Text(
                                kml.polygons[index].name ?? "Polygon $index"),
                          ),
                          separatorBuilder: (context, index) => const Divider(),
                          shrinkWrap: true,
                        ),
                      ),
                    ],
                  );
                },
              ),
              actions: [
                TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                    },
                    child: const Text("Cancel")),
                FilledButton(
                    onPressed: () {
                      // Ensure a polygon is selected before proceeding
                      if (selectedPolygon >= 0 &&
                          selectedPolygon < kml.polygons.length) {
                        _loadPolygon(
                          kml.polygons[selectedPolygon].outerBoundaryIs.rtepts
                              .map((e) => LatLng(e.lat!, e.lon!))
                              .toList(),
                        );
                        Navigator.of(context).pop();
                      }
                    },
                    child: const Text("Load")),
              ],
            );
          },
        );
      }
      return;
    } else {
      _loadPolygon(kml.polygons.first.outerBoundaryIs.rtepts
          .map((e) => LatLng(e.lat!, e.lon!))
          .toList());
      return;
    }
  }

  Future<void> _loadPolygon(List<LatLng> polygon) async {
    final mapProvider = Provider.of<MapProvider>(context, listen: false);
    final mapController = mapProvider.mapController;

    Provider.of<ValueListenables>(context, listen: false).polygon = polygon;

    if (polygon.isNotEmpty) {
      final bounds = LatLngBounds.fromPoints(polygon);

      mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(80),
          maxZoom: 18.0,
        ),
      );
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Area imported successfully")),
      );
    }
  }

  Future<void> _exportAreaToKml(ValueListenables listenables) async {
    if (listenables.polygon.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("No polygon to export. Please add waypoints first")));
      return;
    }
    var kml = DroneMapperXml();
    kml.polygons = [
      Polygon(
        name: "Mapping Area",
        outerBoundaryIs: Rte(
            rtepts: listenables.polygon
                .map((element) =>
                    Wpt(lat: element.latitude, lon: element.longitude))
                .toList()),
      )
    ];

    var kmlString = kml.toKmlString(pretty: true);

    String? outputPath;

    if (!kIsWeb) {
      outputPath = await FilePicker.saveFile(
          type: FileType.custom,
          fileName: "area",
          allowedExtensions: ["kml"],
          dialogTitle: "Save Area");

      if (outputPath == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Area export cancelled")));
        }
        return;
      }

      // File Saver does not save the file on Desktop platforms
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        if (!outputPath.endsWith(".kml")) {
          outputPath += ".kml";
        }
        // Save file for non-web platforms
        final file = File(outputPath);
        await file.writeAsBytes(Uint8List.fromList(kmlString.codeUnits));
      }
    } else {
      // Save file for web platform
      outputPath = "area.kml";
      final blob = html.Blob([Uint8List.fromList(kmlString.codeUnits)],
          'application/octet-stream');
      final url = html.Url.createObjectUrlFromBlob(blob);
      html.AnchorElement(href: url)
        ..setAttribute("download", "area.kml")
        ..click();
      html.Url.revokeObjectUrl(url);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Area exported successfully")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Consumer<ValueListenables>(builder: (context, listenables, child) {
        return Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: Text("Export your Survey Mission",
                  style: TextStyle(fontSize: 20)),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: ElevatedButton(
                  onPressed: _loadingTerrain
                      ? null
                      : () => _exportForDJIFly(listenables),
                  child: Text(_loadingTerrain
                      ? "Loading terrain..."
                      : "Save as DJI Fly Waypoint Mission")),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: ElevatedButton(
                  onPressed: () => _exportForLithi(listenables),
                  child: const Text("Save as Litchi Mission")),
            ),
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: Text("Import/Export Mapping Area",
                  style: TextStyle(fontSize: 20)),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              runAlignment: WrapAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: Tooltip(
                    message: "This will override the current mapping area",
                    child: ElevatedButton(
                        onPressed: () => _importFromKml(listenables),
                        child: const Text("Import from KML")),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: ElevatedButton(
                      onPressed: () => _exportAreaToKml(listenables),
                      child: const Text("Export to KML")),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                    border: Border.all(
                        width: 3,
                        color:
                            Theme.of(context).colorScheme.error.withAlpha(127)),
                    color: Theme.of(context)
                        .colorScheme
                        .errorContainer
                        .withAlpha(25),
                    borderRadius: BorderRadius.circular(10)),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      Text(
                        "Warning",
                        style: TextStyle(
                            fontSize: 20,
                            color:
                                Theme.of(context).colorScheme.onErrorContainer,
                            fontWeight: FontWeight.bold,
                            fontStyle: FontStyle.italic),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "I am not responsible for any damage or loss of equipment or data. Use at your own risk.",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 16,
                            color:
                                Theme.of(context).colorScheme.onErrorContainer),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "If you notice any issues during the mission, please stop the mission immediately.",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 16,
                            color:
                                Theme.of(context).colorScheme.onErrorContainer),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            )
          ],
        );
      }),
    );
  }
}
