import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// Development tool: records complete frames for offline analysis with
// tools/agc_analysis.py. A recording is a folder:
//
//   info.json   frame layout, camera, app palette and settings
//   frames.bin  every saved frame exactly as received, back to back
//   temps.bin   the app's per-pixel temperatures of the same frames,
//               int16 little-endian in 1/50 °C, -32768 = no value
//   frames.csv  one line per saved frame: time, app scale, readouts,
//               marker positions
//
// Frames are large (about 300 KB with temperatures), so the recorder keeps
// at most [maxFps] frames per second.

/// What the recorder needs from one processed frame.
class RawFrame {
  const RawFrame({
    required this.rawBytes,
    required this.temps,
    required this.scaleLow,
    required this.scaleHigh,
    required this.readMin,
    required this.readMax,
    required this.readCentre,
    required this.hot,
    required this.cold,
    required this.showsCameraPicture,
  });

  final Uint8List rawBytes;
  final Int16List temps;
  final double scaleLow;
  final double scaleHigh;
  final double readMin;
  final double readMax;
  final double readCentre;
  final (double, double)? hot;
  final (double, double)? cold;
  final bool showsCameraPicture;
}

class RawRecorder {
  final Stopwatch _clock = Stopwatch();
  IOSink? _frames;
  IOSink? _temps;
  IOSink? _csv;
  Directory? folder;
  int _rawLength = 0;
  int _tempLength = 0;
  double _lastSaved = -1;
  Map<String, Object?> _info = <String, Object?>{};

  /// Frames saved, and frames skipped because their size changed.
  int rows = 0;
  int skipped = 0;
  int bytes = 0;

  /// Most frames saved per second; 0 keeps every frame.
  double maxFps = 10;

  bool get recording => _clock.isRunning;
  double get seconds => _clock.elapsedMilliseconds / 1000;

  /// Starts a recording in a new folder below [parent]. [info] describes
  /// the camera and settings; the frame layout is added from the first
  /// frame.
  Future<void> start(Directory parent, Map<String, Object?> info) async {
    final DateTime now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final Directory dir = Directory(
      '${parent.path}/raw_${now.year}${two(now.month)}${two(now.day)}_'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}',
    );
    await dir.create(recursive: true);
    folder = dir;
    _info = <String, Object?>{
      'format': 1,
      'started': now.toIso8601String(),
      'maxFps': maxFps,
      ...info,
    };
    _frames = File('${dir.path}/frames.bin').openWrite();
    _temps = File('${dir.path}/temps.bin').openWrite();
    _csv = File('${dir.path}/frames.csv').openWrite()
      ..writeln(
        'i,t_s,scale_low,scale_high,read_min,read_max,read_centre,'
        'hot_x,hot_y,cold_x,cold_y,shows_camera_picture',
      );
    _rawLength = 0;
    _tempLength = 0;
    _lastSaved = -1;
    rows = 0;
    skipped = 0;
    bytes = 0;
    _clock
      ..reset()
      ..start();
  }

  /// Saves [f] unless the rate limit says to skip it. [layout] (frame and
  /// image size, camera family) is stored with the first frame.
  void add(RawFrame f, Map<String, Object?> Function() layout) {
    if (!recording) return;
    final double t = seconds;
    if (maxFps > 0 && _lastSaved >= 0 && t - _lastSaved < 1 / maxFps - 0.005) {
      return;
    }
    if (rows == 0) {
      _rawLength = f.rawBytes.length;
      _tempLength = f.temps.length;
      _info = <String, Object?>{
        ..._info,
        ...layout(),
        'rawFrameBytes': _rawLength,
        'tempValues': _tempLength,
      };
    } else if (f.rawBytes.length != _rawLength ||
        f.temps.length != _tempLength) {
      skipped++;
      return;
    }
    _lastSaved = t;
    _frames!.add(f.rawBytes);
    _temps!.add(
      f.temps.buffer.asUint8List(f.temps.offsetInBytes, f.temps.lengthInBytes),
    );
    String n(double? v) => v == null || v.isNaN ? '' : v.toStringAsFixed(3);
    _csv!.writeln(
      <String>[
        '$rows',
        t.toStringAsFixed(4),
        n(f.scaleLow),
        n(f.scaleHigh),
        n(f.readMin),
        n(f.readMax),
        n(f.readCentre),
        n(f.hot?.$1),
        n(f.hot?.$2),
        n(f.cold?.$1),
        n(f.cold?.$2),
        f.showsCameraPicture ? '1' : '0',
      ].join(','),
    );
    rows++;
    bytes += f.rawBytes.length + f.temps.lengthInBytes;
  }

  /// Finishes the files and writes info.json. Returns the folder.
  Future<Directory> stop() async {
    _clock.stop();
    final Directory dir = folder!;
    for (final IOSink? s in <IOSink?>[_frames, _temps, _csv]) {
      await s?.flush();
      await s?.close();
    }
    _frames = _temps = _csv = null;
    _info = <String, Object?>{
      ..._info,
      'frames': rows,
      'skippedFrames': skipped,
      'seconds': seconds,
    };
    await File(
      '${dir.path}/info.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(_info));
    return dir;
  }
}
