// Large text (job 2026-12-22): the rider's main path, screen by screen, at a
// size and a text scale. Shared by the tests in this folder (not a test).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../payments/payment_screen_fakes.dart';
import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/pay_row_d7_harness.dart';

/// The phones of the job, with their status bar and home bar.
const phones = [
  (Size(320, 568), 20.0, 0.0),
  (Size(375, 667), 20.0, 0.0),
  (Size(390, 844), 47.0, 34.0),
];

const textScales = [1.0, 2.0, 3.12];

typedef Phone = (Size, double, double);

const _pickup = LatLng(59.3293, 18.0686);
const _destination = LatLng(59.3326, 18.0649);
const _driver = MatchedDriver(id: 'd1', firstName: 'Ali', rating: 4.9);

class _Feed extends RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => events.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void dispose() {}
}

Future<void> _frames(WidgetTester t, [int n = 20]) => v38Frames(t, n);

Future<void> _pump(
  WidgetTester t,
  Widget home,
  Phone phone,
  double text,
  String language,
) async {
  final (size, top, bottom) = phone;
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = FakeViewPadding(top: top, bottom: bottom)
    ..viewPadding = FakeViewPadding(top: top, bottom: bottom);
  addTearDown(t.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await t.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await _frames(t);
}

Widget _opens(void Function(BuildContext) open) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => open(context),
        child: const Text('open', textScaler: TextScaler.noScaling),
      ),
    ),
  ),
);

Future<void> _ride(
  WidgetTester t,
  Phone phone,
  double text,
  String language,
  RideStatus status,
) async {
  AppScope.instance.ride.restoreFromBackend(status, id: 'trp_1');
  await RideSnapshotStore.save(
    RideSnapshot(
      status: status,
      savedAt: DateTime.now(),
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      pickupLat: _pickup.latitude,
      pickupLng: _pickup.longitude,
      destinationLat: _destination.latitude,
      destinationLng: _destination.longitude,
      rideType: 'Movera',
      price: 259,
      paymentMethod: 'Apple Pay',
      rideId: 'trp_1',
    ),
  );
  final feed = _Feed();
  await _pump(
    t,
    WaitingForDriver(
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      pickupPosition: _pickup,
      destinationPosition: _destination,
      rideType: 'Movera',
      price: 259,
      paymentMethod: 'Apple Pay',
      rideId: 'trp_1',
      driver: _driver,
      realtime: feed,
    ),
    phone,
    text,
    language,
  );
  feed.events.add(
    RideRealtimeEvent(
      rideId: 'trp_1',
      status: status,
      sequence: 1,
      version: 1,
      driver: _driver,
    ),
  );
  await _frames(t);
  if (find.byType(DriverArrivedSheet).evaluate().isNotEmpty) {
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await _frames(t);
  }
}

Map<String, dynamic> _sek(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

typedef Open =
    Future<void> Function(WidgetTester t, Phone phone, double text, String l);

/// The screens, in the order the rider meets them.
final Map<String, Open> largeTextScreens = {
  '1-choose-ride': (t, phone, text, l) async {
    await pumpPayRow(
      t,
      PayRowState.applePay,
      size: phone.$1,
      top: phone.$2,
      bottom: phone.$3,
      textScale: text,
      language: l,
    );
  },
  '2-confirm-pickup': (t, phone, text, l) => _pump(
    t,
    SetPickupPage(
      initialPosition: _pickup,
      initialAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      destinationPosition: _destination,
      ride: const SetPickupRide(
        name: 'Movera',
        image: 'missing.png',
        seats: 4,
        etaMin: 5,
        tripMinutes: 12,
        pickupMinutes: 5,
      ),
      fare: const SetPickupFare(totalKr: 259),
      payment: const SetPickupPayment(brand: 'cash', name: 'Cash', detail: ''),
      brandMark: (_) => const SizedBox(),
    ),
    phone,
    text,
    l,
  ),
  '3-payment': (t, phone, text, l) async {
    final harness = Harness();
    await _pump(
      t,
      _opens(
        (context) => unawaited(
          PaymentScreenPage.open(context, controller: harness.controller),
        ),
      ),
      phone,
      text,
      l,
    );
    await t.tap(find.text('open'));
    await _frames(t);
  },
  '4-searching': (t, phone, text, l) => _pump(
    t,
    const FindingDrivers(
      pickupAddress: 'Sergels torg 1, 111 57 Stockholm',
      destinationAddress: 'Odenplan 2, 113 22 Stockholm',
      pickupPosition: _pickup,
      destinationPosition: _destination,
      rideType: 'Movera',
      price: 259,
      paymentMethod: 'Apple Pay',
    ),
    phone,
    text,
    l,
  ),
  '5-on-the-way': (t, phone, text, l) =>
      _ride(t, phone, text, l, RideStatus.driverArriving),
  '6-in-trip': (t, phone, text, l) =>
      _ride(t, phone, text, l, RideStatus.tripInProgress),
  '7-completed': (t, phone, text, l) => _pump(
    t,
    RideCompleted(
      rideId: 'trp_1',
      persistOnDemandState: false,
      feedbackAvailableOnCompletion: true,
      showConnectionBanner: false,
      receiptLoader: (_) async => ServerReceipt.tryParse({
        'tripId': 'trp_1',
        'total': _sek(25900),
        'paymentMethod': 'card',
        'walletPaid': _sek(0),
        'cashPaid': _sek(0),
        'receiptNumber': 'SE-2026-000123',
      }),
    ),
    phone,
    text,
    l,
  ),
  '8-wallet': (t, phone, text, l) =>
      _pump(t, const WalletAndPaymentsScreen(), phone, text, l),
  '9-safety-kit': (t, phone, text, l) async {
    await _pump(
      t,
      _opens(
        (context) => unawaited(showRideSafetyKit(context, rideId: 'trp_1')),
      ),
      phone,
      text,
      l,
    );
    await t.tap(find.text('open'));
    await _frames(t);
  },
};

/// Clears what a screen left behind.
Future<void> leaveScreen(WidgetTester t) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.pump(const Duration(seconds: 35));
  FindingDriverController.active = null;
  AppScope.instance.promotion.value = null;
  debugDefaultTargetPlatformOverride = null;
}

/// [home] on [phone] at text size [text] in [language], as the screens
/// above (L-RIDER-LARGE-TEXT-20).
Future<void> pumpLargeTextScreen(
  WidgetTester t,
  Widget home,
  Phone phone,
  double text, [
  String language = 'en',
]) => _pump(t, home, phone, text, language);

/// Frames enough for the screen to settle.
Future<void> largeTextFrames(WidgetTester t, [int n = 20]) => _frames(t, n);
