import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/home/presentation/widgets/saved_places_row.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/movera_balance_section.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/shared/rider_look/rider_sticker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'payment_screen_fakes.dart';

/// Owner 2026-12-26 ("The + botton make it Classe white black", then "A",
/// rider-payment-plus-1.png; the booking's Payment page: "Chsngr it Also"):
/// on the Payments tab of Wallet & Payments and on the Payment page of a
/// booking every plus is white with a thin black ring and plus: "Add voucher
/// code", "Add payment method", "Work e-mail". Every other page stays blue.
const _white = 'assets/images/rider_look/plus_white.svg';
const _blue = 'assets/images/rider_look/plus.svg';

const _rows = ['movera-add-voucher', 'payment-add-method', 'receipts-add'];

RiderStickerIcon _icon(WidgetTester tester, String row) =>
    tester.widget<RiderStickerIcon>(
      find.descendant(
        of: find.byKey(ValueKey(row)),
        matching: find.byType(RiderStickerIcon),
      ),
    );

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Harness business() => Harness(
    offer: const {'cash': 'available', 'apple_pay': 'available'},
    business: true,
    balance: const Money(0),
  );

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(402 * 2, 874 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(debugShowCheckedModeBanner: false, home: page),
    );
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'the Payments tab: the plus of the three rows is white, same size '
    'and place',
    (tester) async {
      // No receipts given: the tab's own, as the app ships it.
      await open(
        tester,
        Scaffold(
          backgroundColor: Colors.white,
          body: WalletPaymentsTab(
            controller: business().controller,
            onAddPaymentMethod: () async => false,
            onAddVoucher: () async => false,
          ),
        ),
      );
      for (final row in _rows) {
        final icon = _icon(tester, row);
        expect(icon.sticker.asset, _white, reason: row);
        expect(icon.size, 30, reason: row);
      }
      await expectLater(
        find.byType(WalletPaymentsTab),
        matchesGoldenFile('goldens/wp_tab_white_plus.png'),
      );
    },
  );

  testWidgets('the Payment page of a booking: the same three rows, white', (
    tester,
  ) async {
    await open(
      tester,
      PaymentScreenPage(
        controller: business().controller,
        onAddPaymentMethod: () async => false,
        onAddVoucher: () async => false,
        receipts: appReceiptsSection(),
      ),
    );
    for (final row in _rows) {
      final icon = _icon(tester, row);
      expect(icon.sticker.asset, _white, reason: row);
      expect(icon.size, 30, reason: row);
    }
  });

  group('the other pages keep the blue plus:', () {
    Widget sized(Widget home) => ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => home,
    );

    testWidgets('"Add voucher code" of the Wallet tab', (tester) async {
      await open(
        tester,
        Scaffold(
          body: MoveraBalanceSection(
            walletTab: true,
            showHeading: false,
            balance: const Money(5000),
            walletFirst: true,
            onWalletFirstChanged: (_) {},
            paidWith: null,
            onAddVoucher: () {},
          ),
        ),
      );
      expect(_icon(tester, 'movera-add-voucher').sticker.asset, _blue);
    });

    testWidgets('Saved places', (tester) async {
      await open(tester, sized(const SavedPlaces()));
      expect(_icon(tester, 'saved-places-add').sticker.asset, _blue);
    });

    testWidgets("Home's places row", (tester) async {
      await open(
        tester,
        sized(
          Scaffold(
            body: SavedPlacesRow(
              homeAddress: null,
              workAddress: null,
              savedPlaces: const [],
              onUseSavedPlace: (_, {required target, customType}) {},
              onAddPlace: () {},
            ),
          ),
        ),
      );
      final shown = tester
          .widgetList<RiderStickerIcon>(find.byType(RiderStickerIcon))
          .map((icon) => icon.sticker.asset);
      expect(shown, contains(_blue));
      expect(shown, isNot(contains(_white)));
    });

    testWidgets("Home's places pop-up", (tester) async {
      late BuildContext context;
      await open(
        tester,
        sized(
          Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      );
      PlacesPopup.open(context, places: const [], recent: const []).ignore();
      await tester.pumpAndSettle();
      expect(_icon(tester, 'places-popup-add').sticker.asset, _blue);
    });
  });
}
