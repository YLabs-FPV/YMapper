import 'package:flutter/material.dart';
import 'package:ymapper/components/text_field.dart';
import 'package:ymapper/core/mission_splitter.dart';
import 'package:ymapper/core/mission_waypoint.dart';
import 'package:ymapper/main.dart';

/// Lets the user split a DJI Fly mission and save each of its parts.
///
/// Pops with the number of files that were saved.
class DjiExportDialog extends StatefulWidget {
  const DjiExportDialog(
      {super.key,
      required this.waypoints,
      required this.splitter,
      required this.onSave,
      this.note});

  final List<MissionWaypoint> waypoints;
  final MissionSplitter splitter;

  /// Shown above the options
  final Widget? note;

  /// Returns `false` if the user cancelled
  final Future<bool> Function(List<MissionWaypoint> waypoints, String fileName)
      onSave;

  @override
  State<DjiExportDialog> createState() => _DjiExportDialogState();
}

class _DjiExportDialogState extends State<DjiExportDialog> {
  // Lower limits would only create lots of tiny flights
  static const _waypointsRange = (min: 20, max: 1000);
  static const _minutesRange = (min: 5, max: 120);

  bool _limitWaypoints = prefs.getBool("djiSplitByWaypoints") ?? false;
  int _maxWaypoints = (prefs.getInt("djiSplitMaxWaypoints") ?? 180)
      .clamp(_waypointsRange.min, _waypointsRange.max);
  bool _limitTime = prefs.getBool("djiSplitByTime") ?? false;
  int _maxMinutes = (prefs.getInt("djiSplitMaxMinutes") ?? 25)
      .clamp(_minutesRange.min, _minutesRange.max);

  /// Shown while the typed limit is too low. The last valid limit is kept,
  /// but nothing can be saved until it's corrected.
  String? _waypointsError;
  String? _minutesError;

  late List<MissionPart> _parts;

  /// Indexes of the parts saved with the current limits
  final Set<int> _saved = {};
  int _savedCount = 0;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _split();
  }

  void _split() {
    _parts = widget.splitter.split(widget.waypoints,
        maxWaypoints: _limitWaypoints ? _maxWaypoints : null,
        maxFlightTime: _limitTime ? Duration(minutes: _maxMinutes) : null);
    _saved.clear();
    _error = null;
  }

  void _updateLimits(VoidCallback update) {
    setState(() {
      update();
      _split();
    });
    prefs.setBool("djiSplitByWaypoints", _limitWaypoints);
    prefs.setInt("djiSplitMaxWaypoints", _maxWaypoints);
    prefs.setBool("djiSplitByTime", _limitTime);
    prefs.setInt("djiSplitMaxMinutes", _maxMinutes);
  }

  String? _validate(double value, int min) =>
      value < min ? "Too low, enter at least $min" : null;

  void _onMaxWaypointsChanged(double value) {
    final error = _validate(value, _waypointsRange.min);
    setState(() => _waypointsError = error);
    if (error == null && value.round() != _maxWaypoints) {
      _updateLimits(() => _maxWaypoints = value.round());
    }
  }

  void _onMaxMinutesChanged(double value) {
    final error = _validate(value, _minutesRange.min);
    setState(() => _minutesError = error);
    if (error == null && value.round() != _maxMinutes) {
      _updateLimits(() => _maxMinutes = value.round());
    }
  }

  bool get _canSave =>
      !_saving && _waypointsError == null && _minutesError == null;

  bool _isOverTime(MissionPart part) =>
      _limitTime && part.flightTime > Duration(minutes: _maxMinutes);

  Future<void> _save(int index) async {
    setState(() {
      _saving = true;
      _error = null;
    });

    var saved = false;
    String? error;
    try {
      saved = await widget.onSave(
          _parts[index].waypoints,
          _parts.length == 1
              ? "output.kmz"
              : "output_${index + 1}_of_${_parts.length}.kmz");
    } catch (e) {
      error = "Could not save the file: $e";
    }

    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
      if (saved) {
        _saved.add(index);
        _savedCount++;
      }
    });
  }

  Widget _buildPart(int index) {
    final part = _parts[index];
    final minutes = (part.flightTime.inSeconds / 60).toStringAsFixed(1);
    final overTime = _isOverTime(part);

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(_parts.length == 1 ? "Full mission" : "Flight ${index + 1}"),
      subtitle: Text("${part.waypoints.length} waypoints, ~$minutes min",
          style: overTime
              ? TextStyle(color: Theme.of(context).colorScheme.error)
              : null),
      trailing: FilledButton.tonalIcon(
          onPressed: _canSave ? () => _save(index) : null,
          icon: Icon(_saved.contains(index) ? Icons.check : Icons.download),
          label: Text(_saved.contains(index) ? "Saved" : "Save")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final errorStyle = TextStyle(color: Theme.of(context).colorScheme.error);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) Navigator.of(context).pop(_savedCount);
      },
      child: AlertDialog(
        title: const Text("Export for DJI Fly"),
        content: SizedBox(
          width: 420,
          child: CustomScrollView(shrinkWrap: true, slivers: [
            SliverToBoxAdapter(
                child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.note != null) ...[widget.note!, const Divider()],
                const Text(
                    "Large missions can be split into several files, to fly them one by one."),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text("Limit waypoints per flight"),
                    value: _limitWaypoints,
                    onChanged: _saving
                        ? null
                        : (value) => _updateLimits(() {
                              _limitWaypoints = value;
                              _waypointsError = null;
                            })),
                if (_limitWaypoints)
                  CustomTextField(
                      labelText: "Max waypoints",
                      min: _waypointsRange.min.toDouble(),
                      max: _waypointsRange.max.toDouble(),
                      errorText: _waypointsError,
                      enabled: !_saving,
                      defaultValue: _maxWaypoints,
                      onChanged: _onMaxWaypointsChanged),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text("Limit flight time"),
                    value: _limitTime,
                    onChanged: _saving
                        ? null
                        : (value) => _updateLimits(() {
                              _limitTime = value;
                              _minutesError = null;
                            })),
                if (_limitTime) ...[
                  CustomTextField(
                      labelText: "Max flight time (minutes)",
                      min: _minutesRange.min.toDouble(),
                      max: _minutesRange.max.toDouble(),
                      errorText: _minutesError,
                      enabled: !_saving,
                      defaultValue: _maxMinutes,
                      onChanged: _onMaxMinutesChanged),
                  const Text(
                      "Estimates include flying from and to the home point, but not climbing, braking at waypoints or wind. Leave some battery margin.",
                      style: TextStyle(fontStyle: FontStyle.italic)),
                ],
                const Divider(),
                if (_parts.any(_isOverTime))
                  Text(
                      "Some flights can't be made short enough for this time limit.",
                      style: errorStyle),
                if (_error != null) Text(_error!, style: errorStyle),
              ],
            )),
            // Built lazily, there can be hundreds of flights
            SliverList.builder(
                itemCount: _parts.length,
                itemBuilder: (context, index) => _buildPart(index)),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: _saving
                  ? null
                  : () => Navigator.of(context).pop(_savedCount),
              child: const Text("Close")),
        ],
      ),
    );
  }
}
