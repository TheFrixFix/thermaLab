import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:t2s_thermal/probe/view_settings.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  ViewSettings make() =>
      ViewSettings(notify: () {}, setAutoShutter: (bool _) async {});

  test('a lower end above the upper end stops just below it', () async {
    final ViewSettings v = make()
      ..fixedMin = 15
      ..fixedMax = 40;
    await v.apply('fixedMin', 60);
    expect(v.fixedMin, lessThan(v.fixedMax));
    expect(v.fixedMax, 40);
  });

  test('an upper end below the lower end stops just above it', () async {
    final ViewSettings v = make()
      ..fixedMin = 15
      ..fixedMax = 40;
    await v.apply('fixedMax', -5);
    expect(v.fixedMax, greaterThan(v.fixedMin));
    expect(v.fixedMin, 15);
  });

  test('ends stay within the limits; negative temperatures are fine', () async {
    final ViewSettings v = make()
      ..fixedMin = 15
      ..fixedMax = 40;
    await v.apply('fixedMin', -10);
    expect(v.fixedMin, -10);
    await v.apply('fixedMin', -500);
    expect(v.fixedMin, ViewSettings.fixedLimitLow);
    await v.apply('fixedMax', 9999);
    expect(v.fixedMax, ViewSettings.fixedLimitHigh);
    await v.apply('fixedMax', double.nan);
    expect(v.fixedMax, ViewSettings.fixedLimitHigh);
  });
}
