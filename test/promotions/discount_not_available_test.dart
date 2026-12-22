// PROMOTIONS wire (contract 0.18.213): `POST /trips` answers 409 with reason
// `discount_not_available` when the booked quote's applied discount can no
// longer be given (promotion paused or ended, budget or rides used). The
// rider never books at a price they were not shown: nothing is booked, the
// rider is told in plain words, new quotes are asked and shown, and the next
// booking sends the new quote. Driven on the real SelectRide screen against a
// movera-server stand-in (POST /quotes), like test/price_updated.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';

const _full = 25000; // the server's total: the full price
const _off = 5000; // the promotion takes this off

/// movera-server stand-in: every economy quote costs [_full]; while
/// [promotion] is on it carries the applied discount of [_off].
class _Server {
  bool promotion = true;
  int quoteRounds = 0;
  int _n = 0;

  http.Client get client => MockClient((request) async {
    final path = request.url.path;
    if (request.method == 'POST' && path == '/api/v1/quotes') {
      quoteRounds++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final wanted =
          (body['categoryIds'] as List?)?.cast<String>() ??
          const ['economy', 'comfort', 'xl'];
      return _json({
        'quotes': [
          for (final category in wanted)
            {
              'quoteId': 'qte_${++_n}_${promotion ? 'promo' : 'plain'}',
              'categoryId': category,
              'total': {
                'amountMinor': category == 'economy' ? _full : _full + 9000,
                'currency': 'SEK',
              },
              'fareLines': <Object>[],
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
              'pickup': body['pickup'],
              'dropoff': body['dropoff'],
              'stops': body['stops'],
              if (promotion)
                'appliedDiscount': {
                  'source': 'promotion',
                  'id': 'prm_x',
                  'amount': {'amountMinor': _off, 'currency': 'SEK'},
                  'percentOff': 20,
                  'paidBy': 'movera',
                },
            },
        ],
      });
    }
    return _json({'code': 'not_found', 'message': 'no such route'}, 404);
  });

  static http.Response _json(Map<String, Object?> body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
      );
}

/// Records the ride-now booking. The first one is refused as the server
/// refuses a discount it can no longer give; the next stops the test there
/// (Finding is not under test).
class _Booking extends BookingController {
  _Booking(this.onRefused);

  final VoidCallback onRefused;
  final List<String?> askedQuoteIds = [];
  final List<int?> askedTotals = [];
  bool refuseNext = true;

  @override
  Future<String> submitFinding({
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    required String rideType,
    required double price,
    required String paymentMethod,
    String? quoteId,
    String? quoteSignedPayload,
    DateTime? quoteExpiresAt,
    int? quoteTotalMinor,
    String quoteCurrency = 'SEK',
    String? rideTypeLabel,
    String? paymentMethodLabel,
    RideNotes notes = RideNotes.empty,
    List<RouteStop> stops = const <RouteStop>[],
    bool useWalletFirst = false,
    int walletAmountMinor = 0,
    String? agreedQuoteId,
    bool priceAccepted = false,
    Money? cardHoldShown,
  }) async {
    askedQuoteIds.add(quoteId);
    askedTotals.add(quoteTotalMinor);
    if (refuseNext) {
      refuseNext = false;
      onRefused();
      throw ApiError(
        code: 'conflict',
        message: 'The discount is no longer available.',
        statusCode: 409,
        reason: 'discount_not_available',
      );
    }
    throw StateError('stop here');
  }
}

String _kr(int minor) => formatMoney(Money(minor, 'SEK'));

