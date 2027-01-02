// NEW RIDER DESIGN (owner 2027-01-02), sections 2, 6 and 7: Pay in car,
// Betalning and Plånbok, measured on his pictures 09, 10 and 11.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/business_receipts/domain/work_email.dart';
import 'package:movera_rider/features/business_receipts/presentation/receipts_section.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_bar_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_rows.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_top.dart';

import '../../payments/payment_screen_fakes.dart';
import '../../ride_selection/real_fonts.dart';
import '../pages/page_look.dart';
import 'design_phone.dart';

class _NoWorkEmail implements BusinessReceiptEmailRepository {
  @override
  Future<WorkEmailState?> load() async => const WorkEmailState();
  @override
  Future<WorkEmailStart> start(String email) => throw UnimplementedError();
  @override
  Future<VerifiedWorkEmail> verify(String challengeId, String code) =>
      throw UnimplementedError();
}

/// The iPhone's own switch and scrolling, as on the picture.
Widget _iPhone(Widget child) => Theme(
  data: ThemeData(
    platform: TargetPlatform.iOS,
    scaffoldBackgroundColor: Colors.white,
  ),
  child: child,
);

Future<void> _live() async {
  FlutterSecureStorage.setMockInitialValues({});
  DemoFeatures.debugOverride = false;
  addTearDown(() => DemoFeatures.debugOverride = null);
}

late Harness _pay;
late BusinessReceiptEmailController _mail;

/// Paying as Business, Movera balance 0, Pay in car chosen.
final _payInCar = LookPage(
  'pay_in_car',
  () => _iPhone(
    PaymentScreenPage(
      controller: _pay.controller,
      walletFirst: false,
      onWalletFirstChanged: (_) {},
      onAddPaymentMethod: () async => false,
      onAddVoucher: () async => false,
      receipts: ReceiptsSection(controller: _mail),
    ),
  ),
  before: () async {
    await _live();
    _pay = Harness(
      offer: const {'cash': 'available', 'apple_pay': 'available'},
      cards: const [],
      business: true,
      balance: const Money(0),
    );
    _mail = BusinessReceiptEmailController(_NoWorkEmail())..load();
  },
);

LookPage _wallet(int tab) => LookPage(
  'wallet_$tab',
  () => _iPhone(
    RiderTabScope(
      goHome: () {},
      child: RiderTabBarPage(child: WalletAndPaymentsScreen(initialTab: tab)),
    ),
  ),
  before: _live,
);

Finder _rowOf(String title) => find
    .ancestor(of: find.text(title), matching: find.byType(RiderCalmRow))
    .first;
Finder _mark(RiderFlatMark mark) => find.byWidgetPredicate(
  (w) => w is RiderFlatIcon && w.mark == mark,
  description: '$mark',
);

void _tabsAndHeading(WidgetTester t, String title, String line) {
  final track = t.getRect(find.byKey(const ValueKey('wallet-tab-track')));
  expect(track, const Rect.fromLTWH(20, 136, 362, 42));
  expect(t.getCenter(find.text(title)).dy, closeTo(212, 1));
  expect(t.getRect(find.text(title)).left, 20);
  expect(t.getCenter(find.text(line)).dy, closeTo(235, 1));
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets('Pay in car as the picture: rows, marks, lines', (t) async {
    await pumpDesign(t, _payInCar, language: 'en');
    for (var i = 0; i < 3; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
    }
    await designPicture(t, '09-pay-in-car');
    expect(find.byType(RiderCalmTopPage), findsOneWidget);
    // Every row 60 high, at the picture's places.
    for (final (title, top) in [
      ('Movera balance', 193.0),
      ('Add voucher code', 253.0),
      ('Apple Pay', 358.0),
      ('Pay in car', 418.0),
      ('Add payment method', 478.0),
      ('Work e-mail', 583.0),
    ]) {
      final row = t.getRect(_rowOf(title));
      expect(row.top, closeTo(top, .6), reason: title);
      expect(row.height, 60, reason: title);
      expect(t.getRect(find.text(title)).left, closeTo(78, .1));
    }
    expect(t.getTopLeft(find.text('Payment methods')), const Offset(20, 330));
    expect(t.getTopLeft(find.text('Receipts')), const Offset(20, 555));
    // The flat marks, in the middle of their room.
    for (final mark in [
      RiderFlatMark.business,
      RiderFlatMark.credit,
      RiderFlatMark.cash,
    ]) {
      expect(t.getCenter(_mark(mark)).dx, closeTo(49.5, .6));
    }
    expect(_mark(RiderFlatMark.plus), findsNWidgets(3));
    // No boxes.
    expect(
      find.descendant(
        of: find.byType(PaymentMethodsBody),
        matching: find.byType(RiderGreyCard),
      ),
      findsNothing,
    );
  });

  testWidgets('Betalning as the picture', (t) async {
    await pumpDesign(t, _wallet(1));
    await designPicture(t, '10-betalning');
    _tabsAndHeading(
      t,
      'Hur vill du betala?',
      'Välj standardsätt för dina Movera-resor.',
    );
    expect(t.getRect(_rowOf('Movera-saldo')).top, closeTo(321, 1));
    expect(t.getRect(find.text('Betalsätt')).top, closeTo(392.4, 1));
    // Privat all black, Movera's mark without the yellow, the flat note.
    for (final mark in [
      RiderFlatMark.person,
      RiderFlatMark.credit,
      RiderFlatMark.cash,
    ]) {
      expect(_mark(mark), findsOneWidget);
    }
  });

  testWidgets('Plånbok as the picture', (t) async {
    await pumpDesign(t, _wallet(0));
    await designPicture(t, '11-planbok');
    _tabsAndHeading(t, 'Din plånbok', 'Kredit och värdekoder');
    for (final text in [
      'Används först',
      'Inga händelser än',
      'Betalningar och kredit visas här.',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(
      find.textContaining('Presentkort och återbetalningar'),
      findsOneWidget,
    );
    expect(t.getCenter(_mark(RiderFlatMark.credit)).dy, closeTo(318, .6));
    expect(t.getCenter(find.byType(Switch)).dy, closeTo(318, .6));
    expect(t.getCenter(find.text('Används först')).dy, closeTo(350, 1.1));
    expect(t.getCenter(find.text('Plånbokshändelser')).dy, closeTo(430, 1.5));
    expect(t.getCenter(_mark(RiderFlatMark.toAndFrom)).dy, closeTo(501, 1.5));
    // The lock line is gone.
    expect(find.text(L10n.current.paymentPrefsProtected), findsNothing);
  });
}
