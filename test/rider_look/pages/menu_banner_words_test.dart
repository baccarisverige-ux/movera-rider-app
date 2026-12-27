// Owner 2026-12-27 via the boss (plan B): the banner's words are real text
// in each language, no longer baked into the picture. Keys menuBannerTitle
// and menuBannerBody, the button scheduleARide. Same look, size and place as
// the words were in the picture (measured on it, 3 px per pt at 402 pt), and
// they scale with the picture, so the 320 pt rule (the back arrow never
// touches the title) still holds.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/menu_fixed_search.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../../ride_selection/real_fonts.dart';
import 'menu_look_test.dart' show menuRider;
import 'page_look.dart';

const _inset = 62.0;

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  final asked = <String>[];
  final page = LookPage(
    'menu',
    () => RiderMenuPage(
      onStartBooking: () => asked.add('where to'),
      onSchedule: () => asked.add('later'),
    ),
    before: menuRider,
  );
  setUp(asked.clear);

  Finder title() => find.text(L10n.current.menuBannerTitle);
  Finder body() => find.text(L10n.current.menuBannerBody);
  // The pill: the box round the button's words.
  Finder button() => find
      .ancestor(
        of: find.text(L10n.current.scheduleARide),
        matching: find.byType(Container),
      )
      .first;

  bool near(Color a, Color b, [double by = 6]) =>
      ((a.r - b.r).abs() * 255) <= by &&
      ((a.g - b.g).abs() * 255) <= by &&
      ((a.b - b.b).abs() * 255) <= by;

  test('the picture has no words and no button left in it', () async {
    final bytes = File(MenuBanner.asset).readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    expect((image.width, image.height), (1206, 720));
    final data = (await image.toByteData())!;
    var darkest = 255;
    for (var y = 200; y < 535; y++) {
      for (var x = 65; x < 480; x++) {
        final i = (y * image.width + x) * 4;
        final low = [
          data.getUint8(i),
          data.getUint8(i + 1),
          data.getUint8(i + 2),
        ].reduce((a, b) => a < b ? a : b);
        if (low < darkest) darkest = low;
      }
    }
    // Only the light ground: no dark word, no blue button.
    expect(darkest, greaterThan(200));
  });

  for (final language in const ['en', 'fr', 'sv']) {
    testWidgets('$language: the words are real text from the translations', (
      t,
    ) async {
      await pumpLook(t, page, language: language, inset: _inset);
      final l = L10n.current;
      expect(title(), findsOneWidget);
      expect(body(), findsOneWidget);
      expect(
        find.descendant(of: button(), matching: find.text(l.scheduleARide)),
        findsOneWidget,
      );
      // Left of the car and above the sheet.
      for (final f in [title(), body(), button()]) {
        expect(t.getRect(f).right, lessThan(545 / 3), reason: '$f');
      }
      expect(
        t.getRect(button()).bottom,
        lessThan(MenuBanner.sheetTop(_inset, 402) - 4),
      );
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('en at 402 pt: the same place, size and colours as in the '
      'picture', (t) async {
    await pumpLook(t, page, inset: _inset);
    const top = 30.0; // the picture's top at a bar of 62
    final at = await readPixels(t);
    // The title: its first capital's top at 211 px, the left at 75 px.
    int? firstDark;
    // Right of the back arrow.
    for (var y = top + 60; y < top + 120 && firstDark == null; y += .5) {
      for (var x = 30.0; x < 140; x += .5) {
        if (near(at(x, y), const Color(0xFF1F2639), 40)) {
          firstDark = (y * 2).round();
          break;
        }
      }
    }
    expect(firstDark! / 2, closeTo(top + 211 / 3, 1.2));
    expect(t.getRect(title()).left, closeTo(75 / 3, 1.5));
    expect(t.getRect(body()).left, closeTo(75 / 3, 1.5));
    // The pill: 72..349 x 460..524 px, its blue.
    final pill = t.getRect(button());
    expect(pill.left, closeTo(72 / 3, 1.5));
    expect(pill.top, closeTo(top + 460 / 3, 1.5));
    expect(pill.width, closeTo(277 / 3, 3));
    expect(pill.height, closeTo(64 / 3, 1.2));
    expect(
      near(at(pill.left + 4, pill.center.dy), const Color(0xFF5056E8), 8),
      isTrue,
      reason: '${at(pill.left + 4, pill.center.dy)}',
    );
    final style = t.widget<Text>(title()).style!;
    expect(style.fontWeight, FontWeight.w700);
    expect(style.color, const Color(0xFF1F2639));
  });

  testWidgets('the button\'s words: white on #5056E8, at least 4.5 : 1, on '
      'their own pixels at 3 px per pt (as an iPhone paints them)', (t) async {
    await pumpLook(t, page, inset: _inset);
    final words = t.getRect(
      find.descendant(of: button(), matching: find.byType(Text)),
    );
    final counts = <int, int>{};
    late int width;
    await t.runAsync(() async {
      final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
      final image = await layer.toImage(words, pixelRatio: 3);
      width = image.width;
      final data = (await image.toByteData())!;
      for (var i = 0; i < data.lengthInBytes; i += 4) {
        final c = data.getUint32(i);
        counts[c] = (counts[c] ?? 0) + 1;
      }
    });
    expect(width, greaterThan(100));
    Color colour(int c) =>
        Color.fromARGB(c & 0xFF, c >> 24 & 0xFF, c >> 16 & 0xFF, c >> 8 & 0xFF);
    // The same reading as Flutter's check: the most frequent colour above
    // and below the mean luminance.
    var sum = 0.0;
    var n = 0;
    counts.forEach((c, k) {
      sum += colour(c).computeLuminance() * k;
      n += k;
    });
    final mean = sum / n;
    int? light, dark;
    counts.forEach((c, k) {
      final l = colour(c).computeLuminance();
      if (l < mean) {
        if (dark == null || k > counts[dark]!) dark = c;
      } else if (light == null || k > counts[light]!) {
        light = c;
      }
    });
    expect(colour(light!), Colors.white);
    expect(colour(dark!), const Color(0xFF5056E8));
    final ratio =
        (colour(light!).computeLuminance() + .05) /
        (colour(dark!).computeLuminance() + .05);
    expect(ratio, greaterThanOrEqualTo(4.5));
  });

  testWidgets('320 pt, fr: the back arrow never touches the title', (t) async {
    await pumpLook(t, page, language: 'fr', inset: _inset, width: 320);
    final arrow = t.getRect(find.byType(RiderBackMark));
    expect(arrow.bottom, lessThan(t.getRect(title()).top + 4));
    expect(t.takeException(), isNull);
  });

  testWidgets('the button leaves the menu for Later; heard as one button', (
    t,
  ) async {
    await pumpLook(t, page, inset: _inset);
    final handle = t.ensureSemantics();
    expect(
      t.getSemantics(find.byKey(const ValueKey('menu-banner-schedule'))),
      matchesSemantics(
        label: L10n.current.scheduleARide,
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
    final r = t.getRect(find.byKey(const ValueKey('menu-banner-schedule')));
    expect(r.height, greaterThanOrEqualTo(44));
    await t.tap(button());
    await t.pump();
    expect(asked, ['later']);
  });
}
