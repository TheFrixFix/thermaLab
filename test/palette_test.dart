import 'package:flutter_test/flutter_test.dart';
import 'package:t2s_thermal/render/palette.dart';

void main() {
  test('paletteIndex is linear between the ends and clamped outside', () {
    expect(paletteIndex(20, 20, 30), 0);
    expect(paletteIndex(30, 20, 30), 255);
    expect(paletteIndex(25, 20, 30), 128);
    expect(paletteIndex(10, 20, 30), 0);
    expect(paletteIndex(40, 20, 30), 255);
    expect(paletteIndex(double.nan, 20, 30), 0);
  });

  test('scale gradient spans the palette when labels match the picture', () {
    final List<int> g = scaleGradient(
      labelLow: 20,
      labelHigh: 30,
      low: 20,
      high: 30,
    );
    expect(g.first, 255);
    expect(g.last, 0);
    for (int i = 1; i < g.length; i++) {
      expect(g[i], lessThanOrEqualTo(g[i - 1]));
    }
  });

  test('scale gradient shows the picture colour of each printed number', () {
    // Picture already widened to 20..37 while the printed ends still read
    // 20..30: the top of the scale gets the colour 30 °C has in the picture,
    // not the palette's hottest colour.
    final List<int> g = scaleGradient(
      labelLow: 20,
      labelHigh: 30,
      low: 20,
      high: 37,
    );
    expect(g.first, paletteIndex(30, 20, 37));
    expect(g.first, lessThan(255));
    expect(g.last, 0);
  });
}
