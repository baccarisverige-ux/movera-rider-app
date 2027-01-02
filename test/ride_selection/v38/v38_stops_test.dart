// V38 target: the three stops on three phones, with and without the promo.
// New rider design (owner 2027-01-02): the chosen ride shows its description and its
// badge at every stop, the others their description at FULL only; FULL is under
// the top box; the promotion row takes the grab line's 10 pt away.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';

import 'v38_kit.dart';

void main() {
  v38SetUp();

  Future<void> open(
    WidgetTester t,
    Size size,
    double top,
    double bottom,
    bool promo,
  ) async {
    await pumpV38(
      t,
      size: size,
      top: top,
      bottom: bottom,
      promotion: promo,
      quotes: V38Quotes(discount: promo),
    );
  }

  for (final (name, size, top, bottom) in v38Phones) {
    for (final promo in [false, true]) {
      final tag = '$name ${promo ? 'with' : 'without'} promo';

      testWidgets('LOW $tag: chosen card fully inside, its frame on the pay '
          'row, not covered, badge line and description shown', (t) async {
        await open(t, size, top, bottom, promo);
        await v38JumpTo(t, 'full');
        final fullHeight = t.getSize(v38Card('economy').first).height;
        await v38JumpTo(t, 'low');
        final card = find.descendant(
          of: v38ListTile('economy'),
          matching: v38Card('economy'),
        );
        expect(card, findsOneWidget);
        final r = t.getRect(card);
        // The visible handle row is 22 pt; the 44 pt hit area overlaps the
        // card's top padding on purpose (owner option a).
        final handleRowBottom =
            size.height - v38SheetPixels(t) + v38HandleRow - (promo ? 10 : 0);
        // Owner after TestFlight 92 (sheet_close_pins_selected_on_pay_line):
        // the card's frame sits directly on the pay row, no gap and no line
        // (was 15, and 12 before that, above the footer's top). The 8 pt it
        // shares with the footer is the footer's strip, transparent at LOW.
        // Owner 2026-12-23 (decision 197): it stands on the payment line,
        // with and without a promotion.
        expect(
          r.bottom,
          closeTo(v38FrameLine(t), 0.5),
          reason: 'frame on the payment line',
        );
        expect(v38FooterTopAlpha(t), 0, reason: 'nothing opaque over it');
        expect(find.byKey(kBook).hitTestable(), findsOneWidget);
        expect(
          t.getRect(find.byKey(kBook)).bottom,
          lessThanOrEqualTo(size.height),
        );
        expect(
          r.top,
          greaterThanOrEqualTo(handleRowBottom - 0.5),
          reason: 'frame top under the 22 pt handle row, not cut',
        );
        // Exact-v2 mockup: the "Choose a ride" title block sits between the
        // handle row and the card. Owner after TestFlight 92: the badge is
        // the chosen frame's last line, inside the frame (was on its edge).
        // Owner 2026-12-10: the badge line shows at FULL only (none at LOW,
        // was shown).
        final title = t.getRect(
          find.byKey(const ValueKey('select-ride-small-title')),
        );
        expect(r.top, greaterThanOrEqualTo(title.bottom - 0.5));
        final badge = find.descendant(
          of: v38ListTile('economy'),
          matching: find.byKey(const ValueKey('select-ride-badge-economy')),
        );
        expect(v38ShownCount(badge), 1, reason: 'the badge line at LOW');
        if (promo) {
          expect(v38HandleBar, findsNothing, reason: 'no grab line');
        } else {
          expect(
            t.getRect(v38HandleBar.first).bottom,
            lessThanOrEqualTo(r.top + 0.5),
            reason: 'the grey bar does not overlap the card',
          );
        }
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(size.width));
        // The 2 px frame is drawn whole: LOW keeps the card's own height
        // without badges (never squashed below the FULL height minus the
        // badge row).
        expect(r.height, greaterThan(44));
        expect(r.height, lessThanOrEqualTo(fullHeight + 0.5));
        expect(v38ShownCount(v38AnyTag), 0, reason: 'no grey tags at LOW');
        // Exact-v2 mockup (owner after TestFlight 92): the chosen ride's
        // description is hidden at LOW (was shown); it grows in towards FULL.
        expect(
          v38ShownCount(
            find.descendant(
              of: v38ListTile('economy'),
              matching: find.byKey(const ValueKey('select-ride-note-economy')),
            ),
          ),
          1,
          reason: 'the description on the chosen card at LOW',
        );
        await v38Close(t);
      });

      testWidgets('MIDDLE $tag: the second card fully visible, the badge and '
          'the description on the chosen card only', (t) async {
        await open(t, size, top, bottom, promo);
        await v38JumpTo(t, 'middle');
        final ids = v38CardIds(t);
        expect(ids.length, greaterThanOrEqualTo(2));
        expect(t.getRect(v38Card(ids[1]).first), v38Inside(v38Viewport(t)));
        expect(t.getRect(v38Card(ids[0]).first), v38Inside(v38Viewport(t)));
        expect(v38ShownCount(v38AnyTag), 0, reason: 'no badges at MIDDLE');
        // Owner 2026-12-10: the chosen ride's badge line only at FULL.
        expect(
          v38ShownCount(
            find.byKey(const ValueKey('select-ride-badge-economy')),
          ),
          1,
          reason: 'the badge line at MIDDLE',
        );
        expect(
          v38ShownCount(
            find.byKey(const ValueKey('select-ride-note-reveal-economy')),
          ),
          1,
          reason: 'description at MIDDLE',
        );
        expect(
          t
              .getSize(
                find.byKey(ValueKey('select-ride-note-reveal-${ids[1]}')).first,
              )
              .height,
          0,
          reason: 'no description on another card at MIDDLE',
        );
        // Every card after the first: one minimum height (no badges here).
        final hs = [
          for (final id in ids.skip(1)) t.getSize(v38Card(id).first).height,
        ];
        for (final h in hs) {
          expect(h, closeTo(hs.first, 0.5), reason: 'same minimum height');
        }
        await v38Close(t);
      });

      testWidgets('FULL $tag: at the top, badges shown, every card after '
          'the first has the same minimum height', (t) async {
        await open(t, size, top, bottom, promo);
        await v38JumpTo(t, 'full');
        final sheet = v38Sheet(t);
        expect(v38SheetPixels(t), closeTo(sheet.maxChildSize * size.height, 1));
        final handle = t.getRect(find.byKey(kHandle));
        // Exact-v2 mockup (owner after TestFlight 92): fully up, the sheet's
        // top is 4 pt above the safe area's top (was under the status bar,
        // 108 pt lower).
        expect(
          handle.top,
          // Plan job 10: 34 lower with the promotion row above it.
          closeTo(top + 62 + (promo ? 40 : 0), 0.5),
          reason: 'sheet top under the top box',
        );
        // CHOOSE-RIDE-REDESIGN 4 (deliberate): the chosen ride's badge
        // (was the grey tag row at FULL).
        expect(
          v38ShownCount(
            find.byKey(const ValueKey('select-ride-badge-economy')),
          ),
          1,
          reason: 'badge at FULL',
        );
        final ids = v38CardIds(t);
        final heights = [
          for (final id in ids.skip(1)) t.getSize(v38Card(id).first).height,
        ];
        expect(heights, isNotEmpty);
        final least = heights.reduce((a, b) => a < b ? a : b);
        for (final h in heights) {
          expect(h, greaterThanOrEqualTo(least));
        }
        // Cards without a badge are exactly the minimum, never shorter.
        final noBadge = [
          for (final id in ids.skip(1))
            if (find
                .byKey(ValueKey('select-ride-badge-$id'))
                .evaluate()
                .isEmpty)
              t.getSize(v38Card(id).first).height,
        ];
        for (final h in noBadge) {
          expect(h, closeTo(least, 0.5), reason: 'same minimum height');
        }
        await v38Close(t);
      });
    }

    testWidgets('$name: with the promo LOW and MIDDLE are 10 pt lower (no '
        'grab line), FULL 40 pt (plan job 10); '
        'promo band above the sheet; no visible title', (t) async {
      final stops = <bool, List<double>>{};
      for (final promo in [false, true]) {
        await open(t, size, top, bottom, promo);
        final s = v38Sheet(t);
        final px = <double>[];
        for (final stop in ['low', 'middle', 'full']) {
          await v38JumpTo(t, stop);
          px.add(v38SheetPixels(t));
        }
        stops[promo] = [
          s.minChildSize,
          s.snapSizes!.first,
          s.maxChildSize,
          ...px,
        ];
        expect(
          find.text('Choose your ride'),
          findsNothing,
          reason: 'no visible title',
        );
        expect(
          find.bySemanticsLabel('Choose your ride'),
          findsWidgets,
          reason: 'spoken-only heading stays',
        );
        if (promo) {
          await v38JumpTo(t, 'middle');
          final band = t.getRect(find.byKey(kPromo));
          final handle = t.getRect(find.byKey(kHandle));
          expect(
            band.bottom,
            lessThanOrEqualTo(handle.top + 0.5),
            reason: 'the band sits above the sheet',
          );
        }
        await v38Close(t);
      }
      for (var i = 0; i < stops[false]!.length; i++) {
        // FULL as a fraction (2) and in pixels (5).
        // On the small phone MIDDLE is held under FULL: 20.
        final small = size.height == 568;
        final pt = switch (i % 3) {
          2 => 40,
          1 => small ? 20 : 10,
          _ => 10,
        };
        final lower = i < 3 ? pt / size.height : pt;
        expect(
          stops[true]![i],
          closeTo(stops[false]![i] - lower, i < 3 ? 0.001 : 0.5),
        );
      }
    });

    for (final stop in ['low', 'middle', 'full']) {
      testWidgets('$name $stop: a promo arriving late: the sheet stays on its '
          'stop, the first card in its place (FULL: 30 pt down)', (t) async {
        final quotes = V38Quotes(discount: true);
        await pumpV38(t, size: size, top: top, bottom: bottom, quotes: quotes);
        await v38JumpTo(t, stop);
        final px = v38SheetPixels(t);
        final ids = v38CardIds(t);
        final first = t.getRect(v38Card(ids.first).first);
        AppScope.instance.promotion.value = v38Promotion;
        await v38Frames(t, 10);
        expect(find.byKey(kPromo), findsOneWidget, reason: 'band shows');
        // Plan job 10 (owner 2026-12-22).
        final down = switch (stop) {
          'full' => 40,
          'middle' => size.height == 568 ? 20 : 10,
          _ => 10,
        };
        expect(v38SheetPixels(t), closeTo(px - down, 0.5));
        expect(
          t.getRect(v38Card(ids.first).first).top,
          // The grab line's 10 pt are gone under the promotion row.
          closeTo(first.top + down - 10, 0.5),
        );
        await v38Close(t);
      });
    }
  }

  testWidgets('the band shows only when a shown ride has discountMinor > 0', (
    t,
  ) async {
    await pumpV38(t, promotion: true, quotes: V38Quotes());
    expect(
      find.byKey(kPromo),
      findsNothing,
      reason: 'promotion known but no ride discounted',
    );
    await v38Close(t);
    await pumpV38(t, promotion: true, quotes: V38Quotes(discount: true));
    expect(find.byKey(kPromo), findsOneWidget);
    expect(find.textContaining('promotion applied'), findsOneWidget);
    await v38Close(t);
  });

  testWidgets('320x568: LOW < MIDDLE < FULL', (t) async {
    await pumpV38(t, size: const Size(320, 568), top: 20, bottom: 0);
    final s = v38Sheet(t);
    expect(s.minChildSize, lessThan(s.snapSizes!.first));
    expect(s.snapSizes!.first, lessThan(s.maxChildSize));
    await v38Close(t);
  });
}
