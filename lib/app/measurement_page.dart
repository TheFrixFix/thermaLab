import 'package:flutter/material.dart';

import '../probe/probe_controller.dart';

/// Measurement parameters of Tiny1-C cameras (P2 Pro, TC001), opened from
/// the settings page. The app corrects the camera's temperatures for them.
class MeasurementPage extends StatelessWidget {
  const MeasurementPage({super.key, required this.controller});

  final ProbeController controller;

  @override
  Widget build(BuildContext context) {
    final ProbeController c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (BuildContext context, _) => Scaffold(
        appBar: AppBar(title: const Text('Measurement')),
        body: ListView(
          children: <Widget>[
            const ListTile(
              subtitle: Text(
                'The camera\'s temperatures are corrected for these values. '
                'Emissivity matters most for objects much warmer or colder '
                'than their surroundings.',
              ),
            ),
            for (final _Slider s in _sliders) _Tile(c, s),
            ListTile(
              title: const Text('Reset to defaults'),
              leading: const Icon(Icons.restart_alt),
              onTap: c.resetTiny1cValues,
            ),
          ],
        ),
      ),
    );
  }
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
/// released.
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
    final int divisions = temperature ? (max - min).round() : s.divisions;
    final double v = show(c.tiny1cValues[s.prop]!);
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
              c.setTiny1cValue(s.prop, store(x), commit: false),
          onChangeEnd: (double x) => c.setTiny1cValue(s.prop, store(x)),
        ),
      ],
    );
  }
}
