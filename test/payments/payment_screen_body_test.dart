import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/business_receipts/domain/work_email.dart';
import 'package:movera_rider/features/business_receipts/presentation/receipts_section.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';
import 'payment_screen_fakes.dart';

/// Payment screens D-2 (owner pictures 3a/3b/3c/4a/Ac/Ad and the body of
/// 1a/1b/1i/2i/1l/2l): the ONE body and the "Payment" page from the category
/// pay row. Goldens are real renders of the built widgets (real fonts).
class _NoWorkEmail implements BusinessReceiptEmailRepository {
  @override
  Future<WorkEmailState?> load() async => const WorkEmailState();
  @override
  Future<WorkEmailStart> start(String email) => throw UnimplementedError();
  @override
  Future<VerifiedWorkEmail> verify(String challengeId, String code) =>
      throw UnimplementedError();
}

Widget _receipts() {
  final c = BusinessReceiptEmailController(_NoWorkEmail());
  c.load();
  return ReceiptsSection(controller: c);
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(402, 874),
  double textScale = 1,
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: c!,
      ),
      home: child,
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

Widget _body(
  PaymentScreenController c, {
  bool walletFirst = false,
  ValueChanged<bool>? onWalletFirst,
  VoidCallback? onAdd,
  VoidCallback? onVoucher,
  Widget? receipts,
}) => Scaffold(
  backgroundColor: Colors.white,
  body: SingleChildScrollView(
    child: PaymentMethodsBody(
      controller: c,
      walletFirst: walletFirst,
      onWalletFirstChanged: onWalletFirst,
      onAddPaymentMethod: onAdd,
      onAddVoucher: onVoucher,
      receipts: receipts,
    ),
  ),
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets(
    'rows: Apple Pay (iOS), Pay in car + subtitle, cards with expiry; expired card red',
    (tester) async {
      final h = Harness();
      await h.controller.load();
      await _pump(tester, _body(h.controller));
      expect(find.text('Apple Pay'), findsOneWidget);
      expect(find.text('Google Pay'), findsNothing);
      expect(find.text('Pay in car'), findsOneWidget);
      expect(find.text('Cash or card to the driver'), findsOneWidget);
      expect(find.text('Visa •••• 4242'), findsOneWidget);
      expect(find.text('Expires 08/29'), findsOneWidget);
      expect(find.text('Expired · Update card'), findsOneWidget);
      final red = tester.widget<Text>(find.text('Expired · Update card'));
      expect(red.style!.color, const Color(0xFFD92D20));
      expect(find.textContaining('secure and encrypted'), findsNothing);
    },
  );

  testWidgets(
    'a tap selects (check moves), saves, shows "Saved as your default for Personal rides"; no navigation',
    (tester) async {
      final h = Harness();
      await h.controller.load();
      await _pump(tester, _body(h.controller));
      expect(find.byKey(const ValueKey('payment-saved-default')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
      await tester.pumpAndSettle();
      expect(h.server.saves, ['personal card:pm_visa']);
      expect(
        find.text('Saved as your default for Personal rides'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('payment-row-card:pm_visa')),
          matching: find.byKey(const ValueKey('payment-row-selected')),
        ),
        findsOneWidget,
      );
      expect(find.byType(PaymentMethodsBody), findsOneWidget);
    },
  );

  testWidgets(
    'Add payment method / Add voucher code: not shown without a callback; shown and working with one',
    (tester) async {
      final h = Harness(balance: const Money(0));
      await h.controller.load();
      await _pump(tester, _body(h.controller));
      expect(find.byKey(const ValueKey('payment-add-method')), findsNothing);
      expect(find.byKey(const ValueKey('movera-add-voucher')), findsNothing);
      var add = 0;
      var voucher = 0;
      await _pump(
        tester,
        _body(h.controller, onAdd: () => add++, onVoucher: () => voucher++),
      );
      await tester.tap(find.text('Add payment method'));
      await tester.tap(find.text('Add voucher code'));
      expect((add, voucher), (1, 1));
    },
  );

  testWidgets(
    'balance > 0, switch ON: "Used first, the rest is paid with <selected>"',
    (tester) async {
      final h = Harness(balance: const Money(12000));
      await h.controller.load();
      final changes = <bool>[];
      await _pump(
        tester,
        _body(h.controller, walletFirst: true, onWalletFirst: changes.add),
      );
      expect(find.text('Movera credit: 120,00\u00A0kr'), findsOneWidget);
      expect(
        find.text('Used first, the rest is paid with Pay in car'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('movera-balance-switch')));
      expect(changes, [false]);
    },
  );

  testWidgets(
    'balance exactly 0: switch off and disabled, "Movera credit: 0,00 kr" (1a)',
    (tester) async {
      final h = Harness(balance: const Money(0));
      await h.controller.load();
      await _pump(
        tester,
        _body(h.controller, walletFirst: true, onWalletFirst: (_) {}),
      );
      expect(find.text('Movera credit: 0,00\u00A0kr'), findsOneWidget);
      final sw = tester.widget<Switch>(
        find.byKey(const ValueKey('movera-balance-switch')),
      );
      expect(sw.value, isFalse);
      expect(sw.onChanged, isNull);
      expect(find.byKey(const ValueKey('movera-used-first')), findsNothing);
    },
  );

  testWidgets(
    'owing: "You owe 35,00 kr", switch off and disabled, no Used first',
    (tester) async {
      final h = Harness(balance: const Money(-3500));
      await h.controller.load();
      await _pump(
        tester,
        _body(h.controller, walletFirst: true, onWalletFirst: (_) {}),
      );
      expect(find.text('You owe 35,00\u00A0kr'), findsOneWidget);
      final sw = tester.widget<Switch>(
        find.byKey(const ValueKey('movera-balance-switch')),
      );
      expect(sw.value, isFalse);
      expect(sw.onChanged, isNull);
      expect(find.byKey(const ValueKey('movera-used-first')), findsNothing);
    },
  );

  testWidgets(
    'no switch callback (Wallet & Payments as it ships): credit line, no switch',
    (tester) async {
      final h = Harness(balance: const Money(12000));
      await h.controller.load();
      await _pump(tester, _body(h.controller, walletFirst: true));
      expect(find.byKey(const ValueKey('movera-balance-switch')), findsNothing);
      expect(find.text('Movera credit: 120,00\u00A0kr'), findsOneWidget);
      expect(find.byKey(const ValueKey('movera-used-first')), findsNothing);
    },
  );

  testWidgets(
    'Business: blue card, Switch flips the profile; Receipts only for Business, at the bottom, same heading style as Payment methods',
    (tester) async {
      final h = Harness();
      await h.controller.load();
      await _pump(tester, _body(h.controller, receipts: _receipts()));
      expect(find.byKey(const ValueKey('paying-as-personal')), findsOneWidget);
      expect(find.text('Receipts'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('paying-as-switch')));
      await tester.pumpAndSettle();
      expect(h.businessSaves, [true]);
      expect(find.byKey(const ValueKey('paying-as-business')), findsOneWidget);
      expect(find.text('Receipts'), findsOneWidget);
      final heading = tester.widget<Text>(find.text('Payment methods'));
      final receipts = tester.widget<Text>(find.text('Receipts'));
      expect(receipts.style!.fontSize, heading.style!.fontSize);
      expect(receipts.style!.fontWeight, heading.style!.fontWeight);
      expect(receipts.style!.color, heading.style!.color);
      expect(
        tester.getTopLeft(find.text('Receipts')).dy,
        greaterThan(tester.getTopLeft(find.text('Pay in car')).dy),
      );
    },
  );

  testWidgets(
    'Business profile off (FLOW-11): no Paying-as card, no Receipts, Personal',
    (tester) async {
      final h = Harness(businessAllowed: false, business: true);
      await h.controller.load();
      await _pump(tester, _body(h.controller, receipts: _receipts()));
      expect(find.byKey(const ValueKey('paying-as-personal')), findsNothing);
      expect(find.byKey(const ValueKey('paying-as-business')), findsNothing);
      expect(find.text('Receipts'), findsNothing);
    },
  );

  testWidgets('card OFF in the zone: no card rows, no error', (tester) async {
    final h = Harness(
      offer: const {'cash': 'available', 'apple_pay': 'available'},
    );
    await h.controller.load();
    await _pump(tester, _body(h.controller));
    expect(find.textContaining('••••'), findsNothing);
    expect(find.byKey(const ValueKey('payment-save-failed')), findsNothing);
  });

  testWidgets(
    'a failed save: selection goes back, the existing error text, no "Saved as" line',
    (tester) async {
      final h = Harness();
      await h.controller.load();
      h.server.saveError = Exception('down');
      await _pump(tester, _body(h.controller));
      await tester.tap(find.byKey(const ValueKey('payment-row-card:pm_visa')));
      await tester.pumpAndSettle();
      expect(
        find.text('Couldn’t save that change. Try again.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('payment-saved-default')), findsNothing);
    },
  );

  testWidgets(
    '"Payment" page: X closes and answers the selected brand; no tabs',
    (tester) async {
      final h = Harness(
        defaults: const ProfilePaymentDefaults(
          personal: PaymentDefault(method: 'apple_pay'),
        ),
      );
      String? answer = 'unset';
      await _pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                answer = await PaymentScreenPage.open(
                  context,
                  controller: h.controller,
                  onWalletFirstChanged: (_) {},
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Payment'), findsOneWidget);
      expect(find.text('Wallet'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('payment-row-cash')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
      await tester.pumpAndSettle();
      expect(answer, 'cash');
    },
  );

  testWidgets(
    'J10: while the rider owes, the screen shows the switch off + disabled, and the per-ride value sent with the booking stays ON (unchanged)',
    (tester) async {
      final selection = RideSelectionController(
        flags: FeatureFlags.release,
        savedCards: SavedCardsController(store: MemorySavedCardsStore()),
      );
      addTearDown(selection.dispose);
      selection.setWalletBalance(-35);
      expect(selection.walletFirstLocked, isTrue);
      expect(selection.useWalletFirst, isTrue);
      final h = Harness(
        balance: shownBalanceOf(
          balance: selection.walletBalance,
          currency: selection.walletCurrency,
          owed: selection.walletOwed,
        ),
      );
      await _pump(
        tester,
        PaymentScreenPage(
          controller: h.controller,
          walletFirst: selection.useWalletFirst,
          onWalletFirstChanged: (v) => selection.useWalletFirst = v,
        ),
      );
      expect(find.text('You owe 35,00\u00A0kr'), findsOneWidget);
      final sw = tester.widget<Switch>(
        find.byKey(const ValueKey('movera-balance-switch')),
      );
      expect((sw.value, sw.onChanged), (false, null));
      await tester.tap(find.byKey(const ValueKey('movera-balance-switch')));
      await tester.pumpAndSettle();
      expect(selection.useWalletFirst, isTrue);
    },
  );

  for (final locale in const [Locale('en'), Locale('sv'), Locale('fr')]) {
    testWidgets(
      '320 pt × 1.3 text, ${locale.languageCode}: no overflow (Business, cards, owing)',
      (tester) async {
        final h = Harness(business: true, balance: const Money(-3500));
        await h.controller.load();
        await _pump(
          tester,
          _body(
            h.controller,
            onWalletFirst: (_) {},
            onAdd: () {},
            onVoucher: () {},
            receipts: _receipts(),
          ),
          size: const Size(320, 1400),
          textScale: 1.3,
          locale: locale,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  // Goldens beside the owner's pictures (real renders; Google Pay / Visa /
  // Mastercard tiles show the name until their official marks arrive).
  final shots = <(String, TargetPlatform, Harness Function(), bool)>[
    (
      '3a_sheet_personal_iphone',
      TargetPlatform.iOS,
      () => Harness(
        offer: const {'cash': 'available', 'apple_pay': 'available'},
        balance: const Money(0),
      ),
      false,
    ),
    (
      '3b_sheet_personal_android',
      TargetPlatform.android,
      () => Harness(
        platform: TargetPlatform.android,
        offer: const {'cash': 'available', 'google_pay': 'available'},
        balance: const Money(0),
      ),
      false,
    ),
    (
      '3c_sheet_business_iphone',
      TargetPlatform.iOS,
      () => Harness(
        business: true,
        offer: const {'cash': 'available', 'apple_pay': 'available'},
        balance: const Money(0),
      ),
      false,
    ),
    (
      '4a_sheet_balance_on_iphone',
      TargetPlatform.iOS,
      () => Harness(
        offer: const {'cash': 'available', 'apple_pay': 'available'},
        balance: const Money(12000),
      ),
      false,
    ),
    (
      'Ac_sheet_saved_personal_iphone',
      TargetPlatform.iOS,
      () => Harness(
        cards: const [visa],
        defaults: const ProfilePaymentDefaults(
          personal: PaymentDefault(method: 'card', paymentMethodId: 'pm_visa'),
        ),
        balance: const Money(0),
      ),
      true,
    ),
    (
      'Ad_sheet_saved_business_iphone',
      TargetPlatform.iOS,
      () => Harness(
        cards: const [visa],
        business: true,
        defaults: const ProfilePaymentDefaults(
          business: PaymentDefault(method: 'card', paymentMethodId: 'pm_visa'),
        ),
        balance: const Money(0),
      ),
      true,
    ),
  ];
  for (final (name, platform, make, tapCash) in shots) {
    testWidgets('golden: $name', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      final h = make();
      await _pump(
        tester,
        PaymentScreenPage(
          controller: h.controller,
          walletFirst: name.startsWith('4a'),
          onWalletFirstChanged: (_) {},
          onAddPaymentMethod: () async => false,
          onAddVoucher: () async => false,
          receipts: _receipts(),
        ),
      );
      if (tapCash) {
        await tester.tap(find.byKey(const ValueKey('payment-row-cash')));
        await tester.pumpAndSettle();
      }
      await expectLater(
        find.byType(PaymentScreenPage),
        matchesGoldenFile('goldens/payment_$name.png'),
      );
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
