// W2 switch Layer 2 (plan section 7): PaymentScreenPage in confirm mode.
// A tap moves the radio only (no default saved), Confirm is enabled only on
// a different method, Pay in car is locked at 50 % with paymentSwitchLocked
// on a card / wallet ride, a refusal shows its reason and keeps the page,
// success closes with the new brand. Without confirm: as before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/confirm_change_button.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payment_screen_fakes.dart';

PaymentScreenController sheetFor(String current, FakeDefaults server) =>
    PaymentScreenController(
      defaults: ProfilePaymentDefaultController(
        repository: server,
        legacy: MemoryDefaultPaymentStore('cash'),
        offer: (m) async => MethodOffer.available,
        cards: () async => const [visa],
        platform: () => TargetPlatform.iOS,
        clock: () => paymentNow,
      ),
      cards: SavedCardsController(store: MemorySavedCardsStore(const [visa])),
      offer: (m) async => MethodOffer.available,
      shownBalance: () async => null,
      loadBusiness: () async => false,
      saveBusiness: (_) async {},
      platform: () => TargetPlatform.iOS,
      clock: () => paymentNow,
      ride: () => RideMethods(
        selectable: const ['cash', 'card:pm_visa', 'apple'],
        current: current,
      ),
    );

Future<Future<String?> Function()> pumpPage(
  WidgetTester tester,
  PaymentScreenController controller, {
  PaymentSwitchConfirm? confirm,
}) async {
  String? answer = 'unset';
  var done = false;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              answer = await PaymentScreenPage.open(
                context,
                controller: controller,
                confirm: confirm,
              );
              done = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  return () async => done ? answer : 'open';
}

bool _enabled(WidgetTester tester) => tester
    .widget<ConfirmChangeButton>(
      find.byKey(const ValueKey('payment-switch-confirm')),
    )
    .enabled;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('radio moves, Confirm only on a different method, no default '
      'saved; success closes with the new brand', (tester) async {
    final server = FakeDefaults(const ProfilePaymentDefaults());
    final sent = <String>[];
    final result = await pumpPage(
      tester,
      sheetFor('cash', server),
      confirm: ridePaymentConfirm(
        current: 'cash',
        onConfirm: (brand) async => sent.add(brand),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(_enabled(tester), isFalse);
    await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
    await tester.pump();
    expect(_enabled(tester), isTrue);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('payment-row-card:pm_visa')),
        matching: find.byKey(const ValueKey('payment-row-selected')),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('payment-row-cash')));
    await tester.pump();
    expect(_enabled(tester), isFalse);
    await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(sent, ['card:pm_visa']);
    expect(await result(), 'card:pm_visa');
    expect(server.saves, isEmpty);
  });

  testWidgets('card ride: Pay in car at 50 % with the lock reason, no tap', (
    tester,
  ) async {
    final result = await pumpPage(
      tester,
      sheetFor('card:pm_visa', FakeDefaults(const ProfilePaymentDefaults())),
      confirm: ridePaymentConfirm(
        current: 'card:pm_visa',
        cashLocked: true,
        onConfirm: (_) async {},
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payment-locked-cash')), findsOneWidget);
    expect(find.text(L10n.current.paymentSwitchLocked), findsOneWidget);
    final opacity = tester.widget<Opacity>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('payment-locked-cash')),
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(opacity.opacity, 0.5);
    await tester.tap(find.byKey(const ValueKey('payment-row-cash')));
    await tester.pump();
    expect(_enabled(tester), isFalse);
    await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
    await tester.pumpAndSettle();
    expect(await result(), isNull);
  });

  testWidgets('a refusal: its reason as a snackbar, page stays; cancelled: '
      'nothing shown', (tester) async {
    var failure = PaymentSwitchFailure.limit;
    final result = await pumpPage(
      tester,
      sheetFor('cash', FakeDefaults(const ProfilePaymentDefaults())),
      confirm: ridePaymentConfirm(
        current: 'cash',
        onConfirm: (_) async => throw PaymentSwitchException(failure),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('payment-row-apple')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(L10n.current.paymentSwitchLimit), findsOneWidget);
    expect(await result(), 'open');
    expect(_enabled(tester), isTrue);
    failure = PaymentSwitchFailure.cancelled;
    ScaffoldMessenger.of(
      tester.element(find.byKey(const ValueKey('payment-screen-page'))),
    ).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('payment-switch-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payment-switch-error')), findsNothing);
    expect(await result(), 'open');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('without confirm: no Confirm button (the sheet as before)', (
    tester,
  ) async {
    await pumpPage(
      tester,
      sheetFor('cash', FakeDefaults(const ProfilePaymentDefaults())),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('payment-switch-confirm')), findsNothing);
  });
}
