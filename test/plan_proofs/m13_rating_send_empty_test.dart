// M13 (ORDERS-M, proof only; row L-SUPPORT-RATING-DRIVER, rider column):
// in the rider's rating panel under a finished support chat, what does
// Send do with no star and no text? Proof only: the support pages are not
// to touch.
//
// Answer pinned here: Send is OFF (greyed, not tappable) while no star is
// chosen, with or without a comment (support_rating.dart onPressed:
// `sending || stars == 0 ? null : onSend`). A tap sends nothing and no
// words say why: the panel shows only its title, the stars, the comment
// field and Send. One star turns Send on.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/support/presentation/support_rating.dart';
import 'package:movera_rider/l10n/l10n.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => L10n.use('en'));

  final send = find.byKey(const ValueKey('support-ticket-comment-send'));

  Future<List<String>> pumpPanel(
    WidgetTester t, {
    required int stars,
    required String comment,
    required void Function() onSend,
  }) async {
    L10n.use('en');
    final controller = TextEditingController(text: comment);
    addTearDown(controller.dispose);
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SupportRating(
            stars: stars,
            onStars: (_) {},
            comment: controller,
            sending: false,
            onSend: onSend,
          ),
        ),
      ),
    );
    await t.pump();
    return [
      for (final e in find.byType(Text).evaluate())
        (e.widget as Text).data ?? '',
    ];
  }

  for (final comment in const ['', 'The driver was kind']) {
    testWidgets('no star, comment "${comment.isEmpty ? 'none' : comment}": '
        'Send is off, a tap sends nothing, no words say why', (t) async {
      var sent = 0;
      final texts = await pumpPanel(
        t,
        stars: 0,
        comment: comment,
        onSend: () => sent++,
      );
      expect(t.widget<FilledButton>(send).onPressed, isNull);
      expect(t.widget<FilledButton>(send).enabled, isFalse);
      await t.tap(send, warnIfMissed: false);
      await t.pump();
      expect(sent, 0);
      final l = L10n.current;
      // Only the panel's own texts: its title, the field's hint
      // ("optional") and Send. No word asks for a star.
      expect(texts.toSet(), {
        l.supportRatingTitle,
        l.supportCommentHint,
        l.supportReplySend,
      });
    });
  }

  testWidgets('control: one star turns Send on and a tap sends', (t) async {
    var sent = 0;
    await pumpPanel(t, stars: 1, comment: '', onSend: () => sent++);
    expect(t.widget<FilledButton>(send).enabled, isTrue);
    await t.tap(send);
    await t.pump();
    expect(sent, 1);
  });
}
