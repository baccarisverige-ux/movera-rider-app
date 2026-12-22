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
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';

/// A blocked rider books a LATER ride. The server answers 403
/// account_suspended with the rider's moderation (trips/service.ts, the same
/// check as a ride now); the app told them to check the time and details.
const _suspended = ApiError(
  code: 'forbidden',
  message: 'This account is suspended.',
  statusCode: 403,
  reason: 'account_suspended',
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });
  tearDown(() {
    RiderModeration.current.value = RiderModeration.none;
    L10n.use('en');
  });

  for (final lang in ['en', 'sv', 'fr']) {
    test('$lang: the words of a ride now', () {
      L10n.use(lang);
      expect(
        reservationErrorMessage(_suspended, ReservationAction.book),
        L10n.current.accountSuspended,
      );
    });
  }

  test('control: any other refusal keeps its words', () {
    const other = ApiError(code: 'invalid', message: 'x', statusCode: 400);
    expect(
      reservationErrorMessage(other, ReservationAction.book),
      L10n.current.resErrBookRefused,
    );
  });

  testWidgets('on the real screen: said plainly, and the app knows the rider '
      'is blocked', (tester) async {
    var trips = 0;
    final api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'POST' && path == '/api/v1/quotes') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return _json({
            'quotes': [
              for (final category
                  in (body['categoryIds'] as List?)?.cast<String>() ??
                      const ['economy', 'comfort', 'xl'])
                {
                  'quoteId': 'qte_$category',
                  'categoryId': category,
                  'total': {'amountMinor': 7930, 'currency': 'EUR'},
                  'fareLines': <Object>[],
                  'expiresAt': DateTime.now()
                      .toUtc()
                      .add(const Duration(minutes: 5))
                      .toIso8601String(),
                  'pickup': body['pickup'],
                  'dropoff': body['dropoff'],
                  'stops': body['stops'],
                  'pickupAt': body['scheduledAt'],
                },
            ],
          });
        }
        if (request.method == 'POST' && path == '/api/v1/trips') {
          trips++;
          return _json({
            'code': 'forbidden',
            'message': 'This account is suspended.',
            'reason': 'account_suspended',
            'projection': {
              'moderation': {'level': 'banned'},
            },
          }, 403);
        }
        return _json({'code': 'not_found', 'message': 'no route'}, 404);
      }),
    );
    final selection = RideSelectionController(
      catalog: RideCatalogController(api: api, cache: MemoryRideCatalogCache()),
      quotes: ApiQuoteRepository(api: api),
      flags: FeatureFlags(),
    );
    addTearDown(selection.dispose);
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: moveraTheme(),
        home: SelectRide(
          pickupAddress: 'Rue de Rivoli 1, Paris',
          pickupAlreadyConfirmed: true,
          destinationAddress: 'Compiègne, Place du Palais',
          pickupPosition: const LatLng(48.8566, 2.3522),
          destinationPosition: const LatLng(49.3106, 2.3522),
          selection: selection,
          reservations: ReservationController(
            store: ApiReservationRepository(api: api),
          ),
          initialScheduledFor: StockholmSchedule.clampPickup(
            StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
          ),
        ),
      ),
    );
    Future<Set<String>> settle(int steps) async {
      final seen = <String>{};
      for (var i = 0; i < steps; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        for (final e in find.byType(Text).evaluate()) {
          if ((e.widget as Text).data case final text?) seen.add(text);
        }
      }
      return seen;
    }

    await settle(30);
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    final seen = await settle(40);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    expect(trips, 1, reason: 'set-up: the booking was sent');
    expect(seen, contains(L10n.current.accountSuspended));
    expect(seen, isNot(contains(L10n.current.resErrBookRefused)));
    expect(RiderModeration.current.value.blocksRiding, isTrue);
  });
}
