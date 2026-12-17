// Payment screens D-7 (owner pictures 6a / 6b / 6e / 6f, Rules
// mockups/payments-2026-12-15): Choose a ride with the pay row in one of the
// pictures' states. A copy of [pumpV38] that also gives the ride its saved
// card, its Movera credit and the Business switch; nothing else differs.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'choose_ride_v38_harness.dart';
import 'r5/r5_harness.dart';

/// The pictures' states of the pay row.
enum PayRowState {
  /// 6a: Pay in car, Personal.
  payInCar,

  /// 6b: Visa •••• 4242, Business.
  visaBusiness,

  /// 6e: Apple Pay, Personal.
  applePay,

  /// 6f: Movera credit used first, the rest Pay in car.
  creditFirst,
}

/// The saved card of picture 6b.
const payRowVisa = SavedCard(
  id: 'pm_visa4242',
  brand: 'visa',
  last4: '4242',
  expMonth: 8,
  expYear: 2029,
  holder: '',
);

/// The picture's three rides (6a: Movera 54,00 kr, Comfort, Movera XL).
const payRowIds = ['economy', 'comfort', 'xl'];
const payRowNames = {
  'economy': 'Movera',
  'comfort': 'Comfort',
  'xl': 'Movera XL',
};

/// Pumps Choose a ride in [state]. [business] is the rider's saved
/// profile; [businessFlag] is `flags.businessProfile` (the chip shows only
/// while it is on).
Future<RideSelectionController> pumpPayRow(
  WidgetTester tester,
  PayRowState state, {
  Size size = const Size(402, 874),
  double top = 62,
  double bottom = 34,
  double textScale = 1,
  String language = 'en',
  bool businessFlag = true,
  bool? business,
  bool owes = false,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
  tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
  addTearDown(tester.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  final isBusiness = business ?? state == PayRowState.visaBusiness;
  final oldEnabled = RideProfileChip.enabled;
  final oldLoad = RideProfileChip.loadBusiness;
  RideProfileChip.enabled = () => businessFlag;
  RideProfileChip.loadBusiness = () async => isBusiness;
  addTearDown(() {
    RideProfileChip.enabled = oldEnabled;
    RideProfileChip.loadBusiness = oldLoad;
  });
  final cards = SavedCardsController(
    store: MemorySavedCardsStore(const [payRowVisa]),
  );
  await tester.runAsync(cards.load);
  final selection = RideSelectionController(
    catalog: RideCatalogController(
      api: v38CatalogApi(payRowIds, names: payRowNames),
      cache: MemoryRideCatalogCache(),
    ),
    quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    flags: FeatureFlags(enableBusinessProfile: businessFlag),
    savedCards: cards,
    currency: 'SEK',
  );
  addTearDown(selection.dispose);
  AppScope.instance.promotion.value = null;
  await tester.pumpWidget(
    RepaintBoundary(
      key: v38Shot,
      child: MoveraScreenUtilInit(
        builder: (_, __) => MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: SelectRide(
            pickupAddress: 'Brolundavägen 2',
            destinationAddress: 'Klockarvägen 37, Södertälje',
            pickupPosition: const LatLng(59.2390, 17.8440),
            destinationPosition: const LatLng(59.2390, 17.8540),
            selection: selection,
          ),
        ),
      ),
    ),
  );
  await v38Frames(tester, 30);
  // The screen picks its default method and reads the wallet when it
  // opens: the picture's state is set after that, then the screen redraws.
  switch (state) {
    case PayRowState.payInCar:
    case PayRowState.creditFirst:
      selection.selectPaymentByBrand('cash');
    case PayRowState.visaBusiness:
      selection.selectPaymentByBrand('card:${payRowVisa.id}');
    case PayRowState.applePay:
      selection.selectPaymentByBrand('apple');
  }
  selection
    ..walletCurrency = 'SEK'
    ..useWalletFirst = state == PayRowState.creditFirst
    ..walletBalance = owes
        ? -50
        : state == PayRowState.creditFirst
        ? 120
        : 0;
  // ignore: avoid_dynamic_calls
  (tester.state(find.byType(SelectRide)) as dynamic).setState(() {});
  await v38Frames(tester, 10);
  return selection;
}

/// The pay row's parts by key.
Finder payRowPart(String part) => find.descendant(
  of: find.byKey(const ValueKey('select-ride-payment')),
  matching: find.byKey(ValueKey('select-ride-pay-$part')),
);
