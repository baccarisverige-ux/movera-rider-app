// Choose a ride in the rider look (New rider design (owner 2027-01-02)): the white
// sheet, the rows with soft lines, the black line round the chosen one. Sizes, stops and
// the push are checked where they always were (test/ride_selection).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

const _ids = ['economy', 'comfort', 'xl', 'premium', 'electric'];
const _names = {
  'economy': 'Movera',
  'comfort': 'Comfort',
  'xl': 'Movera XL',
  'premium': 'Premium',
  'electric': 'Electric',
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
  });
  tearDown(() {
    v38UnpinClock();
    debugDisableShadows = true;
  });

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(402, 874),
    double text = 1,
    bool notes = false,
  }) async {
    debugDisableShadows = false;
    final tall = size.height > 600;
    await pumpV38(
      tester,
      size: size,
      top: tall ? 59 : 20,
      bottom: tall ? 34 : 0,
      language: language,
      textScale: text,
      // The harness's own rides carry a description.
      ids: notes ? null : _ids,
      names: notes ? const {} : _names,
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    await precacheDrawings(tester);
    await precacheShownImages(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await v38Close(tester);
    debugDisableShadows = true;
  }

  for (final (name, language, size, text) in const [
    ('en', 'en', Size(402, 874), 1.0),
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('large_text', 'en', Size(402, 874), 1.6),
    ('320', 'fr', Size(320, 568), 1.0),
  ]) {
    testWidgets('Choose a ride, $name', (tester) async {
      await open(tester, language: language, size: size, text: text);
      for (final stop in ['low', 'middle', 'full']) {
        await v38JumpTo(tester, stop);
        await v38Frames(tester, 25);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(v38Shot),
          matchesGoldenFile('goldens/ride_${name}_$stop.png'),
        );
      }
      await close(tester);
    });
  }

  testWidgets('white from the sheet top at every stop, it stands still '
      'while the list scrolls', (tester) async {
    await open(tester);
    Future<void> look(String when) async {
      final top = 874 - v38SheetPixels(tester);
      final at = await paintedPixels(tester);
      for (final dy in [1.0, 11.0]) {
        final y = (top + dy).ceilToDouble();
        expect(
          at(60, y),
          isPaint(Colors.white),
          reason: '$when, $dy under the edge',
        );
      }
    }

    for (final stop in ['low', 'middle', 'full']) {
      await v38JumpTo(tester, stop);
      await look(stop);
    }
    await tester.drag(
      find.byKey(const ValueKey('select-ride-list')),
      const Offset(0, -160),
    );
    await v38Frames(tester, 30);
    await look('scrolled');
    await close(tester);
  });

  testWidgets('the push: no card lies over the words of another car', (
    tester,
  ) async {
    await open(tester, notes: true);
    await v38JumpTo(tester, 'full');
    // The fourth car stands whole on the screen: nothing scrolls first.
    const ids = ['economy', 'comfort', 'priority', 'xl'];
    await tester.tap(find.byKey(const ValueKey('select-ride-tile-xl')).first);
    await v38Frames(tester, 60);
    expect(v38ChosenId(tester), 'xl');
    Rect part(String name) => tester.getRect(
      find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byKey(ValueKey(name), skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    );
    // New rider design (owner 2027-01-02): the room of a description opens and closes
    // between the middle stop and full; the words end where it ends.
    Rect room(String id) => part('select-ride-note-reveal-$id');
    Rect note(String id) {
      final words = part('select-ride-note-$id');
      return Rect.fromLTRB(words.left, words.top, words.right, room(id).bottom);
    }

    Rect title(String id) => tester.getRect(
      find
          .descendant(
            of: find.byKey(const ValueKey('select-ride-list')),
            matching: find.byKey(
              ValueKey('select-ride-title-$id'),
              skipOffstage: false,
            ),
            skipOffstage: false,
          )
          .first,
    );
    final apart = title(ids[1]).top - note(ids[0]).bottom;
    expect(apart, greaterThan(24));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('select-ride-sheet-handle'))),
    );
    final whole = room(ids[0]).height;
    var looked = 0;
    var read = 0;
    for (var i = 0; i < 24; i++) {
      await gesture.moveBy(const Offset(0, 18));
      await v38Frames(tester, 2);
      final list = tester.getRect(
        find.byKey(const ValueKey('select-ride-list-stack')),
      );
      final footer = tester
          .getRect(find.byKey(const ValueKey('select-ride-pay-line')))
          .top;
      final at = await paintedPixels(tester);
      for (final (upper, lower) in [(ids[0], ids[1]), (ids[1], ids[2])]) {
        final words = note(upper);
        final next = title(lower);
        if (words.top < list.top + 2 || next.bottom > footer) continue;
        // Owner 2026-12-25: they never come together, the space stays.
        looked++;
        expect(next.top - words.bottom, closeTo(apart, 0.5));
        if (room(upper).height < whole - 0.5) continue; // it fades
        read++;
        // The darkest point of the line is still the words' own grey.
        var darkest = 1.0;
        for (var y = words.top; y < words.bottom; y++) {
          for (var x = words.left; x < words.left + 40; x++) {
            final light = at(x, y).computeLuminance();
            if (light < darkest) darkest = light;
          }
        }
        expect(darkest, lessThan(.35), reason: '$upper at step $i');
      }
      if (i == 15) {
        await expectLater(
          find.byKey(v38Shot),
          matchesGoldenFile('goldens/ride_push.png'),
        );
      }
    }
    expect(looked, greaterThan(4));
    expect(read, greaterThan(1));
    await gesture.up();
    await v38Frames(tester, 40);
    await close(tester);
  });
}
