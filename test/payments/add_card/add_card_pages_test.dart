import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_payment_method_page.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../payment_screen_fakes.dart';
import 'add_card_fakes.dart';
import 'add_card_stand_in.dart';

/// Payment screens D-3: the Add card page (v2), Add Payment Method (1n / 1c),
/// the Add card pop-up (Cc) and the card sheet + remove dialog (Aa / Ab).
Future<T?> _open<T>(
  WidgetTester tester,
  Future<T?> Function(BuildContext context) open,
) async {
  T? answer;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => answer = await open(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return answer;
}

class _RefusingStore extends MemorySavedCardsStore {
  _RefusingStore(super.cards, this.error);
  final Object error;
  @override
  Future<void> write(List<SavedCard> cards) async => throw error;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const submit = ValueKey('add-card-submit');
  bool enabled(WidgetTester t) =>
      t.widget<FilledButton>(find.byKey(submit)).onPressed != null;

  group('Add card (v2)', () {
    late AddFlow f;
    SavedCard? result;
    Future<void> open(WidgetTester tester) async {
      result = null;
      await _open<SavedCard>(
        tester,
        (context) async => result = await CardSetupPage.open(
          context,
          controller: f.controller(),
          cardInput: standInCardInput,
        ),
      );
    }

    setUp(() => f = AddFlow());

    testWidgets(
      'disabled until the card is complete; Add card saves and goes back with the card',
      (tester) async {
        await open(tester);
        expect(find.text('Card information'), findsOneWidget);
        // Job 15 (owner 2026-12-22): two lines in a light grey box with a
        // shield, no green check.
        final zero = find.byKey(const ValueKey('add-card-zero'));
        for (final text in [
          'No money is taken (0 kr)',
          'We only check your card.',
        ]) {
          expect(
            find.descendant(of: zero, matching: find.text(text)),
            findsOneWidget,
          );
        }
        final box =
            tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: zero,
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration!
                as BoxDecoration;
        expect(box.color, RiderLook.card);
        expect(find.byIcon(Icons.check_rounded), findsNothing);
        expect(find.textContaining('PCI DSS Level 1'), findsOneWidget);
        // The official "Powered by Stripe" badge file (brand_marks).
        expect(find.byKey(const ValueKey('stripe-badge-mark')), findsOneWidget);
        expect(enabled(tester), isFalse);
        await tester.tap(find.byKey(standInComplete));
        await tester.pump();
        expect(enabled(tester), isTrue);
        await tester.tap(find.byKey(submit));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('add-card-page')), findsNothing);
        expect(result, newCard);
        expect(f.setup.saved, [testPm]);
      },
    );

    testWidgets('Q1: the server\'s consent text is shown (shown = stored)', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Server consent text.'), findsOneWidget);
    });

    testWidgets('Q1: no server text → the contract text', (tester) async {
      f = AddFlow(consentText: null);
      await open(tester);
      expect(
        find.textContaining('By saving this card you allow Movera'),
        findsOneWidget,
      );
    });

    testWidgets('no scan card, no Link, no "Save my info" box, no text field', (
      tester,
    ) async {
      await open(tester);
      expect(find.textContaining('Scan'), findsNothing);
      expect(find.textContaining('Link'), findsNothing);
      expect(find.textContaining('Save my info'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('rule a: save lost → "Try again" sends only the save', (
      tester,
    ) async {
      f.setup.saveErrors.add(apiError(null, code: 'NETWORK'));
      await open(tester);
      await tester.tap(find.byKey(standInComplete));
      await tester.pump();
      await tester.tap(find.byKey(submit));
      await tester.pumpAndSettle();
      expect(
        find.text('Your card was checked but not saved yet. Tap Try again.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      await tester.tap(find.byKey(submit));
      await tester.pumpAndSettle();
      expect(result, newCard);
      expect(f.setup.starts, 1);
      expect(f.confirm.calls, hasLength(1));
      expect(f.setup.saved, [testPm, testPm]);
    });

    testWidgets('rule b: two fast taps → one Stripe confirm', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(standInComplete));
      await tester.pump();
      f.confirm.gate = Completer();
      await tester.tap(find.byKey(submit));
      await tester.tap(find.byKey(submit), warnIfMissed: false);
      await tester.pump();
      expect(enabled(tester), isFalse);
      f.confirm.gate!.complete(const CardSetupAdded(testPm));
      await tester.pumpAndSettle();
      expect(f.confirm.calls, hasLength(1));
      expect(f.setup.saved, [testPm]);
    });

    testWidgets(
      'rule c: back mid-check, late Stripe answer → nothing saved, no error',
      (tester) async {
        await open(tester);
        await tester.tap(find.byKey(standInComplete));
        await tester.pump();
        f.confirm.gate = Completer();
        await tester.tap(find.byKey(submit));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('add-card-back')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('add-card-page')), findsNothing);
        f.confirm.gate!.complete(const CardSetupAdded(testPm));
        await tester.pumpAndSettle();
        expect(f.setup.saved, isEmpty);
        expect(result, isNull);
        expect(tester.takeException(), isNull);
      },
    );

    for (final (name, error, text) in [
      (
        '429 card_attempts_blocked',
        apiError(429, code: 'rate_limited', reason: 'card_attempts_blocked'),
        'Too many card attempts. Choose another way to pay, or try a card again later.',
      ),
      (
        '429 without a reason',
        apiError(429, code: 'rate_limited'),
        'Too many tries to add a card. Wait a while and try again.',
      ),
    ]) {
      testWidgets('setup refused ($name): its text on the form, button off', (
        tester,
      ) async {
        f.setup.startError = error;
        await open(tester);
        expect(find.text(text), findsOneWidget);
        await tester.tap(find.byKey(standInComplete));
        await tester.pump();
        expect(enabled(tester), isFalse);
        expect(f.confirm.calls, isEmpty);
      });
    }

    testWidgets('declined by the bank: its text, the form stays', (
      tester,
    ) async {
      f.confirm.result = const CardSetupFailed();
      await open(tester);
      await tester.tap(find.byKey(standInComplete));
      await tester.pump();
      await tester.tap(find.byKey(submit));
      await tester.pumpAndSettle();
      expect(
        find.text('Your bank declined this card. Try another card.'),
        findsOneWidget,
      );
      expect(enabled(tester), isTrue);
    });
  });

  group('Add Payment Method (1n / 1c) → Cc → Aa / Ab', () {
    late MemorySavedCardsStore store;
    late SavedCardsController cards;
    final legal = <String>[];
    var addCardOpened = 0;
    var addCardAnswer = false;
    bool? changed;

    Future<void> open(WidgetTester tester) async {
      changed = null;
      await _open<bool>(
        tester,
        (context) async => changed = await AddPaymentMethodPage.open(
          context,
          cards: cards,
          openAddCard: (_) async {
            addCardOpened++;
            return addCardAnswer;
          },
          openLegal: (_, kind) => legal.add(kind),
        ),
      );
    }

    setUp(() {
      store = MemorySavedCardsStore(const [visa, expiredCard]);
      cards = SavedCardsController(store: store);
      legal.clear();
      addCardOpened = 0;
      addCardAnswer = false;
    });

    testWidgets(
      'no saved cards (1c): no "Your cards" / "Add new", only the card row; Terms + badge',
      (tester) async {
        store.cards = [];
        await open(tester);
        expect(find.text('Add Payment Method'), findsOneWidget);
        expect(find.text('Your cards'), findsNothing);
        expect(find.text('Add new'), findsNothing);
        expect(find.text('Credit or debit card'), findsOneWidget);
        expect(find.text('Visa, Mastercard, Amex'), findsOneWidget);
        expect(find.textContaining('Klarna'), findsNothing);
        expect(find.textContaining('Revolut'), findsNothing);
        expect(find.textContaining('Link'), findsNothing);
        expect(
          find.textContaining('By adding a payment method, you agree to the'),
          findsOneWidget,
        );
        // The official "Powered by Stripe" badge file (brand_marks).
        expect(find.byKey(const ValueKey('stripe-badge-mark')), findsOneWidget);
        await tester.tapOnText(find.textRange.ofSubstring('Terms of Use'));
        await tester.tapOnText(find.textRange.ofSubstring('Privacy Policy'));
        expect(legal, ['terms', 'privacy']);
      },
    );

    testWidgets(
      'with saved cards (1n): Your cards (expired: "Expired · Update card") + Add new',
      (tester) async {
        await open(tester);
        expect(find.text('Your cards'), findsOneWidget);
        expect(find.text('Add new'), findsOneWidget);
        expect(find.text('Visa •••• 4242'), findsOneWidget);
        expect(find.text('Mastercard •••• 4444'), findsOneWidget);
        expect(find.text('Expired · Update card'), findsOneWidget);
      },
    );

    testWidgets(
      'Aa → Remove card → Ab → Remove: the card is removed; back answers true',
      (tester) async {
        await open(tester);
        await tester.tap(find.byKey(const ValueKey('your-card-pm_visa')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('card-detail-sheet')), findsOneWidget);
        expect(find.text('Expires 08/29'), findsWidgets);
        await tester.tap(find.byKey(const ValueKey('card-detail-remove')));
        await tester.pumpAndSettle();
        expect(find.text('Remove this card?'), findsOneWidget);
        expect(find.text('Visa •••• 4242 will be removed.'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('card-remove-confirm')));
        await tester.pumpAndSettle();
        expect(store.cards.map((c) => c.id), ['pm_old']);
        expect(find.text('Visa •••• 4242'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('add-method-back')));
        await tester.pumpAndSettle();
        expect(changed, isTrue);
      },
    );

    testWidgets('Aa Cancel / Ab Cancel: nothing removed; back answers false', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('your-card-pm_visa')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('card-detail-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('your-card-pm_visa')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('card-detail-remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('card-remove-cancel')));
      await tester.pumpAndSettle();
      expect(store.cards, hasLength(2));
      await tester.tap(find.byKey(const ValueKey('add-method-back')));
      await tester.pumpAndSettle();
      expect(changed, isFalse);
    });

    for (final (name, error, text) in [
      (
        '409 card_in_use',
        apiError(409, code: 'conflict', reason: 'card_in_use'),
        'This card is used by a ride or an amount you owe. Remove it after that is paid.',
      ),
      (
        'a failure',
        apiError(null, code: 'NETWORK'),
        'We could not remove this card. Try again.',
      ),
    ]) {
      testWidgets('remove refused ($name): its text, the card stays', (
        tester,
      ) async {
        cards = SavedCardsController(
          store: _RefusingStore(const [visa, expiredCard], error),
        );
        await open(tester);
        await tester.tap(find.byKey(const ValueKey('your-card-pm_visa')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('card-detail-remove')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('card-remove-confirm')));
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.text('Visa •••• 4242'), findsOneWidget);
      });
    }

    testWidgets(
      'card row → Cc (X closes) → International card → Add card; added → back with true',
      (tester) async {
        await open(tester);
        await tester.tap(find.byKey(const ValueKey('add-method-card')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('add-card-choice-sheet')),
          findsOneWidget,
        );
        expect(
          find.text('International card: Visa, Mastercard, Amex, others'),
          findsOneWidget,
        );
        expect(
          find.textContaining('agree to the'),
          findsOneWidget,
          reason: 'only the page\'s Terms line, none in the pop-up',
        );
        await tester.tap(find.byKey(const ValueKey('add-card-choice-close')));
        await tester.pumpAndSettle();
        expect(addCardOpened, 0);
        await tester.tap(find.byKey(const ValueKey('add-method-card')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('add-card-international')));
        await tester.pumpAndSettle();
        expect(addCardOpened, 1);
        expect(
          find.byKey(const ValueKey('add-payment-method-page')),
          findsOneWidget,
          reason: 'nothing added: stays',
        );
        addCardAnswer = true;
        await tester.tap(find.byKey(const ValueKey('add-method-card')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('add-card-international')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('add-payment-method-page')),
          findsNothing,
        );
        expect(changed, isTrue);
      },
    );
  });
}
