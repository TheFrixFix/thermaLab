import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../probe/display_agc.dart';
import '../probe/native_agc.dart';
import '../probe/probe_controller.dart';
import '../t2s/t2s_frame.dart' show CameraFamily;

// Temporary development panel: the parameters of the chosen display AGC
// (linear colour scale on the extremes, minimum span placed low, smoothing,
// how often the printed numbers change) with a reset to the defaults,
// live numbers to compare with the camera's own gain control, and the
// recorders.
// Remove with AgcLab.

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
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: c.resetAgcDefaults,
            icon: const Icon(Icons.restart_alt),
            label: const Text('Reset to defaults'),
          ),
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
        _heading(context, 'Scale: hottest to coldest, linear'),
        _Param(
          'Headroom beyond hottest/coldest',
          p.headroom,
          0,
          2,
          (double v) => '${v.toStringAsFixed(2)} °C',
          (double v) => set(p.copyWith(headroom: v)),
        ),
        _Param(
          'Minimum span',
          c.minSpan,
          0,
          20,
          (double v) => '${v.toStringAsFixed(1)} °C',
          c.setMinSpan,
        ),
        _Param(
          'Spare room below a narrow scene',
          p.spanBelow * 100,
          0,
          50,
          (double v) => '${v.toStringAsFixed(0)} %',
          (double v) => set(p.copyWith(spanBelow: v / 100)),
        ),
        const Divider(),
        _heading(context, 'Scale motion'),
        _Param(
          'Time to grow',
          p.tauGrow,
          0.05,
          3,
          (double v) => '${v.toStringAsFixed(2)} s',
          (double v) => set(p.copyWith(tauGrow: v)),
        ),
        _Param(
          'Time to shrink',
          p.tauShrink,
          0.05,
          5,
          (double v) => '${v.toStringAsFixed(2)} s',
          (double v) => set(p.copyWith(tauShrink: v)),
        ),
        _Param(
          'Deadband',
          p.deadband,
          0,
          2,
          (double v) => '${v.toStringAsFixed(2)} °C',
          (double v) => set(p.copyWith(deadband: v)),
        ),
        const Divider(),
        _heading(context, 'Printed numbers'),
        _Param(
          'Readouts (hottest, coldest, centre, points)',
          p.readoutRate,
          0.5,
          25,
          (double v) => '${v.toStringAsFixed(1)} per s',
          (double v) => set(p.copyWith(readoutRate: v)),
        ),
        _Param(
          'Colour bar',
          p.scaleRate,
          0.5,
          25,
          (double v) => '${v.toStringAsFixed(1)} per s',
          (double v) => set(p.copyWith(scaleRate: v)),
        ),
      ],
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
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
      if (s != null) 'Readout      ${f(c.printedMin)} … ${f(c.printedMax)}',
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
