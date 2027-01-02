// Owner 2027-01-02 ("New rider design", 04-menu.png and the film
// menu-scroll; before: APPROVED-menu-page-2.png): the menu opens with the
// owner's road at the top, its lower end white, and Home's white Where to box
// over it. On scroll the road moves slower than the page and fades away,
// Where to stays under the phone's bar, and only then the line comes under it
// and the list goes under the white top. A pull down at the top stretches the
// road a little.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/menu_fixed_search.dart';
import 'package:movera_rider/features/home/presentation/menu_look.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/profile/presentation/account_look.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../../ride_selection/real_fonts.dart';
import 'menu_look_test.dart' show menuRider;
import 'page_look.dart';

/// An iPhone 402 wide with its bar 62 high; Where to stays 5 pt over the
/// bar's end, as on the film (54 of 59).
const _inset = 62.0;
const _fixedTop = _inset - 5;
const _high = 61.5;

/// The line's lower edge.
const _coverEnd = _fixedTop + _high + 8.5;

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

  final field = find.byType(MenuSearchBox);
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
    testWidgets('the road from the very top, full width, its sky and its '
        'white end', (t) async {
      await open(t);
      expect(banner, findsOneWidget);
      final r = t.getRect(banner);
      expect(r.topLeft, Offset.zero);
      expect(r.width, 402);
      expect(r.height, closeTo(230, .01));
      final at = await readPixels(t);
      // The owner's sky (#C6D5FC to #DBE6FC) and the turquoise road.
      expect(
        near(at(200, 1), const Color(0xFFC6D5FC), 6),
        isTrue,
        reason: '${at(200, 1)}',
      );
      expect(
        near(at(85, 137), const Color(0xFF5FCED5), 16),
        isTrue,
        reason: '${at(85, 137)}',
      );
      expect(at(4, 229), Colors.white);
    });

    testWidgets('no name and no photo on the page', (t) async {
      await open(t);
      expect(find.byType(AccountInitials), findsNothing);
      expect(find.textContaining('Ada'), findsNothing);
    });

    testWidgets('no handle and no sheet with round corners any more', (
      t,
    ) async {
      await open(t);
      final at = await readPixels(t);
      // White all over between the road and the first row, at the very side.
      for (var y = 229.0; y < 330; y += 5) {
        expect(at(1.5, y), Colors.white, reason: '$y');
      }
    });

    testWidgets('Where to is Home\'s own white box with the red calendar, '
        '16 pt from each side, over the road\'s end', (t) async {
      await open(t);
      expect(
        find.descendant(of: field, matching: find.byType(WhereToCard)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: field, matching: find.byType(HomeCalendar)),
        findsOneWidget,
      );
      final r = t.getRect(field);
      expect(r.left, closeTo(16.17, .01));
      expect(r.right, closeTo(385.83, .01));
      expect(r.top, closeTo(161.33, .01));
      expect(r.height, _high);
      final at = await readPixels(t);
      expect(at(120, r.center.dy - 18), Colors.white);
    });

    testWidgets('the cards are white with the silver edge', (t) async {
      await open(t);
      final at = await readPixels(t);
      final wallet = t.getRect(
        find
            .ancestor(of: find.text('Wallet'), matching: find.byType(Material))
            .first,
      );
      expect(at(wallet.left + 4, wallet.center.dy), Colors.white);
      // The edge: darkest at the upper right and the lower left corner.
      final edge = at(wallet.left + .5, wallet.bottom - 20);
      expect(near(edge, const Color(0xFFEBECF0), 6), isTrue, reason: '$edge');
      expect(wallet.top, closeTo(234.3, .1));
      expect(wallet.left, 16);
      expect(wallet.right, 386);
    });

    testWidgets('the owner\'s pictures: road, double arrow, robot with "Hey", '
        'flat shield and leaf', (t) async {
      await open(t);
      final shown = {
        for (final w in t.widgetList<Image>(find.byType(Image)))
          if (w.image case final AssetImage i) i.assetName,
      };
      for (final a in const [
        'assets/images/menu/menu_road.webp',
        'assets/images/menu/menu_support_robot.png',
        'assets/images/menu/menu_robot_hey.webp',
        'assets/images/menu/menu_safety_flat.png',
        'assets/images/menu/menu_greener_flat.png',
      ]) {
        expect(shown, contains(a));
      }
      final arrows = t.getRect(
        find.byKey(const ValueKey('menu-wallet-arrows')),
      );
      expect(arrows.size, const Size.square(24));
      expect(arrows.right, closeTo(386 - 31, .1));
      final robot = t.getRect(find.byKey(const ValueKey('menu-support-robot')));
      expect(robot.width, closeTo(54, 1));
      expect(robot.height, closeTo(54, 1));
      expect(robot.center.dx, closeTo(343, .5));
      final shield = t.getSize(
        find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName == MenuPictures.shield,
        ),
      );
      // 17 % smaller than the 38 pt it had.
      expect(shield.width, closeTo(38 * .83, .1));
    });

    testWidgets('the red calendar leaves the menu for Later', (t) async {
      await open(t);
      await t.tap(find.byKey(const ValueKey('menu-later-square')));
      await t.pump();
      expect(asked, ['later']);
    });
  });

  group('on scroll', () {
    testWidgets('the road goes up at .55 of the speed and fades to white; the '
        'arrow goes with it', (t) async {
      await open(t);
      final top = t.getRect(banner).top;
      final arrowAt = t.getCenter(arrow);
      await to(t, 40);
      expect(t.getRect(banner).top, closeTo(top - 22, .01));
      expect(t.getCenter(arrow).dy, closeTo(arrowAt.dy - 22, .01));
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      await to(t, pin);
      final at = await readPixels(t);
      for (final x in [2.0, 200.0, 399.0]) {
        expect(at(x, 20), Colors.white, reason: '$x');
      }
    });

    testWidgets('Where to goes up with the page, then stays at the phone\'s '
        'bar, same size; the arrow does not stay', (t) async {
      await open(t);
      final rest = t.getRect(field);
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      expect(rest.top - pin, closeTo(_fixedTop, .01));
      expect(scroll(t).maxScrollExtent, greaterThan(pin + 100));
      await to(t, pin - 30);
      expect(
        t.getRect(field),
        rectMoreOrLessEquals(rest.shift(Offset(0, 30 - pin))),
      );
      for (final s in [pin, pin + 40, scroll(t).maxScrollExtent]) {
        await to(t, s);
        final now = t.getRect(field);
        expect(now.top, closeTo(_fixedTop, .01), reason: '$s');
        expect(now.left, closeTo(16.17, .01));
        expect(now.right, closeTo(385.83, .01));
        expect(now.height, _high);
        // The arrow faded away with the road and went up under the white top.
        final at = await readPixels(t);
        for (var y = 0.0; y < _fixedTop - 1; y += 2) {
          for (var x = 10.0; x < 40; x += 2) {
            expect(at(x, y), Colors.white, reason: '$s: $x x $y');
          }
        }
      }
      await to(t, 0);
      expect(t.getRect(field), rest);
    });

    testWidgets('the line under the white top comes only on scroll', (t) async {
      await open(t);
      final pin = MenuFixedSearch.pinScroll(_inset, 402);
      const line = Color(0xFFC6CAD1);
      for (final (y, there) in [
        (0.0, false),
        (pin * .8, false),
        (pin + 4, true),
        (pin + 60, true),
      ]) {
        await to(t, y);
        final at = await readPixels(t);
        expect(near(at(5, _coverEnd - 1), line), there, reason: '$y');
        // The list goes under white: nothing of it beside Where to.
        if (there) expect(at(5, _coverEnd - 3), isNot(line));
      }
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
      const y = _fixedTop + _high + 3;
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
        await t.tapAt(Offset(x, _fixedTop + _high / 2));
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
            greaterThanOrEqualTo(_coverEnd - .01),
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

    testWidgets('a pull down at the top: the page does not move, the road '
        'stretches a little and the page follows, then all goes back', (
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
        expect(t.getRect(field).top, closeTo(_fixedTop, .01));
      }
    });
  }

  testWidgets('a screen reader hears one Where to, one Later and one Back, '
      'in this order; the banner\'s button is gone', (t) async {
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
    expect(find.bySemanticsLabel(l10n.scheduleARide), findsNothing);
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

  test('Where to stays clear of the phone\'s bar on every phone', () {
    for (final inset in const [0.0, 20.0, 24.0, 47.0, 59.0, 62.0]) {
      final top = MenuFixedSearch.fixedTop(inset);
      // A high bar (a notch, an island) ends well above its inset.
      expect(top, inset >= 44 ? inset - 5 : inset + 4, reason: '$inset');
      for (final w in const [320.0, 360.0, 375.0, 390.0, 402.0, 430.0]) {
        expect(MenuFixedSearch.pinScroll(inset, w), greaterThan(0));
      }
    }
  });
}
