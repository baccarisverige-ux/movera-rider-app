// V38 target: debt and fee rows at FULL, LOW under big text on 320x568.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'v38_kit.dart';

void main() {
  v38SetUp();

  for (final scale in [1.0, 1.3]) {
    testWidgets('FULL @ text ${scale}x: the debt line and the fee line are '
        'fully visible', (t) async {
      await pumpV38(
        t,
        textScale: scale,
        quotes: V38Quotes(debt: true, fee: true),
      );
      await v38JumpTo(t, 'full');
      final view = v38Viewport(t);
      final card = t.getRect(v38Card('economy').first);
      for (final key in [
        'select-ride-quote-debt-economy',
        'select-ride-outstanding-fee-economy',
      ]) {
        final line = find.byKey(ValueKey(key));
        expect(line, findsWidgets, reason: key);
        final r = t.getRect(line.first);
        expect(r, v38Inside(view), reason: '$key on screen');
        expect(r, v38Inside(card), reason: '$key inside its card');
      }
      expect(t.takeException(), isNull, reason: 'no overflow');
      await v38Close(t);
    });
  }

  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    testWidgets('LOW 320x568 @ text ${scale}x: the card is not cut and Book '
        'is reachable', (t) async {
      await pumpV38(
        t,
        size: const Size(320, 568),
        top: 20,
        bottom: 0,
        textScale: scale,
      );
      await v38JumpTo(t, 'low');
      final card = find.descendant(
        of: v38ListTile('economy'),
        matching: v38Card('economy'),
      );
      expect(card, findsOneWidget);
      final r = t.getRect(card);
      // Owner after TestFlight 92 (sheet_close_pins_selected_on_pay_line):
      // the card's frame ends on the pay row's top (was: above the footer's
      // top); the 8 pt it shares with the footer is the footer's strip,
      // transparent at LOW, so nothing opaque covers the card.
      final payTop = t.getRect(find.byKey(kPay)).top;
      expect(
        r.bottom,
        lessThanOrEqualTo(payTop + 0.5),
        reason: 'card not under the pay row',
      );
      expect(v38FooterTopAlpha(t), 0, reason: 'the footer strip is clear');
      expect(
        r.top,
        // Sheet top + the 22 pt visible handle row (not the 44 pt hit area).
        greaterThanOrEqualTo(568 - v38SheetPixels(t) + v38HandleRow - 0.5),
        reason: 'card under the 22 pt handle row',
      );
      expect(
        t.getRect(v38HandleBar.first).bottom,
        lessThanOrEqualTo(r.top + 0.5),
        reason: 'the grey bar does not overlap the card',
      );
      for (final key in [
        'select-ride-title-economy',
        'select-ride-price-economy',
      ]) {
        final f = find.descendant(
          of: card,
          matching: find.byKey(ValueKey(key)),
        );
        expect(t.getRect(f.first), v38Inside(r), reason: '$key in the card');
      }
      final book = find.byKey(kBook);
      expect(book.hitTestable(), findsOneWidget, reason: 'Book tappable');
      expect(t.getRect(book).bottom, lessThanOrEqualTo(568.5));
      expect(t.takeException(), isNull, reason: 'no overflow');
      await v38Close(t);
    });
  }
}
