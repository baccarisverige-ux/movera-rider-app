import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/content/presentation/content_gate.dart';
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

/// A ride booked for LATER that the server refuses because new terms were
/// not accepted (409 terms_not_accepted): the same terms page as for a ride
/// now, then the booking as the rider left it.
const _env = AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid');

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

const _doc = {
  'title': {'en': 'Terms'},
  'text': {'en': 'Text'},
};
const _legal = {
  'country': 'SE',
  'version': 3,
  'reaccept': false,
  'terms': _doc,
  'privacy': _doc,
};

/// movera-server stand-in: no trip before the terms are accepted.
class _Server {
  bool accepted = false;
  final keys = <String?>[];
  final tripBodies = <Map<String, dynamic>>[];
  int booked = 0;

  late final api = ApiClient(env: _env, client: MockClient(_answer));

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    if (path.startsWith('/api/v1/legal/')) return _json(_legal);
    if (path == '/api/v1/account/legal/accept') {
      accepted = true;
      return http.Response('', 204);
    }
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
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      keys.add(request.headers['Idempotency-Key']);
      tripBodies.add(body);
      if (!accepted) {
        return _json({
          'code': 'conflict',
          'message': 'Accept the new terms first.',
          'reason': 'terms_not_accepted',
        }, 409);
      }
      booked++;
      return _json({
        'tripId': 'trp_$booked',
        'kind': 'scheduled',
        'status': 'requested',
        'version': 1,
        'categoryId': body['categoryId'],
        'scheduledAt': body['scheduledAt'],
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'pickup': body['pickup'],
        'dropoff': body['dropoff'],
        'stops': body['stops'],
        'fare': {'amountMinor': 7930, 'currency': 'EUR'},
        'paymentMethod': body['paymentMethod'],
      }, 201);
    }
    return _json({'code': 'not_found', 'message': 'no route'}, 404);
  }
}

final _page = find.byType(LegalAcceptScreen);
final _wrongWords = L10n.current.resErrBookRefused;

/// Pumps [steps] tenths of a second; every text that was on the screen.
Future<Set<String>> _settle(WidgetTester tester, int steps) async {
  final seen = <String>{};
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    for (final e in find.byType(Text).evaluate()) {
      if ((e.widget as Text).data case final text?) seen.add(text);
    }
  }
  return seen;
}

/// Select ride under the app's own [ContentGate], as app.dart builds it.
/// [legal] null: the app's own, as every build uses it.
Future<RideSelectionController> _open(
  WidgetTester tester,
  _Server server, {
  RiderLegalController? legal,
  DateTime? later,
  void Function(String id)? onScheduled,
}) async {
  final selection = RideSelectionController(
    catalog: RideCatalogController(
      api: server.api,
      cache: MemoryRideCatalogCache(),
    ),
    quotes: ApiQuoteRepository(api: server.api),
    flags: FeatureFlags(),
  );
  addTearDown(selection.dispose);
  phone(tester);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: moveraTheme(),
      builder: (_, child) => ContentGate(
        controller: AppScope.instance.content,
        legal: legal ?? AppScope.instance.legal,
        child: child!,
      ),
      home: SelectRide(
        pickupAddress: 'Rue de Rivoli 1, Paris',
        pickupAlreadyConfirmed: true,
        destinationAddress: 'Compiègne, Place du Palais',
        pickupPosition: const LatLng(48.8566, 2.3522),
        destinationPosition: const LatLng(49.3106, 2.3522),
        selection: selection,
        legal: legal,
        booking: BookingController(
          store: BookingRepository(
            coordinator: BookingCoordinator(api: server.api),
          ),
        ),
        reservations: ReservationController(
          store: ApiReservationRepository(api: server.api),
        ),
        initialScheduledFor: later,
        onScheduled: (_, id) async => onScheduled?.call(id),
      ),
    ),
  );
  await _settle(tester, 30);
  return selection;
}

