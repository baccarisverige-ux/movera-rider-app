// Owner (APPROVED-menu-page-2.png, APPROVED-menu-scroll-animation.mp4, T11):
// the menu page opens with the owner's banner at the top and a white sheet
// with round top corners and a small handle over it. Where to is the home-3
// bar (grey, a white Later square). On scroll the sheet slides over the
// banner, which moves slower and fades to white; the corners and the handle
// melt away; Where to stays under the phone's bar and the list goes under it
// with a soft shadow. A pull down at the top stretches the banner a little.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/menu_fixed_search.dart';
import 'package:movera_rider/features/home/presentation/menu_look.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/profile/presentation/account_look.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../../ride_selection/real_fonts.dart';
import 'menu_look_test.dart' show menuRider;
import 'page_look.dart';

/// The approved picture: an iPhone 402 wide with its bar 62 high.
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

  final field = find.byType(MenuWhereTo);
  final arrow = find.byType(RiderBackMark);
  final banner = find.byKey(const ValueKey('menu-banner-picture'));
  ScrollPosition scroll(WidgetTester t) => t
      .state<ScrollableState>(
        find.ancestor(of: field, matching: find.byType(Scrollable)).first,
      )
      .position;
  Future<void> to(WidgetTester t, double y) async {
    scroll(t).jumpTo(y);
    await t.pump();
  }

  Future<void> open(
    WidgetTester t, {
    double width = 402,
    double height = 874,
  }) => pumpLook(t, page, inset: _inset, width: width, height: height);

  bool near(Color a, Color b, [double by = 2]) =>
      ((a.r - b.r).abs() * 255) <= by &&
      ((a.g - b.g).abs() * 255) <= by &&
      ((a.b - b.b).abs() * 255) <= by;

  group('at the start, as the approved picture', () {
    testWidgets('the banner from 30 pt, full width, its first line up to the '
        'top edge', (t) async {
      await open(t);
      expect(banner, findsOneWidget);
      final r = t.getRect(banner);
      expect(r.top, closeTo(30, .01));
      expect(r.left, 0);
      expect(r.width, 402);
      expect(r.height, closeTo(402 * 720 / 1206, .01));
      final at = await readPixels(t);
      // Above the picture its first line goes on (measured on the approved
      // picture: 246 245 250 at the left, 227 226 231 at the right).
      expect(
        near(at(1, 10), const Color(0xFFF6F5FA), 3),
        isTrue,
        reason: '${at(1, 10)}',
      );
      expect(
        near(at(400, 10), const Color(0xFFE3E2E7), 3),
        isTrue,
        reason: '${at(400, 10)}',
      );
    });

    testWidgets('no name and no photo on the page', (t) async {
      await open(t);
      expect(find.byType(AccountInitials), findsNothing);
      expect(find.textContaining('Ada'), findsNothing);
    });

    testWidgets('the white sheet from 250 pt with round top corners and the '
        'small grey handle', (t) async {
      await open(t);
      expect(MenuBanner.sheetTop(_inset, 402), closeTo(250, .01));
      final at = await readPixels(t);
      expect(at(201, 251), Colors.white);
      expect(at(60, 251), Colors.white);
      // The round corner: the banner still shows at the very side.
      expect(at(1.5, 251) == Colors.white, isFalse);
      expect(at(1.5, 270), Colors.white);
      // The handle, 80 x 11 px at 3 px a point, 16 px under the sheet's top.
      expect(
        near(at(201, 257), const Color(0xFFDEE0E6), 4),
        isTrue,
        reason: '${at(201, 257)}',
      );
      expect(at(201, 262), Colors.white);
      expect(at(180, 257), Colors.white);
    });

    testWidgets('Where to is the home-3 bar: grey, 20 pt from each side, '
        '20 pt under the sheet top, a white Later square', (t) async {
      await open(t);
      final r = t.getRect(field);
      expect(r.left, 20);
      expect(r.right, 382);
      expect(r.top, closeTo(270, .01));
      expect(r.height, closeTo(176 / 3, .01));
      final at = await readPixels(t);
      expect(at(120, r.center.dy - 18), const Color(0xFFEFEEF1));
      final later = t.getRect(find.byKey(const ValueKey('menu-later-square')));
      expect(later.height, closeTo(34, 1));
      expect(later.right, closeTo(r.right - 9.5, 1.5));
      expect(at(later.left + 3, later.center.dy), Colors.white);
    });

    testWidgets('the cards are 248 248 251', (t) async {
      await open(t);
      final at = await readPixels(t);
      final wallet = t.getRect(
        find
            .ancestor(of: find.text('Wallet'), matching: find.byType(Material))
            .first,
      );
      expect(at(wallet.left + 4, wallet.center.dy), const Color(0xFFF8F8FB));
      expect(wallet.top, closeTo(340, 1));
      expect(wallet.left, 16);
      expect(wallet.right, 386);
    });

    testWidgets('the owner\'s pictures: wallet line, robot, shield, leaf', (
      t,
    ) async {
      await open(t);
      String? drawing(Widget w) => switch (w) {
        SvgPicture(bytesLoader: final SvgAssetLoader l) => l.assetName,
        Image(image: final AssetImage i) => i.assetName,
        _ => null,
      };
      final shown = {
        for (final e
            in find.byWidgetPredicate((w) => drawing(w) != null).evaluate())
          drawing(e.widget),
      };
      for (final a in const [
        'assets/images/menu/menu_banner_plan_evening.jpg',
        'assets/images/menu/menu_wallet_line.svg',
        'assets/images/menu/menu_support_robot.png',
        'assets/images/menu/menu_safety_shield.png',
        'assets/images/menu/menu_greener_leaf.png',
      ]) {
        expect(shown, contains(a));
      }
      final robot = t.getRect(find.byKey(const ValueKey('menu-support-robot')));
      expect(robot.width, closeTo(54, 1));
      expect(robot.height, closeTo(54, 1));
    });

    testWidgets('the banner\'s button leaves the menu for Later, as the Later '
        'square', (t) async {
      await open(t);
      await t.tap(find.byKey(const ValueKey('menu-banner-schedule')));
      await t.pump();
      expect(asked, ['later']);
    });
  });

  group('on scroll', () {
    testWidgets('the banner goes up at half the speed and fades to white; the '
        'arrow goes with it', (t) async {
      await open(t);
      final top = t.getRect(banner).top;
      final arrowAt = t.getCenter(arrow);
      await to(t, 40);
      expect(t.getRect(banner).top, closeTo(top - 20, .01));
      expect(t.getCenter(arrow).dy, closeTo(arrowAt.dy - 20, .01));
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      await to(t, pin);
      final at = await readPixels(t);
      for (final x in [2.0, 200.0, 399.0]) {
        expect(at(x, 20), Colors.white, reason: '$x');
      }
    });

    testWidgets('Where to goes up with the sheet, then stays 11 pt under the '
        'phone\'s bar, same size; the arrow does not stay', (t) async {
      await open(t);
      final rest = t.getRect(field);
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      expect(rest.top - pin, closeTo(_inset + 11, .01));
      expect(scroll(t).maxScrollExtent, greaterThan(pin + 100));
      await to(t, pin - 30);
      expect(
        t.getRect(field),
        rectMoreOrLessEquals(rest.shift(Offset(0, 30 - pin))),
      );
      for (final s in [pin, pin + 40, scroll(t).maxScrollExtent]) {
        await to(t, s);
        final now = t.getRect(field);
        expect(now.top, closeTo(_inset + 11, .01), reason: '$s');
        expect(now.left, 20);
        expect(now.right, 382);
        expect(now.height, closeTo(176 / 3, .01));
        expect(t.getCenter(arrow).dy, lessThan(0), reason: '$s');
      }
      await to(t, 0);
      expect(t.getRect(field), rest);
    });

    testWidgets('the corners and the handle melt away before the top', (
      t,
    ) async {
      await open(t);
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      await to(t, pin);
      final sheet = MenuBanner.sheetTop(_inset, 402) - pin;
      final at = await readPixels(t);
      expect(at(1.5, sheet + 1), Colors.white);
      expect(at(201, sheet + 7), Colors.white);
    });

    testWidgets('a soft shadow under the white top once the list goes under '
        'it; none before', (t) async {
      await open(t);
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      await to(t, pin);
      final edge = _inset + 11 + 176 / 3 + 6;
      var at = await readPixels(t);
      expect(at(10, edge + 2), Colors.white);
      await to(t, pin + 60);
      at = await readPixels(t);
      expect(at(10, edge - 1), Colors.white);
      expect(at(10, edge + 2) == Colors.white, isFalse);
    });

    testWidgets('Wallet goes on under the white top and is not touched '
        'through it; the page still scrolls from there', (t) async {
      await open(t);
      final wallet = find.text('Wallet');
      final before = t.getTopLeft(wallet);
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      await to(t, pin + 90);
      expect(
        t.getTopLeft(wallet),
        offsetMoreOrLessEquals(before - Offset(0, pin + 90)),
      );
      const y = _inset + 11 + 176 / 3 + 3;
      await t.tapAt(const Offset(200, y));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(WalletAndPaymentsScreen), findsNothing);
      final at = scroll(t).pixels;
      await t.dragFrom(const Offset(200, y), const Offset(0, 60));
      await t.pump();
      expect(scroll(t).pixels, lessThan(at));
    });

    for (final (what, x) in [('where to', 100.0), ('later', 340.0)]) {
      testWidgets('fixed: a touch on "$what" does what it did', (t) async {
        await open(t);
        await to(t, scroll(t).maxScrollExtent);
        await t.tapAt(Offset(x, _inset + 11 + 88 / 3));
        await t.pump();
        expect(asked, [what]);
      });
    }

    testWidgets('a card a screen reader or the keyboard asks for comes to '
        'stand under the white top, not behind it', (t) async {
      await open(t);
      for (final ask in <void Function(Finder)>[
        (card) => unawaited(Scrollable.ensureVisible(t.element(card))),
        (card) => t.renderObject(card).showOnScreen(),
      ]) {
        for (final title in ['Wallet', 'Ride History', 'Support']) {
          await to(t, scroll(t).maxScrollExtent);
          final card = find.text(title);
          ask(card);
          await t.pumpAndSettle();
          expect(
            t.getRect(card).top,
            greaterThanOrEqualTo(_inset + 11 + 176 / 3 + 6 - .01),
            reason: title,
          );
        }
      }
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      await to(t, pin + 40);
      t.renderObject(field).showOnScreen();
      await t.pumpAndSettle();
      expect(scroll(t).pixels, pin + 40);
    });

    testWidgets('a pull down at the top: the page does not move, the banner '
        'stretches a little and the sheet follows, then all goes back', (
      t,
    ) async {
      await open(t);
      final pictureBefore = t.getRect(banner);
      final fieldBefore = t.getRect(field);
      final gesture = await t.startGesture(const Offset(200, 500));
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(const Offset(0, 15));
        await t.pump();
      }
      expect(scroll(t).pixels, 0);
      final stretched = t.getRect(banner);
      final down = t.getRect(field).top - fieldBefore.top;
      expect(stretched.height, greaterThan(pictureBefore.height + 5));
      expect(down, greaterThan(5));
      expect(down, lessThanOrEqualTo(24.01));
      await gesture.up();
      await t.pumpAndSettle();
      expect(t.getRect(banner), rectMoreOrLessEquals(pictureBefore));
      expect(t.getRect(field), rectMoreOrLessEquals(fieldBefore));
    });
  });

  for (final (name, language, size, text) in const [
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('320 wide', 'fr', Size(320, 568), 1.0),
    ('large text', 'en', Size(402, 874), 2.0),
    ('320 wide, the largest text', 'sv', Size(320, 568), 3.12),
  ]) {
    testWidgets('$name: nothing overflows, from the start to the end', (
      t,
    ) async {
      await pumpLook(
        t,
        page,
        language: language,
        width: size.width,
        height: size.height,
        text: text,
        inset: _inset,
      );
      for (final s in [0.0, 100.0, scroll(t).maxScrollExtent]) {
        await to(t, s);
        expect(t.takeException(), isNull, reason: '$s');
      }
      final pin = MenuFixedSearch.pinScroll(_inset, size.width);
      if (scroll(t).maxScrollExtent > pin) {
        await to(t, scroll(t).maxScrollExtent);
        expect(t.getRect(field).top, closeTo(_inset + 11, .01));
      }
    });
  }

  testWidgets('a screen reader hears one Where to, one Later and one Back, '
      'in this order, and the banner\'s button', (t) async {
    final handle = t.ensureSemantics();
    await open(t);
    final l10n = L10n.current;
    await to(t, 0);
    for (final label in [l10n.whereTo, l10n.scheduleForLaterChip, l10n.back]) {
      expect(
        find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}')),
        findsOneWidget,
        reason: label,
      );
    }
    expect(find.bySemanticsLabel(l10n.scheduleARide), findsOneWidget);
    final heard = t.semantics
        .simulatedAccessibilityTraversal()
        .map((n) => n.label.split('\n').first)
        .toList();
    int at(String s) => heard.indexOf(s);
    expect(at(l10n.back), greaterThanOrEqualTo(0));
    expect(at(l10n.back), lessThan(at(l10n.whereTo)));
    expect(at(l10n.whereTo), lessThan(at(l10n.scheduleForLaterChip)));
    expect(
      at(l10n.scheduleForLaterChip),
      lessThan(heard.indexWhere((l) => l.startsWith(l10n.menuWallet))),
    );
    handle.dispose();
  });

  for (final (name, share) in [('start', 0.0), ('half', .5), ('fixed', 1.4)]) {
    testWidgets('picture: $name', (t) async {
      await open(t);
      await to(t, MenuFixedSearch.pinScroll(_inset, 402) * share);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/menu_scrolled_$name.png'),
      );
    });
  }

  // Boss 2026-12-27: on a narrow phone the back arrow must not touch the
  // baked "Plan your". The words' top (211 of 720 px in the picture) stays
  // as far under the arrow as on the approved 402 pt page; from 402 pt up
  // nothing moves.
  test('the back arrow never touches "Plan your", at any width', () {
    const wordsAt = 211 / 1206;
    final clearAt402 = 27 + wordsAt * 402 - (59 + 23);
    for (final inset in const [0.0, 20.0, 47.0, 59.0, 62.0]) {
      for (final w in const [320.0, 344.0, 360.0, 375.0, 390.0, 402.0, 430.0]) {
        final top = MenuBanner.pictureTop(inset, w);
        expect(
          top + wordsAt * w - (inset + 23),
          greaterThanOrEqualTo(
            inset >= 32 || w >= 402 ? clearAt402 - 1e-9 : -1e9,
          ),
          reason: 'inset $inset, width $w',
        );
        if (w >= 402) {
          expect(top, inset > 32 ? inset - 32 : 0, reason: 'inset $inset');
        }
      }
    }
    // An iPhone SE (320 wide, bar 20): the words clear the arrow too.
    expect(
      MenuBanner.pictureTop(20, 320) + wordsAt * 320,
      greaterThanOrEqualTo(20 + 23 + clearAt402 - 1e-9),
    );
  });
}
