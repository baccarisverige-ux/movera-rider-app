import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_payment_method_page.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';

import '../../payments/add_card/add_card_fakes.dart';
import '../../payments/add_card/add_card_stand_in.dart';
import '../../payments/payment_screen_fakes.dart';
import 'page_look.dart';
import 'package:movera_rider/shared/rider_look/rider_sticker.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _offer = {'cash': 'available', 'apple_pay': 'available'};

Future<void> _live() async {
  FlutterSecureStorage.setMockInitialValues({});
  // As the real app: nothing invented for a demo.
  DemoFeatures.debugOverride = false;
  addTearDown(() => DemoFeatures.debugOverride = null);
}

Widget _payment({List<SavedCard> cards = const []}) => PaymentScreenPage(
  controller: Harness(
    offer: {..._offer, if (cards.isNotEmpty) 'card': 'available'},
    cards: cards,
    balance: const Money(0),
  ).controller,
  walletFirst: false,
  onWalletFirstChanged: (_) {},
  onAddPaymentMethod: () async => false,
  onAddVoucher: () async => false,
);

Widget _method([List<SavedCard> saved = const []]) => AddPaymentMethodPage(
  cards: SavedCardsController(store: MemorySavedCardsStore(saved)),
  openAddCard: (_) async => false,
  openLegal: (_, _) {},
  clock: () => paymentNow,
);

Future<void> _tap(WidgetTester tester, String key) async {
  final row = find.byKey(ValueKey(key));
  if (row.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      row,
      80,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(row);
  await tester.pump();
  await tester.tap(row);
}

void main() {
  lookTests([
    LookPage(
      'payments_tab',
      () => RiderTabScope(
        goHome: () {},
        child: const WalletAndPaymentsScreen(initialTab: 1),
      ),
      before: _live,
      sky: const RiderSky.white(59),
    ),
    LookPage(
      'wallet_tab',
      () =>
          RiderTabScope(goHome: () {}, child: const WalletAndPaymentsScreen()),
      before: _live,
      sky: const RiderSky.white(59),
    ),
    LookPage(
      'wallet_menu',
      () => const WalletAndPaymentsScreen(),
      before: _live,
      sky: LookPage.fixed,
    ),
    LookPage('payment', _payment, before: _live),
    LookPage(
      'payment_cards',
      () => _payment(cards: const [visa]),
      before: _live,
    ),
    LookPage('add_payment_method', _method, sky: LookPage.fixed),
    LookPage(
      'add_payment_method_cards',
      () => _method(const [visa]),
      sky: LookPage.fixed,
    ),
    LookPage(
      'add_card_sheet',
      _method,
      overlay: true,
      after: (tester) => _tap(tester, 'add-method-card'),
    ),
    LookPage(
      'card_detail_sheet',
      () => _method(const [visa]),
      overlay: true,
      after: (tester) => _tap(tester, 'your-card-pm_visa'),
    ),
    LookPage(
      'add_card',
      () => CardSetupPage(
        controller: AddFlow().controller(),
        cardInput: standInCardInput,
      ),
    ),
  ]);

  // T19 (owner 2026-12-27, TestFlight 178: "Remove wallet image"): the
  // Payment page has no wallet picture at the top right; the title stays
  // where it was and nothing takes the picture's place.
  testWidgets('Payment: no wallet picture beside the title, the title and '
      'the cards where they were', (tester) async {
    await pumpLook(tester, LookPage('payment', _payment, before: _live));
    final head = find.byType(RiderPageHead);
    expect(head, findsOneWidget);
    expect(
      find.descendant(of: head, matching: find.byType(RiderStickerIcon)),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is RiderStickerIcon && w.sticker == RiderSticker.wallet,
      ),
      findsNothing,
    );
    final title = find.descendant(
      of: head,
      matching: find.text(L10n.current.navPayment),
    );
    expect(title, findsOneWidget);
    // Measured before the change (b9bf2477), 402 x 874, bar 59.
    expect(tester.getTopLeft(title), const Offset(18, 107));
    expect(tester.getSize(head), const Size(402, 85));
  });
}