DateTime _tomorrow() => StockholmSchedule.clampPickup(
  StockholmSchedule.stockholmNow().add(const Duration(days: 1)),
);

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    L10n.use('en');
    // The kept terms: the app's own controller reads them in a test, where
    // the app has no server.
    SharedPreferences.setMockInitialValues({
      for (final country in ['SE', 'FR'])
        PrefsLegalStore.textsKey(country): jsonEncode({
          ..._legal,
          'country': country,
        }),
    });
    AppScope.instance.legal.signedIn();
  });
  tearDown(() {
    AppScope.instance.legal.signedOut();
    L10n.use('en');
  });

  for (final lang in ['en', 'sv', 'fr']) {
    test('$lang: the words of a ride now', () {
      L10n.use(lang);
      const refused = ApiError(
        code: 'conflict',
        message: 'x',
        statusCode: 409,
        reason: 'terms_not_accepted',
      );
      expect(
        reservationErrorMessage(refused, ReservationAction.book),
        L10n.current.bookingFailed,
      );
    });
  }

  testWidgets('for later: the terms page opens', (tester) async {
    final server = _Server();
    await _open(tester, server, later: _tomorrow());
    expect(_page, findsNothing, reason: 'set-up: nothing asked before');
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    final seen = await _settle(tester, 40);
    final shown = _page.evaluate().length;
    await _close(tester);
    expect(server.tripBodies, hasLength(1), reason: 'set-up: it was sent');
    expect(server.tripBodies.single['kind'], 'scheduled');
    expect(seen, isNot(contains(_wrongWords)));
    expect(shown, 1, reason: 'the terms page');
  });

  testWidgets('for later: after "I accept" the booking is as it was left and '
      'is booked once', (tester) async {
    final server = _Server();
    final legal = RiderLegalController(
      api: server.api,
      store: MemoryLegalStore(),
      country: () async => 'SE',
    );
    addTearDown(legal.dispose);
    legal.signedIn();
    final ids = <String>[];
    final selection = await _open(
      tester,
      server,
      legal: legal,
      later: _tomorrow(),
      onScheduled: ids.add,
    );
    Object? chosen() => (
      selection.scheduledFor,
      selection.selectedRideId,
      selection.selectedPaymentItem()?.brand,
    );
    final before = chosen();
    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await _settle(tester, 40);
    expect(_page, findsOneWidget);
    expect(server.booked, 0);
    expect(chosen(), before);

    await tester.tap(find.byKey(const Key('legal-accept-button')));
    await _settle(tester, 20);
    expect(server.accepted, isTrue);
    expect(_page, findsNothing, reason: 'accepted: back to the booking');
    expect(find.byType(SelectRide), findsOneWidget);
    expect(chosen(), before);
    expect(server.tripBodies, hasLength(1), reason: 'nothing sent by itself');

    await tester.tap(find.text(L10n.current.ctaSchedule('Movera')));
    await _settle(tester, 40);
    await _close(tester);
    expect(server.booked, 1);
    expect(ids, ['trp_1']);
    // The refused request booked nothing: a new booking, a new key.
    expect(server.keys, hasLength(2));
    expect(server.keys.toSet(), hasLength(2));
    for (final field in ['scheduledAt', 'categoryId', 'paymentMethod']) {
      expect(server.tripBodies.last[field], server.tripBodies.first[field]);
    }
  });

  testWidgets('control: a ride now is as before', (tester) async {
    final server = _Server();
    await _open(tester, server);
    await tester.tap(find.text(L10n.current.ctaSelect('Movera')));
    await _settle(tester, 20);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    final seen = await _settle(tester, 40);
    final shown = _page.evaluate().length;
    await _close(tester);
    expect(server.tripBodies, hasLength(1), reason: 'set-up: it was sent');
    expect(server.tripBodies.single['kind'], 'live');
    expect(seen, contains(L10n.current.bookingFailed));
    expect(shown, 1, reason: 'the terms page');
  });
}
