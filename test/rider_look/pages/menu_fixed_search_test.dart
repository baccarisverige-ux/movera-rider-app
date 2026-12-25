// Owner 2026-12-25 ("Where to stay fix while scroll", film
// menu-search-fixed-1.mp4): on the menu page the Where to field goes up with
// the page, stops beside the back arrow and stays there.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/menu_look.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../../ride_selection/real_fonts.dart';
import 'menu_look_test.dart' show menuRider;
import 'page_look.dart';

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
    sky: RiderSky.menuPage,
  );
  setUp(asked.clear);

  final field = find.byType(MenuWhereTo);
  final arrow = find.byType(RiderBackMark);
  ScrollPosition scroll(WidgetTester t) => t
      .state<ScrollableState>(
        find.ancestor(of: field, matching: find.byType(Scrollable)).first,
      )
      .position;
  Future<void> to(WidgetTester t, double y) async {
    scroll(t).jumpTo(y);
    await t.pump();
  }

  for (final (name, language, size, text) in const [
    ('en', 'en', Size(402, 874), 1.0),
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('320 wide', 'fr', Size(320, 568), 1.0),
    ('large text', 'en', Size(402, 874), 2.0),
    ('320 wide, the largest text', 'sv', Size(320, 568), 3.12),
  ]) {
    testWidgets('$name: up with the page, then fixed beside the arrow; back '
        'at the start all as before', (t) async {
      await pumpLook(
        t,
        page,
        language: language,
        width: size.width,
        height: size.height,
        text: text,
      );
      final rest = t.getRect(field);
      final arrowRest = t.getCenter(arrow);
      expect(rest.left, 16);
      expect(rest.right, size.width - 16);
      expect(rest.height, closeTo(176 / 3, .01));
      final stop = rest.top - 62.5;
      expect(scroll(t).maxScrollExtent, greaterThan(stop));

      // Far from the stop it only goes along.
      await to(t, stop - 66);
      expect(
        t.getRect(field),
        rectMoreOrLessEquals(rest.shift(Offset(0, 66 - stop))),
      );
      expect(t.getCenter(arrow), arrowRest);

      // On the way: in between, never a jump.
      var last = t.getRect(field);
      for (var s = stop - 65; s <= stop; s++) {
        await to(t, s);
        final now = t.getRect(field);
        expect((now.left - last.left).abs(), lessThan(1), reason: '$s');
        expect((now.height - last.height).abs(), lessThan(1), reason: '$s');
        expect(now.right, size.width - 16);
        last = now;
      }

      for (final s in [stop, stop + 40, scroll(t).maxScrollExtent]) {
        await to(t, s);
        final now = t.getRect(field);
        expect(now.top, closeTo(62.5, .01), reason: '$s');
        expect(now.left, closeTo(41.5, .01));
        expect(now.right, size.width - 16);
        expect(now.height, closeTo(50, .01));
        final at = t.getCenter(arrow);
        expect(at.dx, arrowRest.dx);
        expect(at.dy, closeTo(now.center.dy, .01));
        expect(field, findsOneWidget);
      }
      expect(t.takeException(), isNull);

      await to(t, 0);
      expect(t.getRect(field), rest);
      expect(t.getCenter(arrow), arrowRest);
    });
  }

  testWidgets('Wallet goes on under the fixed field', (t) async {
    await pumpLook(t, page);
    final wallet = find.text('Wallet');
    final before = t.getTopLeft(wallet);
    await to(t, 330);
    expect(
      t.getTopLeft(wallet),
      offsetMoreOrLessEquals(before - const Offset(0, 330)),
    );
    expect(t.getRect(field).top, closeTo(62.5, .01));
    expect(t.getTopLeft(wallet).dy, lessThan(t.getRect(field).bottom));
  });

  for (final (what, x) in [('where to', 100.0), ('later', 340.0)]) {
    testWidgets('fixed: a touch on "$what" does what it did', (t) async {
      await pumpLook(t, page);
      await to(t, scroll(t).maxScrollExtent);
      await t.tapAt(Offset(x, 87.5));
      await t.pump();
      expect(asked, [what]);
    });
  }

  testWidgets('fixed: the arrow takes a touch on 48 points and leaves', (
    t,
  ) async {
    for (final by in const [
      Offset.zero,
      Offset(-23, 0),
      Offset(23, 0),
      Offset(0, -23),
      Offset(0, 23),
    ]) {
      var left = 0;
      await pumpLook(
        t,
        LookPage(
          'menu',
          () => PopScope(
            canPop: false,
            onPopInvokedWithResult: (_, _) => left++,
            child: const RiderMenuPage(),
          ),
          before: menuRider,
        ),
      );
      await to(t, scroll(t).maxScrollExtent);
      await t.tapAt(t.getCenter(arrow) + by);
      await t.pump(const Duration(milliseconds: 400));
      expect(left, 1, reason: '$by');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a card under the light top is not touched through it; the '
      'page still scrolls from there', (t) async {
    await pumpLook(t, page);
    final wallet = t.getCenter(find.text('Wallet'));
    // The card's middle under the light top, beside the field's lower edge.
    await to(t, wallet.dy - 119);
    await t.tapAt(const Offset(200, 119));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(WalletAndPaymentsScreen), findsNothing);
    expect(asked, isEmpty);
    final at = scroll(t).pixels;
    await t.dragFrom(const Offset(200, 119), const Offset(0, 60));
    await t.pump();
    expect(scroll(t).pixels, lessThan(at));
    await t.pumpAndSettle();
    // Under the light top's edge the cards are touched as before.
    await to(t, wallet.dy - 150);
    await t.tapAt(const Offset(200, 150));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(RiderMenuPage), findsNothing);
  });

  testWidgets('a card a screen reader or the keyboard asks for comes to '
      'stand under the light top, not behind it', (t) async {
    await pumpLook(t, page);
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
          greaterThanOrEqualTo(126 - .01),
          reason: title,
        );
      }
    }
    // The field stands there already: nothing moves for it.
    await to(t, 330);
    t.renderObject(field).showOnScreen();
    await t.pumpAndSettle();
    expect(scroll(t).pixels, 330);
  });

  testWidgets('a tall phone where the page hardly scrolls: the field goes '
      'with the page, never higher than its place', (t) async {
    await pumpLook(t, page, height: 1150);
    final rest = t.getRect(field);
    final far = scroll(t).maxScrollExtent;
    expect(far, lessThan(rest.top - 62.5));
    await to(t, far);
    expect(t.getRect(field).top, closeTo(rest.top - far, .01));
    expect(t.takeException(), isNull);
  });

  testWidgets('a screen reader hears one Where to, one Later and one Back, '
      'in the same order as before', (t) async {
    final handle = t.ensureSemantics();
    await pumpLook(t, page);
    final l10n = L10n.current;
    for (final s in [0.0, scroll(t).maxScrollExtent]) {
      await to(t, s);
      for (final label in [
        l10n.whereTo,
        l10n.scheduleForLaterChip,
        l10n.back,
      ]) {
        expect(
          find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}')),
          findsOneWidget,
          reason: label,
        );
      }
    }
    await to(t, 0);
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

  for (final (name, share) in [('half', .82), ('fixed', 1.3)]) {
    testWidgets('picture: $name', (t) async {
      await pumpLook(t, page);
      await to(t, (t.getRect(field).top - 62.5) * share);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/menu_scrolled_$name.png'),
      );
    });
  }
}
