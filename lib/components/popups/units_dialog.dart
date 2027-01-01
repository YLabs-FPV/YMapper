import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ymapper/shared/units.dart';

class UnitsDialog extends StatelessWidget {
  const UnitsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<UnitsManager>(
      builder: (context, units, child) => AlertDialog(
        title: const Text("Units"),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Distance"),
            const SizedBox(height: 8),
            SegmentedButton<MeasurementSystem>(
              showSelectedIcon: false,
              segments: [
                for (final system in MeasurementSystem.values)
                  ButtonSegment(value: system, label: Text(system.label)),
              ],
              selected: {units.system},
              onSelectionChanged: (value) => units.system = value.single,
            ),
            const SizedBox(height: 16),
            const Text("Speed"),
            const SizedBox(height: 8),
            SegmentedButton<SpeedUnit>(
              showSelectedIcon: false,
              segments: [
                for (final unit in SpeedUnit.values)
                  ButtonSegment(value: unit, label: Text(unit.symbol)),
              ],
              selected: {units.speedUnit},
              onSelectionChanged: (value) => units.speedUnit = value.single,
            ),
            const SizedBox(height: 16),
            const Text("Exported missions always use metric units.",
                style: TextStyle(fontStyle: FontStyle.italic)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Close")),
        ],
      ),
    );
  }
}
