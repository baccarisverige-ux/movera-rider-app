import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';
import 'promo_kit.dart';

/// L-SEARCH-AGAIN-DISCOUNT, second half: Choose a ride opens before it knows
/// the rider's default method (the server is asked). A price with a discount
/// waits for it, so a card rider never sees a pay-in-car price that goes
/// away. A price without a discount shows at once, as before. Stand-in
/// server with movera-server's rule (the discount is for pay in car only).
class _SlowDefault implements DefaultPaymentStore {
  final _answer = Completer<String?>();

  void answer(String brand) => _answer.complete(brand);

  @override
  Future<String?> read() => _answer.future;

  @override
  Future<void> save(String brand) async {}
}

final _low = find.text(kr(promoFull - promoOff));
final _full = find.text(kr(promoFull));
final _oldPrice = find.byKey(const ValueKey('select-ride-old-price-economy'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use(testLang);
    await loadFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
  });

  void noOffer() {
    expect(_low, findsNothing, reason: 'the pay-in-car price');
    expect(_oldPrice, findsNothing, reason: 'the crossed out price');
    expect(find.text(L10n.current.promotionOfferMethod), findsNothing);
  }

  testWidgets('default a card: the lower price is never shown, nothing said', (
    tester,
  ) async {
    final server = PromoServer()..payInCarOnly = true;
    final store = _SlowDefault();
    final app = await pumpPromoSelect(tester, server, paymentStore: store);
    expect(server.quoteBodies, isNotEmpty);
    noOffer();
    store.answer('card:demo-visa-4242');
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      noOffer();
    }
    expect(app.selection.selectedPaymentItem()?.brand, 'card:demo-visa-4242');
    expect(server.quoteBodies.last['paymentMethod'], 'card');
    expect(_full, findsWidgets);
    await promoClose(tester);
  });

  testWidgets('default pay in car: the lower price shows once it is known, '
      'with no second price question', (tester) async {
    final server = PromoServer()..payInCarOnly = true;
    final store = _SlowDefault();
    await pumpPromoSelect(tester, server, paymentStore: store);
    noOffer();
    final asked = server.quoteBodies.length;
    store.answer('cash');
    await promoSettle(tester, 15);
    expect(_low, findsWidgets);
    expect(_oldPrice, findsOneWidget);
    expect(server.quoteBodies, hasLength(asked));
    await promoClose(tester);
  });

  testWidgets('the rider picks pay in car first: the lower price shows', (
    tester,
  ) async {
    final server = PromoServer()..payInCarOnly = true;
    final app = await pumpPromoSelect(
      tester,
      server,
      paymentStore: _SlowDefault(),
    );
    final cash = app.selection.payments().indexWhere((p) => p.brand == 'cash');
    app.selection.selectPayment(cash);
    await promoSettle(tester, 15);
    expect(_low, findsWidgets);
    await promoClose(tester);
  });

  testWidgets('the default never comes: the price is not held for ever', (
    tester,
  ) async {
    final server = PromoServer()..payInCarOnly = true;
    await pumpPromoSelect(tester, server, paymentStore: _SlowDefault());
    noOffer();
    await promoSettle(tester, 50);
    expect(_low, findsWidgets);
    await promoClose(tester);
  });

  testWidgets('no discount: the price shows without waiting', (tester) async {
    final server = PromoServer()..promotion = false;
    await pumpPromoSelect(tester, server, paymentStore: _SlowDefault());
    expect(_full, findsWidgets);
    await promoClose(tester);
  });
}
