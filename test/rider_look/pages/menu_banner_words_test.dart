// Owner 2027-01-02 ("New rider design", section 10): the menu's top is his own
// picture of the road. "Plan your evening", the line under it and the button
// have no place on it any more (before, owner 2026-12-27 plan B, they were
// real text on the evening banner). What the button did, Later does.
import 'dart:io';
import 'dart:ui' as ui;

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

  test('the picture: the road with a green pin at its start and a red one at '
      'its end, white at the lower end', () async {
    final bytes = File(MenuBanner.asset).readAsBytesSync();
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    expect((image.width, image.height), (1206, 690));
    final data = (await image.toByteData())!;
    (int, int, int) at(int x, int y) {
      final i = (y * image.width + x) * 4;
      return (data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
    }

    final (gr, gg, gb) = at(137, 215);
    expect(gg, greaterThan(gr + 60), reason: '${at(137, 215)}');
    expect(gg, greaterThan(gb + 30), reason: '${at(137, 215)}');
    final (rr, rg, _) = at(1020, 335);
    expect(rr, greaterThan(rg + 100), reason: '${at(1020, 335)}');
    for (var x = 0; x < 1206; x += 60) {
      expect(at(x, 689), (255, 255, 255));
    }
  });

  for (final language in const ['en', 'fr', 'sv']) {
    testWidgets('$language: no words and no button on the road', (t) async {
      await pumpLook(t, page, language: language, inset: _inset);
      final l = L10n.current;
      for (final words in [
        l.menuBannerTitle,
        l.menuBannerBody,
        l.scheduleARide,
      ]) {
        expect(find.text(words), findsNothing);
      }
      expect(find.byKey(const ValueKey('menu-banner-schedule')), findsNothing);
      final road = t.getRect(find.byKey(const ValueKey('menu-banner-picture')));
      for (final e in find.byType(Text).evaluate()) {
        final r = t.getRect(find.byWidget(e.widget));
        // Where to's own words stand in its box over the road's end.
        expect(
          r.top,
          greaterThan(MenuBanner.fieldTop(road.width)),
          reason: '${(e.widget as Text).data}',
        );
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the back arrow stands free of Where to, also at 320 pt', (
    t,
  ) async {
    for (final width in [402.0, 320.0]) {
      await pumpLook(t, page, language: 'fr', inset: _inset, width: width);
      final arrow = t.getRect(find.byType(RiderBackMark));
      expect(arrow.bottom, lessThan(MenuBanner.fieldTop(width)));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Later: a touch of at least 44, heard as one button, leaves the '
      'menu for Later', (t) async {
    await pumpLook(t, page, inset: _inset);
    final later = find.byKey(const ValueKey('menu-later-square'));
    final handle = t.ensureSemantics();
    expect(
      t.getSemantics(find.bySemanticsLabel(L10n.current.scheduleForLaterChip)),
      isSemantics(
        label: L10n.current.scheduleForLaterChip,
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
    expect(t.getSize(later).height, greaterThanOrEqualTo(44));
    expect(t.getSize(later).width, greaterThanOrEqualTo(44));
    await t.tap(later);
    await t.pump();
    expect(asked, ['later']);
  });
}
