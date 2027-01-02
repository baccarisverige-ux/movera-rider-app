import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_payment_method_page.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_setup_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_sticker.dart';

import '../../ride_selection/real_fonts.dart';
import '../payment_screen_fakes.dart';
import 'add_card_fakes.dart';
import 'add_card_stand_in.dart';

/// Owner 2026-12-26 ("Yes also card image here same", rider-add-card-2.png,
/// rider-add-card-page-1.png): the finer blue card in two places only: Add
/// Payment Method and the sheet Add card. Gone from the page Add card (owner
/// 2027-01-02, NEW-RIDER-DESIGN section 8).
const _fine = 'assets/images/rider_look/card_fine.svg';
const _today = 'assets/images/rider_look/card2.svg';

/// The size of the one [asset] card inside [place].
double _size(WidgetTester tester, Finder place, String asset) => tester
    .widget<RiderStickerIcon>(
      find.descendant(
        of: place,
        matching: find.byWidgetPredicate(
          (w) => w is RiderStickerIcon && w.sticker.asset == asset,
        ),
      ),
    )
    .size;

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Add Payment Method and the sheet Add card: the finer card, '
      '30 pt', (tester) async {
    await open(
      tester,
      AddPaymentMethodPage(
        cards: SavedCardsController(store: MemorySavedCardsStore(const [])),
        openAddCard: (_) async => false,
        openLegal: (_, _) {},
        clock: () => paymentNow,
      ),
    );
    final row = find.byKey(const ValueKey('add-method-card'));
    expect(_size(tester, row, _fine), 30);
    await tester.tap(row);
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('add-card-international'));
    expect(_size(tester, sheet, _fine), 30);
  });

  testWidgets('the page Add card: the title alone, no card drawing (owner '
      '2027-01-02)', (tester) async {
    await open(
      tester,
      CardSetupPage(
        controller: AddFlow().controller(),
        cardInput: standInCardInput,
      ),
    );
    expect(find.byType(CardSetupPage), findsOneWidget);
    expect(find.byType(RiderStickerIcon), findsNothing);
  });

  testWidgets('the row "Card" of the Payment page keeps today\'s card', (
    tester,
  ) async {
    await open(
      tester,
      PaymentScreenPage(
        controller: Harness(
          cards: const [],
          offer: const {'cash': 'available', 'card': 'coming_soon'},
        ).controller,
      ),
    );
    final row = find.byKey(const ValueKey('payment-row-card:'));
    expect(_size(tester, row, _today), 30);
  });
}
