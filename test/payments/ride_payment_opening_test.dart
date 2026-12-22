// The Payment page of a ride: the tap is released at every end, and the
// reads that do not need each other run at the same time.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/ride_payment_opening.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'payment_screen_fakes.dart';

class _CountedCards extends MemorySavedCardsStore {
  _CountedCards(super.cards);
  int reads = 0;
  @override
  Future<List<SavedCard>> read() {
    reads++;
    return super.read();
  }
}

Future<BuildContext> _host(WidgetTester tester) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      ),
    ),
  );
  return ctx;
}

void main() {
  group('the tap is released', () {
    testWidgets('when the page closes; the ring only until it opens', (
      tester,
    ) async {
      final ctx = await _host(tester);
      final opening = RidePaymentOpening();
      final page = Completer<void>();
      late VoidCallback opened;
      var opens = 0;
      Future<void> tap() => opening.run(
        ctx,
        load: () async {},
        open: (o) {
          opens++;
          opened = o;
          return page.future;
        },
      );
      final first = tap();
      expect(opening.value, isTrue);
      await tap();
      await tester.pump();
      expect(opens, 1);
      opened();
      expect(opening.value, isFalse);
      // The page is open: still one.
      await tap();
      expect(opens, 1);
      page.complete();
      await first;
      await tap();
      expect(opens, 2);
      expect(opening.value, isFalse);
    });

    testWidgets('when the library cannot load, with the usual words', (
      tester,
    ) async {
      final ctx = await _host(tester);
      final opening = RidePaymentOpening();
      var loads = 0;
      for (var i = 1; i <= 2; i++) {
        await opening.run(
          ctx,
          load: () async {
            loads++;
            throw StateError('offline');
          },
          open: (_) async => fail('nothing opens'),
        );
        expect((loads, opening.value), (i, false));
      }
      await tester.pump();
      expect(find.text(L10n.current.apiUnreachable), findsOneWidget);
    });

    testWidgets('on an error and when the ride has ended', (tester) async {
      final ctx = await _host(tester);
      final opening = RidePaymentOpening();
      final method = RidePaymentMethod(label: 'Cash');
      var ended = false;
      Future<void> tap(Future<RideMethods> Function(String) list) =>
          opening.run(
            ctx,
            load: () async {},
            open: (opened) => changeRidePayment(
              ctx,
              onOpen: opened,
              tripId: 'trp_1',
              method: method,
              price: const Money(100, 'SEK'),
              ended: () => ended,
              reread: () async => true,
              cardDebt: (_) async => null,
              loadMethods: list,
            ),
          );
      await expectLater(
        tap((_) async => throw StateError('x')),
        throwsA(isA<StateError>()),
      );
      expect(opening.value, isFalse);
      final late = tap((c) async {
        ended = true;
        return RideMethods(selectable: [c], current: c);
      });
      expect(opening.value, isTrue);
      await late;
      expect(opening.value, isFalse);
      await tester.pump();
      expect(find.byKey(const ValueKey('payment-screen-page')), findsNothing);
    });
  });

  group('the reads run at the same time', () {
    const wait = Duration(milliseconds: 500);

    /// One opening; how long until the page, and how often the cards were
    /// read in all. [serverCard]: the ride's method on the server.
    Future<(int, int)> open(
      WidgetTester tester, {
      required String serverCard,
      List<SavedCard> saved = const [visa],
      bool tripFails = false,
    }) async {
      final ctx = await _host(tester);
      final store = _CountedCards(saved);
      final cards = SavedCardsController(store: store);
      final method = RidePaymentMethod(label: 'Apple Pay', id: 'apple');
      unawaited(
        changeRidePayment(
          ctx,
          tripId: 'trp_1',
          method: method,
          price: const Money(100, 'SEK'),
          reread: () async {
            await Future<void>.delayed(wait);
            if (tripFails) return false;
            method.value = serverCard;
            return true;
          },
          cardDebt: (_) => Future.delayed(wait, () => null),
          loadMethods: startBookedRideMethods(
            offer: (_) async => MethodOffer.available,
            cards: () async {
              await Future<void>.delayed(wait);
              await cards.load();
              return cards.usable();
            },
            walletReady: (_) => Future.delayed(wait, () => true),
            platform: TargetPlatform.iOS,
            web: false,
          ),
          controller: (methods) => PaymentScreenController(
            defaults: ProfilePaymentDefaultController(
              repository: FakeDefaults(),
              legacy: MemoryDefaultPaymentStore('cash'),
              offer: (_) async => MethodOffer.available,
              cards: () async => saved,
              platform: () => TargetPlatform.iOS,
              clock: () => paymentNow,
            ),
            cards: cards,
            offer: (_) async => MethodOffer.available,
            shownBalance: () async => null,
            loadBusiness: () async => false,
            saveBusiness: (_) async {},
            platform: () => TargetPlatform.iOS,
            clock: () => paymentNow,
            ride: () => methods,
          ),
        ),
      );
      var ms = 0;
      final page = find.byKey(const ValueKey('payment-screen-page'));
      while (page.evaluate().isEmpty && ms < 5000) {
        await tester.pump(const Duration(milliseconds: 100));
        ms += 100;
      }
      await tester.pumpAndSettle();
      return (ms, store.reads);
    }

    testWidgets('one wait, not three; the cards are read once; the list '
        'starts from the server method, Pay in car locked', (tester) async {
      final (ms, reads) = await open(tester, serverCard: 'card:${visa.id}');
      expect(ms, lessThanOrEqualTo(700));
      expect(reads, 1);
      for (final brand in ['cash', 'apple', 'card:${visa.id}']) {
        expect(find.byKey(ValueKey('payment-row-$brand')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('payment-locked-cash')), findsOneWidget);
    });

    testWidgets('a ride card that is not among the read ones is asked for '
        'once more', (tester) async {
      final (_, reads) = await open(tester, serverCard: 'card:pm_new');
      expect(reads, 2);
    });

    testWidgets('the ride cannot be read: the page opens with the last known '
        'method', (tester) async {
      final (ms, _) = await open(tester, serverCard: 'cash', tripFails: true);
      expect(ms, lessThanOrEqualTo(700));
      expect(find.byKey(const ValueKey('payment-locked-cash')), findsOneWidget);
    });
  });
}
