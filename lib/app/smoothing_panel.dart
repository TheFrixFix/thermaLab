import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../probe/auto_range.dart';
import '../probe/native_agc.dart';
import '../probe/probe_controller.dart';
import '../t2s/t2s_frame.dart' show CameraFamily;

// Temporary development panel: every knob of the colour scale and readout
// smoothing, live numbers to compare with the camera's own gain control,
// and a recorder for step tests. Remove with SmoothingLab.

/// Opens the tuning panel over the lower part of the screen; the image
/// stays visible and updates live.
Future<void> showSmoothingPanel(BuildContext context, ProbeController c) async {
  c.lab.panelOpen = true;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    barrierColor: Colors.transparent,
    backgroundColor: Theme.of(context).colorScheme.surface.withAlpha(235),
    builder: (BuildContext context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.2,
      maxChildSize: 0.95,
      builder: (BuildContext context, ScrollController scroll) =>
          ListenableBuilder(
            listenable: c,
            builder: (BuildContext context, _) =>
                _SmoothingPanel(c: c, scroll: scroll),
          ),
    ),
  );
  c.lab.panelOpen = false;
}

class _Preset {
  const _Preset(this.label, this.params);
  final String label;
  final AutoRangeParams params;
}

const List<_Preset> _presets = <_Preset>[
  _Preset('Old', AutoRangeParams.legacy),
  _Preset('Default', AutoRangeParams()),
  _Preset(
    'Slow AGC',
    AutoRangeParams(tauExpand: 1.5, tauContract: 6, deadband: 0.5),
  ),
  _Preset(
    'Snap out',
    AutoRangeParams(snapOutside: true, tauContract: 4, headroomFraction: 0.12),
  ),
  _Preset(
    'EMA only',
    AutoRangeParams(
      motion: ScaleMotion.ema,
      tauExpand: 1,
      tauContract: 1,
      deadband: 0,
      readout: ReadoutFilter.ema,
    ),
  ),
];

class _SmoothingPanel extends StatelessWidget {
  const _SmoothingPanel({required this.c, required this.scroll});

  final ProbeController c;
  final ScrollController scroll;

