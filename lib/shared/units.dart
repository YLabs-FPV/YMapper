import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:ymapper/main.dart';

const _metersPerFoot = 0.3048;
const _feetPerMile = 5280;
const _squareFeetPerAcre = 43560;

/// Values are always stored, calculated and exported in metric. These units
/// only change how they are shown and entered.
enum MeasurementSystem {
  metric("Metric", "m", 1),
  imperial("Imperial", "ft", 1 / _metersPerFoot);

  const MeasurementSystem(this.label, this.symbol, this._perMeter);

  final String label;

  /// Symbol of the unit used for heights
  final String symbol;
  final double _perMeter;

  double fromMeters(double meters) => meters * _perMeter;
  double toMeters(double value) => _clean(value / _perMeter);

  String formatDistance(double meters) {
    if (this == metric) return "${meters.round()} m";

    final feet = fromMeters(meters).round();
    return feet < _feetPerMile
        ? "$feet ft"
        : "${(feet / _feetPerMile).toStringAsFixed(2)} mi";
  }

  String formatArea(double squareMeters) {
    if (this == metric) return "${squareMeters.round()} m²";

    final squareFeet = squareMeters * _perMeter * _perMeter;
    final acres = squareFeet / _squareFeetPerAcre;
    return acres < 0.1
        ? "${squareFeet.round()} ft²"
        : "${acres.toStringAsFixed(2)} acres";
  }
}

enum SpeedUnit {
  metersPerSecond("m/s", 1),
  kilometersPerHour("km/h", 3.6),
  milesPerHour("mph", 3600 / (_metersPerFoot * _feetPerMile));

  const SpeedUnit(this.symbol, this._perMeterPerSecond);

  final String symbol;
  final double _perMeterPerSecond;

  double fromMetersPerSecond(double speed) => speed * _perMeterPerSecond;
  double toMetersPerSecond(double value) => _clean(value / _perMeterPerSecond);
}

/// Removes floating point noise, so that for example 18 km/h is exactly 5 m/s
double _clean(double value) => roundTo(value, 4);

double roundTo(double value, int decimals) =>
    double.parse(value.toStringAsFixed(decimals));

/// Converted limits are rounded inwards, to never allow values outside of the
/// metric ones. The inner rounding hides floating point noise.
double ceilTo(double value, int decimals) {
  final factor = math.pow(10, decimals);
  return roundTo(value * factor, 6).ceil() / factor;
}

double floorTo(double value, int decimals) {
  final factor = math.pow(10, decimals);
  return roundTo(value * factor, 6).floor() / factor;
}

class UnitsManager extends ChangeNotifier {
  MeasurementSystem _system =
      MeasurementSystem.values.asNameMap()[prefs.getString("unitSystem")] ??
          MeasurementSystem.metric;
  SpeedUnit _speedUnit =
      SpeedUnit.values.asNameMap()[prefs.getString("speedUnit")] ??
          SpeedUnit.metersPerSecond;

  MeasurementSystem get system => _system;

  /// Also selects the usual speed unit of the system, which can be changed
  /// separately afterwards
  set system(MeasurementSystem value) {
    if (value == _system) return;
    _system = value;
    prefs.setString("unitSystem", value.name);
    speedUnit = value == MeasurementSystem.imperial
        ? SpeedUnit.milesPerHour
        : SpeedUnit.metersPerSecond;
  }

  SpeedUnit get speedUnit => _speedUnit;
  set speedUnit(SpeedUnit value) {
    _speedUnit = value;
    prefs.setString("speedUnit", value.name);
    notifyListeners();
  }
}