Future<void> _settle(WidgetTester tester, [int steps = 10]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Book now, then Confirm on Set pickup (the pin is not moved).
Future<void> bookNow(WidgetTester tester) async {
  await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
  await _settle(tester, 30);
  await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
  // Under the 4 s the message stays on screen.
  await _settle(tester, 25);
}

final _oldPrice = find.byKey(const ValueKey('select-ride-old-price-economy'));
final _ended = find.byKey(const ValueKey('booking-offer-ended'));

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

  test('the server\'s refusal is recognised by its reason only', () {
    expect(
      isDiscountNotAvailable(
        ApiError(
          code: 'conflict',
          message: 'x',
          statusCode: 409,
          reason: 'discount_not_available',
        ),
      ),
      isTrue,
    );
    expect(
      isDiscountNotAvailable(
        ApiError(
          code: 'conflict',
          message: 'x',
          statusCode: 409,
          reason: 'quote_expired',
        ),
      ),
      isFalse,
    );
    expect(isDiscountNotAvailable(StateError('x')), isFalse);
  });

  test('the messages are plain in en, sv and fr', () {
    (String, String) texts(String lang) {
      final l10n = lookupAppLocalizations(Locale(lang));
      return (l10n.promotionOfferEnded, l10n.promotionOfferMethod);
    }

    expect(texts('en'), (
      'This offer is no longer available. Here is the new price.',
      'This offer does not work with this payment method. '
          'Here is the new price.',
    ));
    expect(texts('sv'), (
      'Erbjudandet gäller inte längre. Här är det nya priset.',
      'Erbjudandet gäller inte med det här betalsättet. '
          'Här är det nya priset.',
    ));
    expect(texts('fr'), (
      "Cette offre n'est plus disponible. Voici le nouveau prix.",
      "Cette offre n'est pas valable avec ce mode de paiement. "
          'Voici le nouveau prix.',
    ));
  });

  testWidgets('409 discount_not_available: nothing is booked, the rider is '
      'told, new quotes are shown, and the next booking sends the new quote', (
    tester,
  ) async {
    final server = _Server();
    final api = ApiClient(
      client: server.client,
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.example.test',
      ),
    );
    final selection = RideSelectionController(
      catalog: RideCatalogController(api: api, cache: MemoryRideCatalogCache()),
      quotes: ApiQuoteRepository(api: api),
      flags: FeatureFlags(),
    );
    addTearDown(selection.dispose);
    // The promotion ends on the server the moment it refuses the booking.
    final booking = _Booking(() => server.promotion = false);
    phone(tester);
    await tester.pumpWidget(
      framed(
        MaterialApp(
          locale: const Locale(testLang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          debugShowCheckedModeBanner: false,
          theme: moveraTheme(),
          home: SelectRide(
            pickupAddress: 'Sergels torg 1, Stockholm',
            destinationAddress: 'Klockarvägen 37, Södertälje',
            pickupPosition: const LatLng(59.3326, 18.0649),
            destinationPosition: const LatLng(59.2411, 17.6031),
            selection: selection,
            booking: booking,
          ),
        ),
      ),
    );
    await _settle(tester, 15);

    // Shown first: the promotion price, the full price crossed out.
    expect(tester.widget<Text>(_oldPrice).data, _kr(_full));
    expect(find.text(_kr(_full - _off)), findsWidgets);
    final firstQuote = selection.authoritativeQuotes['economy']!;
    expect(firstQuote.appliedDiscount, isNotNull);
    final roundsBefore = server.quoteRounds;

    await bookNow(tester);

    // Refused: said plainly, nothing booked, priced again.
    expect(booking.askedQuoteIds, [firstQuote.id]);
    expect(_ended, findsOneWidget);
    expect(find.text(L10n.current.promotionOfferEnded), findsOneWidget);
    expect(find.byType(SelectRide), findsOneWidget);
    expect(server.quoteRounds, greaterThan(roundsBefore));

    // The new price is on the row: the full price, nothing crossed out.
    final fresh = selection.authoritativeQuotes['economy']!;
    expect(fresh.id, isNot(firstQuote.id));
    expect(fresh.appliedDiscount, isNull);
    expect(_oldPrice, findsNothing);
    expect(find.text(_kr(_full)), findsWidgets);
    expect(find.text(_kr(_full - _off)), findsNothing);

    // Booking again sends the quote the rider now sees, never the old one
    // (once the message has left the button).
    await _settle(tester, 30);
    expect(_ended, findsNothing);
    await bookNow(tester);
    expect(booking.askedQuoteIds, [firstQuote.id, fresh.id]);
    expect(booking.askedTotals.last, _full);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