  AutoRangeParams get p => c.lab.params;
  void set(AutoRangeParams v) => c.lab.setParams(v);

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: <Widget>[
        Center(
          child: Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: Colors.grey,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Text(
          'Smoothing (development)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: <Widget>[
            for (final _Preset pr in _presets)
              ActionChip(
                label: Text(pr.label),
                onPressed: () => set(pr.params),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _LiveNumbers(c: c),
        if (c.family == CameraFamily.tiny1c)
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text("Show the camera's own picture"),
            subtitle: const Text('Its built-in gain control, for comparison'),
            value: c.lab.showNativePicture,
            onChanged: c.lab.setShowNativePicture,
          ),
        _RecordRow(c: c),
        const Divider(),
        _heading(context, 'Scale target'),
        _choice<RangeSource>(
          RangeSource.values,
          p.source,
          (RangeSource v) => set(p.copyWith(source: v)),
        ),
        if (p.source == RangeSource.percentile) ...<Widget>[
          _Param(
            'Low percentile',
            p.lowPercentile * 100,
            0,
            5,
            (double v) => '${v.toStringAsFixed(2)} %',
            (double v) => set(p.copyWith(lowPercentile: v / 100)),
          ),
          _Param(
            'High percentile',
            p.highPercentile * 100,
            95,
            100,
            (double v) => '${v.toStringAsFixed(2)} %',
            (double v) => set(p.copyWith(highPercentile: v / 100)),
          ),
        ],
        const SizedBox(height: 4),
        const Text('Hottest/coldest reading'),
        _choice<ExtremeSource>(
          ExtremeSource.values,
          p.extremes,
          (ExtremeSource v) => set(p.copyWith(extremes: v)),
        ),
        _Param(
          'Headroom, share of span',
          p.headroomFraction * 100,
          0,
          30,
          (double v) => '${v.toStringAsFixed(0)} %',
          (double v) => set(p.copyWith(headroomFraction: v / 100)),
        ),
        _Param(
          'Headroom, fixed',
          p.headroomAbs,
          0,
          3,
          (double v) => '${v.toStringAsFixed(2)} °C',
          (double v) => set(p.copyWith(headroomAbs: v)),
        ),
        _Param(
          'Minimum span',
          c.minSpan,
          0,
          20,
          (double v) => '${v.toStringAsFixed(1)} °C',
          c.setMinSpan,
        ),
        const Divider(),
        _heading(context, 'Scale motion'),
        _choice<ScaleMotion>(
          ScaleMotion.values,
          p.motion,
          (ScaleMotion v) => set(p.copyWith(motion: v)),
        ),
        if (p.motion != ScaleMotion.none) ...<Widget>[
          _Param(
            'Time constant outwards',
            p.tauExpand,
            0.05,
            5,
            (double v) => '${v.toStringAsFixed(2)} s',
            (double v) => set(p.copyWith(tauExpand: v)),
          ),
          _Param(
            'Time constant inwards',
            p.tauContract,
            0.05,
            15,
            (double v) => '${v.toStringAsFixed(2)} s',
            (double v) => set(p.copyWith(tauContract: v)),
          ),
          _Param(
            'Deadband',
            p.deadband,
            0,
            3,
            (double v) => '${v.toStringAsFixed(2)} °C',
            (double v) => set(p.copyWith(deadband: v)),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Jump out when a reading leaves the scale'),
            value: p.snapOutside,
            onChanged: (bool v) => set(p.copyWith(snapOutside: v)),
          ),
        ],
        const Divider(),
        _heading(context, 'Readouts (hottest, coldest, centre, points)'),
        _choice<ReadoutFilter>(
          ReadoutFilter.values,
          p.readout,
          (ReadoutFilter v) => set(p.copyWith(readout: v)),
        ),
        if (p.readout == ReadoutFilter.ema)
          _Param(
            'Time constant',
            p.readoutTau,
            0.05,
            3,
            (double v) => '${v.toStringAsFixed(2)} s',
            (double v) => set(p.copyWith(readoutTau: v)),
          ),
        if (p.readout == ReadoutFilter.oneEuro) ...<Widget>[
          _Param(
            'Cutoff while steady',
            p.minCutoff,
            0.05,
            3,
            (double v) => '${v.toStringAsFixed(2)} Hz',
            (double v) => set(p.copyWith(minCutoff: v)),
          ),
          _Param(
            'Speed response (beta)',
            p.beta,
            0,
            2,
            (double v) => v.toStringAsFixed(2),
            (double v) => set(p.copyWith(beta: v)),
          ),
        ],
      ],
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _choice<T extends Enum>(
    List<T> values,
    T selected,
    void Function(T) onChanged,
  ) => Wrap(
    spacing: 6,
    children: <Widget>[
      for (final T v in values)
        ChoiceChip(
          label: Text(v.name),
          selected: v == selected,
          onSelected: (_) => onChanged(v),
        ),
    ],
  );
}

class _Param extends StatelessWidget {
  const _Param(
    this.label,
    this.value,
    this.min,
    this.max,
    this.format,
    this.onChanged,
  );

  final String label;
  final double value;
  final double min;
  final double max;
  final String Function(double) format;
  final void Function(double) onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      SizedBox(width: 150, child: Text(label)),
      Expanded(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ),
      SizedBox(
        width: 64,
        child: Text(format(value), textAlign: TextAlign.right),
      ),
    ],
  );
}

class _LiveNumbers extends StatelessWidget {
  const _LiveNumbers({required this.c});

  final ProbeController c;

  @override
  Widget build(BuildContext context) {
    String f(double? v) => v == null || v.isNaN ? '–' : v.toStringAsFixed(1);
    final FrameStats? s = c.stats;
    final NativeAgcSample? n = c.lab.native;
    final List<String> lines = <String>[
      'Scale        ${f(c.scaleLow)} … ${f(c.scaleHigh)}',
      if (s != null) 'Readout      ${f(s.minTemp)} … ${f(s.maxTemp)}',
      if (n != null) ...<String>[
        'Camera dark/bright  ${f(n.tempAtDark)} … ${f(n.tempAtBright)}',
        'Camera linear fit   ${f(n.fitLow)} … ${f(n.fitHigh)}'
            '  R² ${n.r2.isNaN ? '–' : n.r2.toStringAsFixed(2)}',
        'Camera brightness   mean ${f(n.yMean)}, 1–99 % '
            '${f(n.yLow)} … ${f(n.yHigh)}',
      ],
    ];
    return Text(
      lines.join('\n'),
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.c});

  final ProbeController c;

  @override
  Widget build(BuildContext context) {
    final bool rec = c.lab.recorder.recording;
    return Row(
      children: <Widget>[
        FilledButton.tonalIcon(
          onPressed: () async {
            if (!rec) {
              c.lab.startRecording();
              return;
            }
            final File file = await c.lab.stopRecording();
            await SharePlus.instance.share(
              ShareParams(
                files: <XFile>[XFile(file.path, mimeType: 'text/csv')],
                subject: 'AGC step test',
              ),
            );
          },
          icon: Icon(rec ? Icons.stop : Icons.fiber_manual_record),
          label: Text(rec ? 'Stop and share' : 'Record step test'),
        ),
        const SizedBox(width: 12),
        if (rec)
          Text(
            '${c.lab.recorder.seconds.toStringAsFixed(0)} s, '
            '${c.lab.recorder.rows} frames',
          ),
      ],
    );
  }
}
