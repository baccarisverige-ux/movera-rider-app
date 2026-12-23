// Point 18: the one rule for the Google logo on a sheet: Google's free space
// under it, still map, and the switch.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';

void main() {
  tearDown(() {
    LogoOverSheet.enabled = true;
    LogoOverSheet.web = false;
  });

  test('phones: 5 free under the logo at every height of the sheet, the same '
      'padding over and under', () {
    for (final height in [568.0, 844.0, 932.0]) {
      for (var sheet = 0.0; sheet <= height; sheet += 7) {
        final pad = LogoOverSheet.padding(sheet, height);
        final lift = LogoOverSheet.lift(sheet, height);
        expect(pad.top, pad.bottom);
        expect(pad.bottom + lift, closeTo(sheet + 5, 0.001));
        expect(height - pad.vertical, greaterThanOrEqualTo(48 - 0.001));
      }
    }
  });

  test('a still pin: the room above lets the logo stand on the highest '
      'sheet', () {
    for (final height in [568.0, 640.0, 844.0]) {
      final highest = height * 0.72;
      final box = height + LogoOverSheet.roomAbove(height, highest);
      final pad = LogoOverSheet.padding(highest, box, fixedLift: 0);
      expect(pad.bottom, closeTo(highest + 5, 0.001));
    }
  });

  test('the numbers of the logo per platform', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(LogoOverSheet.under + LogoOverSheet.ownUnder, 6);
      expect(LogoOverSheet.ownLeft, 5);
      expect(LogoOverSheet.logoMiddle, closeTo(16.65, 0.001));
      expect(LogoOverSheet.padding(200, 844).bottom, 200);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    LogoOverSheet.web = true;
    expect(LogoOverSheet.logoMiddle, 18);
  });

  test('the web: the box never moves', () {
    LogoOverSheet.web = true;
    expect(LogoOverSheet.lift(700, 844), 0);
    expect(LogoOverSheet.roomAbove(568, 409), 0);
    expect(LogoOverSheet.padding(700, 844), const EdgeInsets.only(bottom: 705));
  });

  testWidgets('a screen may ask for room beside the logo; the centre '
      'stays', (t) async {
    late ValueListenable<EdgeInsets> padding;
    await t.pumpWidget(
      LogoOverSheet(
        height: 600,
        covered: () => 200,
        beside: 16,
        builder: (_, p) {
          padding = p;
          return const SizedBox.expand();
        },
      ),
    );
    expect(padding.value, const EdgeInsets.fromLTRB(16, 205, 16, 205));
  });

  test('switched off: the map is as before', () {
    LogoOverSheet.enabled = false;
    for (final web in [false, true]) {
      LogoOverSheet.web = web;
      expect(LogoOverSheet.padding(300, 844), EdgeInsets.zero);
      expect(LogoOverSheet.lift(700, 844), 0);
      expect(LogoOverSheet.roomAbove(568, 409), 0);
      expect(LogoOverSheet.legalRoom, 0);
    }
  });
}
