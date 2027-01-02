// NEW RIDER DESIGN (owner 2027-01-02), section 5: Choose a ride, measured on
// his pictures 07 (down), 08 (middle) and 08b (up).
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ride_selection/choose_ride_v38_harness.dart';
import '../../ride_selection/r5/r5_harness.dart';
import '../../ride_selection/real_fonts.dart';
import 'design_phone.dart';

const _ids = ['economy', 'comfort', 'xl', 'premium', 'electric'];

Future<void> _open(WidgetTester t) async {
  await pumpV38(
    t,
    top: 59,
    ids: _ids,
    names: const {
      'economy': 'Movera',
      'comfort': 'Comfort',
      'xl': 'Movera XL',
      'premium': 'Premium',
      'electric': 'Electric',
    },
    notes: const {
      'economy': 'Affordable and convenient rides',
      'comfort': 'Newer cars with extra legroom',
      'xl': 'Cars for larger groups (6 people)',
      'premium': 'Premium cars with top-rated drivers',
      'electric': 'Quiet and fossil-free cars',
    },
    pickupAddress: 'Exempelgatan 1, Stockholm',
    destinationAddress: 'Exempelgatan 9, Stockholm',
    onAddStop: () {},
  );
  t.view
    ..devicePixelRatio = 3
    ..physicalSize = const Size(402, 874) * 3
    ..padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3)
    ..viewPadding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
  await v38Frames(t, 10);
  for (final image in find.byType(Image).evaluate().toList()) {
    await t.runAsync(() => precacheImage((image.widget as Image).image, image));
  }
  await v38Frames(t, 5);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    v38PinClock();
    // As in his pictures: the Business profile.
    SharedPreferences.setMockInitialValues({'movera_payment_business': true});
  });
  tearDown(v38UnpinClock);

  testWidgets('Choose a ride as the three pictures', (t) async {
    await _open(t);
    for (final (stop, name) in [
      ('low', '07-category'),
      ('middle', '08-category-middle'),
      ('full', '08b-category-full'),
    ]) {
      await v38JumpTo(t, stop);
      await designPicture(t, name);
    }
    await v38Close(t);
  });

  testWidgets('his film: down, middle, up and back', (t) async {
    await _open(t);
    await v38JumpTo(t, 'low');
    for (final (name, up) in [
      ('1-low-middle', true),
      ('2-middle-full', true),
      ('3-full-middle', false),
      ('4-middle-low', false),
    ]) {
      await t.fling(
        find.byKey(const ValueKey('select-ride-grabber')),
        Offset(0, up ? -60 : 60),
        900,
        warnIfMissed: false,
      );
      await designFilm(t, 'category-film/$name', 50, (_) async {});
      await v38Frames(t, 80);
    }
    await v38Close(t);
  });

  for (final (language, text) in [('fr', 1.0), ('sv', 2.0), ('en', 2.0)]) {
    testWidgets('320 wide, $language, text x$text: the minutes in the top box '
        'are never cut off', (t) async {
      await pumpV38(
        t,
        size: const Size(320, 568),
        top: 20,
        language: language,
        textScale: text,
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      final line = find.byKey(
        const ValueKey('select-ride-top-bar-pickup-line'),
      );
      expect(t.widget<Text>(line).data, contains('6 min'));
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(of: line, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      final box = t.getRect(
        find.byKey(const ValueKey('select-ride-top-bar-field')),
      );
      final drawn = t.getRect(line);
      expect(drawn.left, greaterThanOrEqualTo(box.left - .01));
      expect(drawn.right, lessThanOrEqualTo(box.right + .01));
      await v38Close(t);
    });
  }
}
