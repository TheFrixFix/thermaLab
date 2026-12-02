import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../probe/display_agc.dart';
import '../probe/native_agc.dart';
import '../probe/probe_controller.dart';
import '../t2s/t2s_frame.dart' show CameraFamily;

// Temporary development panel: every knob of the display AGC (colour scale
// and readouts), live numbers to compare with the camera's own gain control,
// and a recorder for step tests. Remove with AgcLab.

/// Opens the tuning panel over the lower part of the screen; the image
/// stays visible and updates live.
Future<void> showAgcPanel(BuildContext context, ProbeController c) async {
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
                _AgcPanel(c: c, scroll: scroll),
          ),
    ),
  );
  c.lab.panelOpen = false;
}

class _Preset {
  const _Preset(this.label, this.params);
  final String label;
  final AgcParams params;
}

const List<_Preset> _presets = <_Preset>[
  _Preset('Old', AgcParams.legacy),
  _Preset('Default', AgcParams()),
  _Preset(
    'Slow AGC',
    AgcParams(tauExpand: 1.5, tauContract: 6, deadband: 0.5),
  ),
  _Preset(
    'Snap out',
    AgcParams(snapOutside: true, tauContract: 4, headroomFraction: 0.12),
  ),
  _Preset(
    'EMA only',
    AgcParams(
      motion: ScaleMotion.ema,
      tauExpand: 1,
      tauContract: 1,
      deadband: 0,
      readout: ReadoutFilter.ema,
    ),
  ),
];

class _AgcPanel extends StatelessWidget {
  const _AgcPanel({required this.c, required this.scroll});

  final ProbeController c;
  final ScrollController scroll;

  AgcParams get p => c.lab.params;
  void set(AgcParams v) => c.lab.setParams(v);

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
          'Display AGC (development)',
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
        _RecordRow(
          recording: c.lab.recorder.recording,
          seconds: c.lab.recorder.seconds,
          rows: c.lab.recorder.rows,
          start: c.lab.startRecording,
          stop: c.lab.stopRecording,
          label: 'Record step test',
          subject: 'AGC step test',
        ),
        _RecordRow(
          recording: c.lab.pointRecorder.recording,
          seconds: c.lab.pointRecorder.seconds,
          rows: c.lab.pointRecorder.rows,
          start: c.lab.startPointTest,
          stop: c.lab.stopPointTest,
          label: 'Record point test',
          subject: 'AGC point test',
        ),
        _RawRecordRow(c: c),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Show test points'),
          subtitle: const Text(
            'Fixed spots M, A–D, to aim the camera; always shown while recording',
          ),
          value: c.lab.showTestPoints,
          onChanged: c.lab.setShowTestPoints,
        ),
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
  const _RecordRow({
    required this.recording,
    required this.seconds,
    required this.rows,
    required this.start,
    required this.stop,
    required this.label,
    required this.subject,
  });

  final bool recording;
  final double seconds;
  final int rows;
  final void Function() start;
  final Future<File> Function() stop;
  final String label;
  final String subject;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: <Widget>[
          FilledButton.tonalIcon(
            onPressed: () async {
              if (!recording) {
                start();
                return;
              }
              final File file = await stop();
              await SharePlus.instance.share(
                ShareParams(
                  files: <XFile>[XFile(file.path, mimeType: 'text/csv')],
                  subject: subject,
                ),
              );
            },
            icon: Icon(recording ? Icons.stop : Icons.fiber_manual_record),
            label: Text(recording ? 'Stop and share' : label),
          ),
          const SizedBox(width: 12),
          if (recording)
            Text('${seconds.toStringAsFixed(0)} s, $rows frames'),
        ],
      ),
    );
  }
}

/// Raw frame recording: rate choice, start/stop, and where the files are.
class _RawRecordRow extends StatelessWidget {
  const _RawRecordRow({required this.c});

  final ProbeController c;

  @override
  Widget build(BuildContext context) {
    final bool rec = c.lab.rawRecorder.recording;
    final double fps = c.lab.rawRecorder.maxFps;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          FilledButton.tonalIcon(
            onPressed: () async {
              if (!rec) {
                await c.startRawRecording();
                return;
              }
              final Directory dir = await c.lab.stopRawRecording();
              if (context.mounted) await _showRawFolder(context, dir);
            },
            icon: Icon(rec ? Icons.stop : Icons.fiber_manual_record),
            label: Text(rec ? 'Stop raw recording' : 'Record raw frames'),
          ),
          if (rec)
            Text(
              '${c.lab.rawRecorder.seconds.toStringAsFixed(0)} s, '
              '${c.lab.rawRecorder.rows} frames, '
              '${(c.lab.rawRecorder.bytes / 1e6).toStringAsFixed(0)} MB',
            )
          else
            for (final (double v, String label) in const <(double, String)>[
              (5, '5 fps'),
              (10, '10 fps'),
              (0, 'all'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: fps == v,
                onSelected: (_) => c.lab.setRawFps(v),
              ),
        ],
      ),
    );
  }
}

Future<void> _showRawFolder(BuildContext context, Directory dir) {
  final String pull = 'adb pull "${dir.path}"';
  return showDialog<void>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: const Text('Raw recording saved'),
      content: SelectableText(
        '${dir.path}\n\nCopy it to the computer with\n$pull\n\n'
        'then analyse it with\nuv run tools/agc_analysis.py <folder>',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: pull)),
          child: const Text('Copy adb command'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
