import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'book_now_requests.dart';

/// Control for "Search again" (its payment steps are the ones of Book now):
/// every request Book now sends, byte for byte, with the wallet sheets, the
/// bank checks and what the rider reads. [bookNowRequests] was written from
/// the code before the steps were shared.
class _Quotes implements QuoteRepository {
  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async => RideQuote(
    id: 'quote-$rideType',
    rideType: rideType,
    totalMinor: 25900,
    currency: 'SEK',
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    signedPayload: 'signature',
    cardHold: const Money(31080, 'SEK'),
  );
}

class _Confirmer implements CardActionConfirmer {
  _Confirmer(this.log, this.result);
  final List<String> log;
  final CardActionResult result;

  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    log.add('bank check $paymentIntentId');
    return result;
  }
}

typedef _Sheet = ({String? paymentMethodId, bool cancelled});

class _Booking extends BookingController {
  _Booking(this.log, ApiClient api, this.sheet, this.check)
    : super(
        store: BookingRepository(coordinator: BookingCoordinator(api: api)),
      );
  final List<String> log;
  final _Sheet sheet;
  final CardActionResult check;

  @override
  CardActionConfirmer get cardActionConfirmer => _Confirmer(log, check);

  @override
  Future<bool> walletPayAvailable({
    required String method,
    required String zoneId,
    bool Function()? isCurrent,
  }) async => true;

  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        log.add('sheet ${amount.amountMinor} ${amount.currency} $label');
        return sheet;
      };
}

const _visa = SavedCard(
  id: 'pm_visa',
  brand: 'visa',
  last4: '4242',
  expMonth: 8,
  expYear: 2040,
  holder: '',
);

const _approved = (paymentMethodId: 'pm_sheet', cancelled: false);
const _closed = (paymentMethodId: null, cancelled: true);
const _failed = (paymentMethodId: null, cancelled: false);

const _cases = <String, (String, List<String>, _Sheet, CardActionResult)>{
  'cash': ('cash', ['stop'], _approved, CardActionSucceeded()),
  'card': ('card:pm_visa', ['stop'], _approved, CardActionSucceeded()),
  'apple': ('apple', ['stop'], _approved, CardActionSucceeded()),
  'google': ('google_pay', ['stop'], _approved, CardActionSucceeded()),
  'apple, sheet closed': ('apple', [], _closed, CardActionSucceeded()),
  'apple, sheet failed': ('apple', [], _failed, CardActionSucceeded()),
  'card, bank check': (
    'card:pm_visa',
    ['payment_action_required', 'stop'],
    _approved,
    CardActionSucceeded(),
  ),
  'apple, bank check': (
    'apple',
    ['payment_action_required', 'stop'],
    _approved,
    CardActionSucceeded(),
  ),
  'card, bank check twice': (
    'card:pm_visa',
    ['payment_action_required', 'payment_action_required'],
    _approved,
    CardActionSucceeded(),
  ),
  'card, bank check closed': (
    'card:pm_visa',
    ['payment_action_required'],
    _approved,
    CardActionCancelledByRider(),
  ),
  'card, bank check failed': (
    'card:pm_visa',
    ['payment_action_required'],
    _approved,
    CardActionFailed(),
  ),
  'card refused': (
    'card:pm_visa',
    ['payment_declined'],
    _approved,
    CardActionSucceeded(),
  ),
  'card, too many tries': (
    'card:pm_visa',
    ['card_attempts_blocked'],
    _approved,
    CardActionSucceeded(),
  ),
  'card, higher price asked': (
    'card:pm_visa',
    ['price_changed_ask', 'stop'],
    _approved,
    CardActionSucceeded(),
  ),
  'apple, higher price asked': (
    'apple',
    ['price_changed_ask', 'stop'],
    _approved,
    CardActionSucceeded(),
  ),
  'card, bank check then higher price': (
    'card:pm_visa',
    ['payment_action_required', 'price_changed_ask'],
    _approved,
    CardActionSucceeded(),
  ),
  'card, higher price then bank check': (
    'card:pm_visa',
    ['price_changed_ask', 'payment_action_required', 'stop'],
    _approved,
    CardActionSucceeded(),
  ),
  'card, higher hold': (
    'card:pm_visa',
    ['card_hold_changed'],
    _approved,
    CardActionSucceeded(),
  ),
  'apple, no answer': (
    'apple',
    ['500', '500'],
    _approved,
    CardActionSucceeded(),
  ),
};

