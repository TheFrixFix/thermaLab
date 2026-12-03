// Vendor commands for InfiRay Tiny1-C modules (P2 Pro, Topdon TC001).
//
// From P2Pro-Viewer (https://github.com/LeoDJ/P2Pro-Viewer) and InfiRay's
// SDK: commands are vendor control transfers (request 0x45 out, 0x44 in,
// value 0x78) addressed through wIndex; after each command the module is
// polled until it reports ready.

import 'dart:typed_data';

/// Sends one USB control transfer; returns the data read for IN requests.
typedef ControlTransfer =
    Uint8List Function({
      required int requestType,
      required int request,
      required int value,
      required int index,
      Uint8List? data,
      int length,
      int timeoutMs,
    });

abstract final class Tiny1cCmd {
  static const int set = 0x4000;
  static const int propImageParams = 0x8314;
  static const int propTpdParams = 0x8514;

  /// Automatic shutter properties; parameter 0 switches it off (0) or on (1).
  static const int propAutoShutter = 0x8214;

  /// Short command: click the shutter and update the flat-field correction
  /// (parameter 0).
  static const int oocBUpdate = 0xC10D;
}

/// Parameters of [Tiny1cCmd.propTpdParams].
abstract final class Tiny1cTpd {
  /// 1 = high gain (normal range), 0 = low gain (high temperature range).
  static const int gainSelect = 5;
}

/// Camera properties with a value in physical units. The measurement
/// parameters feed the camera's own temperature calculation; the
/// processing levels belong to its image pipeline (0 = off).
enum Tiny1cProp {
  /// Metres, 1/128 m steps.
  distance(Tiny1cCmd.propTpdParams, 0),

  /// °C, sent in whole kelvin.
  reflectedTemp(Tiny1cCmd.propTpdParams, 1),

  /// °C, sent in whole kelvin.
  airTemp(Tiny1cCmd.propTpdParams, 2),

  /// 0.01..1, 1/128 steps.
  emissivity(Tiny1cCmd.propTpdParams, 3),

  /// Atmospheric transmission 0.01..1, 1/128 steps.
  transmittance(Tiny1cCmd.propTpdParams, 4),

  /// Noise reduction over time, level 0..3.
  tnr(Tiny1cCmd.propImageParams, 0),

  /// Noise reduction within a frame, level 0..3.
  snr(Tiny1cCmd.propImageParams, 1),

  /// Detail enhancement, level 0..4.
  dde(Tiny1cCmd.propImageParams, 2);

  const Tiny1cProp(this.command, this.param);

  final int command;
  final int param;

  int toRaw(double v) => switch (this) {
    emissivity || transmittance => (v * 128).round().clamp(1, 128),
    distance => (v * 128).round().clamp(0, 25600),
    reflectedTemp || airTemp => (v + 273.15).round(),
    _ => v.round(),
  };

  double fromRaw(int raw) => switch (this) {
    emissivity || transmittance || distance => raw / 128,
    reflectedTemp || airTemp => raw - 273.15,
    _ => raw.toDouble(),
  };
}

class Tiny1cCommands {
  Tiny1cCommands(this.transfer);

  final ControlTransfer transfer;

  /// Commands run one after another: each is several transfers plus
  /// polling, and two interleaved would corrupt each other.
  Future<void> _last = Future<void>.value();

  Future<T> _serial<T>(Future<T> Function() op) {
    final Future<T> result = _last.then((_) => op());
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  bool _ready() {
    final Uint8List r = transfer(
      requestType: 0xC1,
      request: 0x44,
      value: 0x78,
      index: 0x200,
      length: 1,
    );
    if (r.isEmpty) return false;
    if (r[0] & 0xFC != 0) {
      throw StateError('camera reports error 0x${r[0].toRadixString(16)}');
    }
    return r[0] & 0x03 == 0;
  }

  Future<void> _waitReady({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final Stopwatch sw = Stopwatch()..start();
    while (!_ready()) {
      if (sw.elapsed > timeout) throw StateError('camera not ready');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Both halves of a long command; [readLength] > 0 asks for an answer.
  void _longCommand(int cmd, int param, int value, int readLength) {
    final ByteData d1 = ByteData(8)
      ..setUint16(0, cmd, Endian.little)
      ..setUint16(2, param, Endian.big)
      ..setUint32(4, value, Endian.big);
    final ByteData d2 = ByteData(8)..setUint8(7, readLength);
    transfer(
      requestType: 0x41,
      request: 0x45,
      value: 0x78,
      index: 0x9d00,
      data: d1.buffer.asUint8List(),
    );
    transfer(
      requestType: 0x41,
      request: 0x45,
      value: 0x78,
      index: 0x1d08,
      data: d2.buffer.asUint8List(),
    );
  }

  /// "Long command write": command code, parameter and value.
  Future<void> longWrite(int cmd, int param, int value) => _serial(() async {
    _longCommand(cmd, param, value, 0);
    await _waitReady();
  });

  /// "Long command read": the 16-bit value of [param].
  Future<int> longRead(int cmd, int param) => _serial(() async {
    _longCommand(cmd, param, 0, 2);
    await _waitReady();
    final Uint8List r = transfer(
      requestType: 0xC1,
      request: 0x44,
      value: 0x78,
      index: 0x1d10,
      length: 2,
    );
    if (r.length < 2) throw StateError('short answer from camera');
    return r[0] << 8 | r[1];
  });

  Future<void> write(Tiny1cProp p, double value) =>
      longWrite(p.command | Tiny1cCmd.set, p.param, p.toRaw(value));

  Future<double> read(Tiny1cProp p) async =>
      p.fromRaw(await longRead(p.command, p.param));

  /// "Short command write": command code plus one parameter byte, padded to
  /// 8 bytes and written in a single transfer.
  Future<void> shortWrite(int cmd, int param, {Duration? timeout}) =>
      _serial(() async {
        final ByteData d = ByteData(8)
          ..setUint16(0, cmd, Endian.little)
          ..setUint8(2, param);
        transfer(
          requestType: 0x41,
          request: 0x45,
          value: 0x78,
          index: 0x1d00,
          data: d.buffer.asUint8List(),
        );
        await _waitReady(timeout: timeout ?? const Duration(seconds: 2));
      });

  /// Clicks the shutter: the module closes it, recalibrates and opens it
  /// again. The picture freezes for about half a second meanwhile.
  Future<void> triggerShutter() =>
      shortWrite(Tiny1cCmd.oocBUpdate, 0, timeout: const Duration(seconds: 3));

  /// Lets the module click its shutter on its own (on by default).
  Future<void> setAutoShutter(bool on) =>
      longWrite(Tiny1cCmd.propAutoShutter | Tiny1cCmd.set, 0, on ? 1 : 0);

  /// High gain = normal range (about -20..150 °C), low gain = high range.
  Future<void> setHighGain(bool high) => longWrite(
    Tiny1cCmd.propTpdParams | Tiny1cCmd.set,
    Tiny1cTpd.gainSelect,
    high ? 1 : 0,
  );
}
