import 'package:flutter/material.dart';

import '../probe/probe_controller.dart';
import '../t2s/t2s_frame.dart' show CameraFamily;
import 'settings_sheet.dart';

/// Emissivity, surroundings and air the temperatures are corrected for,
/// for every camera, as items of the settings sheet's Measure tab:
/// emissivity first, since it matters most, the rest folded away.
List<Widget> measurementItems(ProbeController c) => <Widget>[
  Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
    child: Text(
      'Temperatures are corrected for these values'
      '${c.family == CameraFamily.xtherm ? ', which are saved in the camera' : ''}. '
      'Emissivity matters most for objects much warmer or colder than '
      'their surroundings.',
      style: const TextStyle(fontSize: 12.5, color: Colors.white54),
    ),
  ),
  _Tile(c, _sliders.first),
  ExpansionTile(
    title: const Text('Distance, surroundings and air'),
    subtitle: Text(_summary(c)),
    children: <Widget>[
      for (final _Slider s in _sliders.skip(1)) _Tile(c, s),
      ListTile(
        title: const Text('Reset to defaults'),
        leading: const Icon(Icons.restart_alt),
        onTap: c.resetMeasurement,
      ),
    ],
  ),
];

String _summary(ProbeController c) {
  final Map<MeasurementParam, double> v = c.measurementValues;
  final TemperatureUnit u = c.temperatureUnit;
  return '${v[MeasurementParam.distance]!.toStringAsFixed(2)} m, '
      'reflected ${u.fromCelsius(v[MeasurementParam.reflectedTemp]!).toStringAsFixed(0)} ${u.symbol}';
}

/// Slider for one value. A temperature ([format] null) is given in °C and
/// shown in whole steps of the chosen unit.
typedef _Slider = ({
  MeasurementParam prop,
  String label,
  double min,
  double max,
  int divisions,
  String Function(double)? format,
});

String _metres(double v) => '${v.toStringAsFixed(2)} m';
String _fraction(double v) => v.toStringAsFixed(2);
String _percent(double v) => '${(v * 100).round()} %';

const List<_Slider> _sliders = <_Slider>[
  (
    prop: MeasurementParam.emissivity,
    label: 'Emissivity',
    min: 0.1,
    max: 1,
    divisions: 90,
    format: _fraction,
  ),
  (
    prop: MeasurementParam.distance,
    label: 'Distance',
    min: 0,
    max: 20,
    divisions: 80,
    format: _metres,
  ),
  (
    prop: MeasurementParam.reflectedTemp,
    label: 'Reflected temperature',
    min: -20,
    max: 100,
    divisions: 0,
    format: null,
  ),
  (
    prop: MeasurementParam.airTemp,
    label: 'Air temperature',
    min: -20,
    max: 60,
    divisions: 0,
    format: null,
  ),
  (
    prop: MeasurementParam.humidity,
    label: 'Air humidity',
    min: 0,
    max: 1,
    divisions: 20,
    format: _percent,
  ),
];

/// Label with the value, and a slider that applies the new value when
/// released. Dragging it lets the picture show through the sheet.
class _Tile extends StatelessWidget {
  const _Tile(this.c, this.s);

  final ProbeController c;
  final _Slider s;

  @override
  Widget build(BuildContext context) {
    final bool temperature = s.format == null;
    final double Function(double) show = temperature
        ? c.temperatureUnit.fromCelsius
        : (double v) => v;
    final double Function(double) store = temperature
        ? c.temperatureUnit.toCelsius
        : (double v) => v;
    final String Function(double) format =
        s.format ??
        (double v) => '${v.toStringAsFixed(0)} ${c.temperatureUnit.symbol}';
    final double min = show(s.min).roundToDouble();
    final double max = show(s.max).roundToDouble();
    // Xtherm cameras store the distance in whole metres.
    final int divisions =
        temperature ||
            (s.prop == MeasurementParam.distance &&
                c.family == CameraFamily.xtherm)
        ? (max - min).round()
        : s.divisions;
    final double v = show(c.measurementValues[s.prop]!);
    return Column(
      children: <Widget>[
        ListTile(title: Text(s.label), trailing: Text(format(v))),
        Slider(
          value: v.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          label: format(v),
          onChanged: (double x) =>
              c.setMeasurementValue(s.prop, store(x), commit: false),
          onChangeStart: (_) => peekStart(context),
          onChangeEnd: (double x) {
            peekEnd(context);
            c.setMeasurementValue(s.prop, store(x));
          },
        ),
      ],
    );
  }
}
