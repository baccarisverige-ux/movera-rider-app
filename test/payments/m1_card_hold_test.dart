import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fable research M1 (contract.json#cardPayments.holdShown, PSD2 art. 75):
/// the rider sees the amount held on her card BEFORE she confirms.
/// `Quote.cardHold`, `RouteQuote.cardHold` and `TripProjection.cardHold`
/// are read; `POST /trips` sends `cardHoldShown`; a 409
/// `card_hold_changed` is recognised; the texts are the contract's.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync())
          as Map<String, dynamic>;
  final card = contract['cardPayments'] as Map<String, dynamic>;

  Map<String, Object> money(int minor, [String currency = 'SEK']) => {
    'amountMinor': minor,
    'currency': currency,
  };

  Map<String, dynamic> quote({Object? cardHold, String currency = 'SEK'}) => {
    'quoteId': 'qte_1',
    'categoryId': 'economy',
    'total': money(20000, currency),
    'fareLines': <Object>[],
    'expiresAt': '2099-01-01T00:00:00Z',
    'cardHold': ?cardHold,
  };

  group('Quote.cardHold', () {
    test('read in the quote\'s currency', () {
      final q = ApiQuoteRepository.contractQuoteOf(
        quote(cardHold: {'amount': money(23000)}),
      )!;
      expect(q.cardHold, const Money(23000, 'SEK'));
    });

    test('absent (card payments off, cash zone): none', () {
      expect(ApiQuoteRepository.contractQuoteOf(quote())!.cardHold, isNull);
    });

    test('malformed, zero or another currency: none, never a guess', () {
      for (final raw in <Object>[
        'x',
        {'amount': 23000},
        {'amount': money(0)},
        {'amount': money(-5)},
        {'amount': money(23000, 'EUR')},
        <String, Object>{},
      ]) {
        expect(
          ApiQuoteRepository.contractQuoteOf(quote(cardHold: raw))!.cardHold,
          isNull,
          reason: '$raw',
        );
      }
    });
  });

  test('RouteQuote.cardHold: the extra hold of a route change', () async {
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'routeQuoteId': 'rq_1',
            'total': money(30000),
            'difference': money(4000),
            'cardHold': {'amount': money(4600)},
          }),
          201,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    final quote =
        await RouteChangeController(
          api: api,
          geocoding: _Geo(),
          zoneAllows: true,
        ).preview(
          ride: _ride(),
          destinationAddress: 'Odenplan',
          destinationPoint: const GeoPoint(59.3429, 18.0496),
        );
    expect(quote.cardHold, const Money(4600, 'SEK'));
  });

  test('TripProjection.cardHold: read and kept on the device', () {
    final trip = RideProjection.toSnapshot({
      'tripId': 'trp_1',
      'status': 'searching',
      'pickup': {'lat': 59.33, 'lng': 18.06, 'address': 'A'},
      'dropoff': {'lat': 59.34, 'lng': 18.05, 'address': 'B'},
      'fare': money(20000),
      'paymentMethod': 'card',
      'cardHold': {'amount': money(23000)},
    })!;
    expect(trip.cardHold, const Money(23000, 'SEK'));
    expect(
      RideSnapshot.fromJson(
        jsonDecode(jsonEncode(trip.toJson())) as Map<String, dynamic>,
      )!.cardHold,
      const Money(23000, 'SEK'),
    );
    final cash = RideProjection.toSnapshot({
      'tripId': 'trp_2',
      'status': 'searching',
      'pickup': {'lat': 59.33, 'lng': 18.06, 'address': 'A'},
      'dropoff': {'lat': 59.34, 'lng': 18.05, 'address': 'B'},
      'fare': money(20000),
      'paymentMethod': 'cash',
    })!;
    expect(cash.cardHold, isNull);
    expect(cash.toJson().containsKey('cardHold'), isFalse);
  });

  group('POST /trips cardHoldShown', () {
    Map<String, dynamic> body({Money? shown, String method = 'card:pm_1'}) =>
        BookingCoordinator.contractTripBody(
          quoteId: 'qte_1',
          categoryId: 'economy',
          paymentMethod: method,
          pickupLat: 59.33,
          pickupLng: 18.06,
          destinationLat: 59.34,
          destinationLng: 18.05,
          cardHoldShown: shown,
        );

    test('a card booking sends the hold the rider saw, as Money', () {
      expect(body(shown: const Money(23000, 'SEK'))['cardHoldShown'], {
        'amountMinor': 23000,
        'currency': 'SEK',
      });
    });

    test('without a hold shown (cash, no cardHold) the field is absent', () {
      expect(body().containsKey('cardHoldShown'), isFalse);
      expect(body(method: 'cash').containsKey('cardHoldShown'), isFalse);
    });

    test('never on a cash booking, even if a hold was passed', () {
      expect(
        body(
          shown: const Money(23000, 'SEK'),
          method: 'cash',
        ).containsKey('cardHoldShown'),
        isFalse,
      );
    });
  });

  test('409 card_hold_changed is recognised by its reason only', () {
    ApiError error(String reason) => ApiError(
      code: 'conflict',
      message: 'x',
      statusCode: 409,
      reason: reason,
    );
    expect(isCardHoldChanged(error('card_hold_changed')), isTrue);
    expect(isCardHoldChanged(error('quote_expired')), isFalse);
    expect(isCardHoldChanged(StateError('card_hold_changed')), isFalse);
  });

  test('which methods show the hold: card, Apple Pay, Google Pay only', () {
    const hold = Money(23000, 'SEK');
    for (final brand in [
      'card',
      'cards',
      'card:demo-visa-4242',
      'apple',
      'apple_pay',
      'google',
      'google_pay',
    ]) {
      expect(CardHold.shownFor(brand, hold), hold, reason: brand);
    }
    for (final brand in ['cash', 'wallet', '']) {
      expect(CardHold.shownFor(brand, hold), isNull, reason: brand);
    }
    expect(CardHold.shownFor('card:pm_1', null), isNull);
  });

  group('texts are the contract\'s, in en, sv and fr', () {
    for (final lang in ['en', 'sv', 'fr']) {
      test(lang, () {
        final l = lookupAppLocalizations(Locale(lang));
        const amount = Money(23000, 'SEK');
        final shown = (card['holdShownTexts'] as Map)[lang] as String;
        expect(
          l.cardHoldShown(formatMoney(amount)),
          shown.replaceAll('{amount}', formatMoney(amount)),
        );
        final changed =
            ((card['errorTexts'] as Map)['card_hold_changed'] as Map)[lang];
        expect(l.cardHoldChanged, changed);
      });
    }
  });
}

RideSnapshot _ride() => RideSnapshot(
  status: RideStatus.tripInProgress,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg',
  destinationAddress: 'Odenplan',
  pickupLat: 59.3326,
  pickupLng: 18.0649,
  destinationLat: 59.3429,
  destinationLng: 18.0496,
  rideType: 'Movera',
  price: 260,
  paymentMethod: 'Visa •••• 4242',
  paymentMethodId: 'card:pm_1',
  rideId: 'trp_1',
);

class _Geo implements GeocodingRepository {
  @override
  Future<PlaceResult?> forward(String query) async => null;

  @override
  Future<String?> reverse(GeoPoint point) async => null;
}
