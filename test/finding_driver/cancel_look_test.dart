// Decisions 301 to 304 (owner 2026-12-23, his own picture
// owner-cancel-ride-2026-12-23.png and d1 to d3): the cancel sheet with the
// reasons as tiles, one box over them (the faster pickup, or the change that
// keeps the ride), "Keep ride" and the red words. Codes, optional reason and
// what each button does stay as before.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_reason_icons.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';

import '../ride_selection/real_fonts.dart';
import 'cancel_look_harness.dart';

const _codes = [
  'pickup_incorrect',
  'wait_too_long',
  'wrong_ride_option',
  'requested_by_mistake',
  'destination_change',
  'plans_changed',
  'something_else',
];

void main() {
  setUpAll(loadRealFonts);

  final keep = find.byKey(const ValueKey('cancel-ride-keep'));
  final yes = find.byKey(const ValueKey('cancel-ride-confirm'));
  final sheet = find.byType(CancelRideSheet);
  final offer = find.byKey(const ValueKey('upgrade-countdown-card'));
  final check = find.byType(CancelReasonCheck);

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 14; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> tap(WidgetTester t, Finder what) async {
    await t.ensureVisible(what);
    await t.pump();
    await t.tap(what);
    await rest(t);
  }

  /// The grey line under the title: ours, or the server's fee sentence.
  String line(WidgetTester t) => [
    for (final key in ['cancel-sheet-line', 'cancel-fee-note'])
      for (final text in t.widgetList<Text>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(Text),
        ),
      ))
        text.data!,
  ].single;

  testWidgets('six tiles two in a row in his order, "Something else" over the '
      'whole width; no round x', (t) async {
    await openCancelLook(t);
    final r = {for (final c in _codes) c: t.getRect(cancelTile(c))};
    for (var i = 0; i < 6; i += 2) {
      final (a, b) = (r[_codes[i]]!, r[_codes[i + 1]]!);
      expect(a.top, b.top);
      expect(a.width, b.width);
      expect(a.height, 50);
      expect(b.left - a.right, closeTo(9, 0.01));
    }
    expect(r['something_else']!.left, 22);
    expect(r['something_else']!.right, 380);
    for (final word in [
      'Wrong pickup',
      'Long wait',
      'Wrong car',
      'By mistake',
      'Wrong address',
      'Plans changed',
      'Something else',
      'Free now. Tell us why, if you like.',
      'Keep ride',
      'Cancel ride',
    ]) {
      expect(find.text(word), findsOneWidget, reason: word);
    }
    expect(find.byKey(const ValueKey('cancel-sheet-close')), findsNothing);
  });

  testWidgets('one tap chooses, a second tap takes it back; the words never '
      'move and the check never touches them', (t) async {
    final log = await openCancelLook(t);
    for (final code in _codes) {
      final word = find.descendant(
        of: cancelTile(code),
        matching: find.byType(Text),
      );
      final before = t.getRect(word);
      await tap(t, cancelTile(code));
      expect(check, findsOneWidget);
      expect(t.getRect(word), before);
      final painter = TextPainter(
        text: TextSpan(
          text: t.widget<Text>(word).data,
          style: DefaultTextStyle.of(
            t.element(word),
          ).style.merge(t.widget<Text>(word).style),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(
        t.getRect(check).left - before.left - painter.width,
        greaterThanOrEqualTo(4),
        reason: code,
      );
      painter.dispose();
      await tap(t, cancelTile(code));
      expect(check, findsNothing);
    }
    // Taken back: no reason goes out.
    await tap(t, yes);
    expect(log.did, ['cancel']);
    expect(log.reason.value, isNull);
  });

  for (final code in _codes) {
    testWidgets('$code goes out as today, once', (t) async {
      final log = await openCancelLook(t);
      if (code != 'plans_changed') await tap(t, cancelTile('plans_changed'));
      await tap(t, cancelTile(code));
      expect(log.did, isEmpty, reason: 'a reason cancels nothing');
      await tap(t, yes);
      expect(log.did, ['cancel']);
      expect(log.reason.value, code);
      expect(sheet, findsNothing);
    });
  }

  testWidgets('one box over the tiles: the offer; "Wrong pickup" and "Wrong '
      'address" change it; another reason brings the offer back; nothing '
      'jumps', (t) async {
    await openCancelLook(t);
    final box = t.getRect(offer);
    final top = t.getRect(sheet).top;
    final tile = t.getRect(cancelTile('something_else'));
    expect(box.height, 66);
    expect(find.text('Faster pickup with Priority'), findsOneWidget);
    expect(find.text('+45,00 kr · new price 198,00 kr'), findsOneWidget);
    void still() {
      expect(t.getRect(sheet).top, top);
      expect(t.getRect(cancelTile('something_else')), tile);
    }

    for (final (code, words, button) in [
      (
        'pickup_incorrect',
        'Change the pickup instead?',
        'cancel-adjust-pickup',
      ),
      (
        'destination_change',
        'Change the address instead?',
        'cancel-change-destination',
      ),
    ]) {
      await tap(t, cancelTile(code));
      expect(find.text(words), findsOneWidget);
      expect(find.text('You keep your ride'), findsOneWidget);
      expect(find.byKey(ValueKey(button)), findsOneWidget);
      expect(offer, findsNothing);
      still();
      await tap(t, cancelTile('wait_too_long'));
      expect(find.text(words), findsNothing);
      expect(t.getRect(offer), box);
      still();
    }
  });

  for (final (code, button, did) in [
    ('pickup_incorrect', 'cancel-adjust-pickup', 'pickup'),
    ('destination_change', 'cancel-change-destination', 'address'),
  ]) {
    testWidgets('"Change" for $code keeps the ride', (t) async {
      final log = await openCancelLook(t, offer: false);
      await tap(t, cancelTile(code));
      await tap(t, find.byKey(ValueKey(button)));
      expect(log.did, [did]);
      expect(sheet, findsNothing);
    });
  }

  testWidgets('"Switch" is today\'s switch and cancels nothing', (t) async {
    final log = await openCancelLook(t);
    await tap(t, find.byKey(const ValueKey('upgrade-switch')));
    expect(log.did, ['switch']);
    expect(sheet, findsNothing);
  });

  testWidgets('no offer: no box and a lower sheet; no change allowed: the '
      'reasons only choose', (t) async {
    await openCancelLook(t);
    final high = t.getSize(sheet).height;
    await t.pumpWidget(const SizedBox());
    await openCancelLook(t, offer: false, changes: false);
    expect(offer, findsNothing);
    expect(t.getSize(sheet).height, closeTo(high - 78, 0.01));
    await tap(t, cancelTile('pickup_incorrect'));
    expect(find.text('Change the pickup instead?'), findsNothing);
    await tap(t, cancelTile('destination_change'));
    expect(find.text('Change the address instead?'), findsNothing);
    expect(t.getSize(sheet).height, closeTo(high - 78, 0.01));
  });

  testWidgets('"Free now" only when it is free', (t) async {
    await openCancelLook(t);
    expect(line(t), 'Free now. Tell us why, if you like.');
    await t.pumpWidget(const SizedBox());
    await openCancelLook(t, feeNote: 'Cancelling now costs 45,00 kr');
    expect(line(t), 'Cancelling now costs 45,00 kr');
    await t.pumpWidget(const SizedBox());
    await openCancelLook(t, free: false);
    expect(line(t), isNot(contains('ree')), reason: 'not known: not said');
  });

  testWidgets('"Keep ride", back and pulling the grab line down keep it; a '
      'tap outside does nothing', (t) async {
    final outs = <Future<void> Function()>[
      () => t.tap(keep),
      () => t.binding.handlePopRoute(),
      () => t.fling(
        find.byKey(const ValueKey('cancel-sheet-grab')),
        const Offset(0, 400),
        3000,
      ),
      // Slowly.
      () => t.timedDrag(
        find.byKey(const ValueKey('cancel-sheet-grab')),
        const Offset(0, 200),
        const Duration(seconds: 1),
      ),
    ];
    for (final (i, out) in outs.indexed) {
      final log = await openCancelLook(t);
      await t.tapAt(const Offset(200, 80));
      await rest(t);
      expect(sheet, findsOneWidget);
      await tap(t, cancelTile('plans_changed'));
      await out();
      await rest(t);
      expect(sheet, findsNothing, reason: 'way $i');
      expect(log.did, isEmpty, reason: 'way $i');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('pulled down while the cancel is sent: one cancel, and nothing '
      'else is closed', (t) async {
    final answer = Completer<bool>();
    final log = await openCancelLook(t, commit: () => answer.future);
    await tap(t, yes);
    await t.fling(
      find.byKey(const ValueKey('cancel-sheet-grab')),
      const Offset(0, 400),
      3000,
    );
    await t.pump(const Duration(milliseconds: 30));
    answer.complete(true);
    await rest(t);
    expect(log.did, ['cancel']);
    expect(sheet, findsNothing);
    expect(find.byKey(const ValueKey('cancel-look-page')), findsOneWidget);
  });

  testWidgets('while the cancel is sent: "Cancelling…", every button rests', (
    t,
  ) async {
    final answer = Completer<bool>();
    final log = await openCancelLook(t, commit: () => answer.future);
    await tap(t, cancelTile('pickup_incorrect'));
    await tap(t, yes);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    for (final button in [
      yes,
      keep,
      find.byKey(const ValueKey('cancel-adjust-pickup')),
    ]) {
      await t.tap(button, warnIfMissed: false);
    }
    await t.pump();
    expect(log.did, ['cancel']);
    expect(sheet, findsOneWidget);
    answer.complete(false);
    await rest(t);
    expect(sheet, findsNothing);
  });

  testWidgets('read aloud: buttons, chosen or not', (t) async {
    final semantics = t.ensureSemantics();
    await openCancelLook(t);
    await tap(t, cancelTile('wait_too_long'));
    for (final (code, label, on) in [
      ('wait_too_long', 'Long wait', true),
      ('plans_changed', 'Plans changed', false),
    ]) {
      final node = t.getSemantics(cancelTile(code));
      expect(node.label, label);
      expect(node.flagsCollection.isButton, isTrue);
      expect(
        node.flagsCollection.isSelected,
        on ? Tristate.isTrue : Tristate.isFalse,
      );
    }
    semantics.dispose();
  });

  testWidgets('a zone that chose its own reasons and order keeps them', (
    t,
  ) async {
    await openCancelLook(
      t,
      published: ['something_else', 'plans_changed', 'wait_too_long'],
    );
    expect(cancelTile('pickup_incorrect'), findsNothing);
    expect(
      t.getRect(cancelTile('something_else')).top,
      t.getRect(cancelTile('plans_changed')).top,
    );
    expect(t.getRect(cancelTile('wait_too_long')).width, 358);
  });

  for (final lang in ['en', 'sv', 'fr']) {
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 1.0),
      (Size(320, 568), 2.0),
      (Size(320, 568), 3.12),
    ]) {
      for (final after in [null, CancelPhase.matched]) {
        testWidgets('$lang $size text $text ${after?.name ?? 'searching'}: '
            'no word is broken or cut, every button is reached', (t) async {
          await openCancelLook(
            t,
            lang: lang,
            size: size,
            text: text,
            after: after,
          );
          final (last, stay) = after == null
              ? (yes, keep)
              : (
                  find.byKey(const ValueKey('cancel-reason-submit')),
                  find.byKey(const ValueKey('cancel-reason-keep')),
                );
          await tap(t, cancelTile('pickup_incorrect'));
          for (final word in find.byType(Text).evaluate()) {
            final widget = word.widget as Text;
            final painter = TextPainter(
              text: TextSpan(
                text: widget.data,
                style: DefaultTextStyle.of(word).style.merge(widget.style),
              ),
              textScaler: widget.textScaler ?? MediaQuery.textScalerOf(word),
              textDirection: TextDirection.ltr,
            )..layout();
            expect(
              word.size!.width + 0.6,
              greaterThanOrEqualTo(painter.minIntrinsicWidth),
              reason: '"${widget.data}" is broken',
            );
            painter.dispose();
          }
          for (final button in [
            cancelTile('something_else'),
            find.byKey(const ValueKey('cancel-adjust-pickup')),
            stay,
            last,
          ]) {
            await t.ensureVisible(button);
            await t.pump();
            final r = t.getRect(button);
            expect(r.bottom, lessThanOrEqualTo(size.height));
            expect(r.top, greaterThanOrEqualTo(47));
            expect(r.height, greaterThanOrEqualTo(48));
          }
          expect(t.takeException(), isNull);
        });
      }
    }
  }
}