int _status(String reason) => switch (reason) {
  'stop' => 400,
  '500' => 500,
  'card_attempts_blocked' => 429,
  'price_changed_ask' || 'card_hold_changed' => 409,
  _ => 402,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<List<String>> run(
    WidgetTester tester,
    String brand,
    List<String> answers,
    _Sheet sheet,
    CardActionResult check,
  ) async {
    final log = <String>[];
    final keys = <String>[];
    final left = [...answers];
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient((request) async {
        if (request.method != 'POST' || request.url.path != '/api/v1/trips') {
          return http.Response(jsonEncode({'code': 'not_found'}), 404);
        }
        final key = request.headers.entries
            .firstWhere((h) => h.key.toLowerCase() == 'idempotency-key')
            .value;
        if (!keys.contains(key)) keys.add(key);
        log.add('POST key ${keys.indexOf(key) + 1} ${request.body}');
        final reason = left.isEmpty ? 'stop' : left.removeAt(0);
        return http.Response(
          jsonEncode({
            'code': 'conflict',
            'message': 'm',
            'reason': reason,
            if (reason == 'payment_action_required')
              'details': ['paymentIntentId:pi_check1'],
            if (reason == 'price_changed_ask')
              'details': ['freshTotal:{"amountMinor":26900,"currency":"SEK"}'],
          }),
          _status(reason),
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final s = RideSelectionController(
      catalog: RideCatalogController(
        api: ApiClient(
          client: MockClient(
            (_) async => http.Response(jsonEncode({'code': 'X'}), 500),
          ),
        ),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: _Quotes(),
      flags: const FeatureFlags(),
      savedCards: SavedCardsController(
        store: MemorySavedCardsStore(const [_visa]),
      ),
    );
    await tester.runAsync(s.loadSavedCards);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(s.dispose);
    Future<void> frames(int n) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        home: SelectRide(
          pickupAddress: 'Klockarvägen 37',
          destinationAddress: 'Arlanda Airport',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.6519, 17.9186),
          selection: s,
          booking: _Booking(log, api, sheet, check),
        ),
      ),
    );
    await frames(5);
    s.setZonePaymentMethods(const ['cash', 'card', 'apple_pay', 'google_pay']);
    s.selectPaymentByBrand(brand);
    await tester.pump();
    expect(s.selectedPaymentItem()?.brand, brand, reason: 'set-up');
    await tester.tap(find.text('Select Movera'));
    await frames(28);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await frames(40);
    final yes = find.byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.endsWith('-price-accept'),
        _ => false,
      },
    );
    if (yes.evaluate().isNotEmpty) {
      log.add('price question');
      await tester.tap(yes);
      await frames(40);
    }
    for (final e in find.byType(SnackBar).evaluate()) {
      log.add('says ${((e.widget as SnackBar).content as Text).data}');
    }
    for (final key in ['declined-sheet', 'card-attempts-blocked']) {
      if (find.byKey(ValueKey(key)).evaluate().isNotEmpty)
        log.add('shows $key');
    }
    return log;
  }

  for (final MapEntry(:key, :value) in _cases.entries) {
    testWidgets('Book now: $key', (tester) async {
      final (brand, answers, sheet, check) = value;
      debugDefaultTargetPlatformOverride = brand == 'google_pay'
          ? TargetPlatform.android
          : TargetPlatform.iOS;
      final List<String> log;
      try {
        log = await run(tester, brand, answers, sheet, check);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      debugPrint('REC ${jsonEncode([key, log])}');
      expect(log, bookNowRequests[key]);
    });
  }
}
