import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/payments/application/payment_switch_controller.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart';

/// Payment screens against the server (worker 5, 2026-12-22): what the app
/// sends when a ride that exists is changed or booked again, and what the
/// rider reads when the server (movera-server b2b9b248) wants the bank's
/// check or the card is refused. Stand-in server only.
const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);
const _pickup = LatLng(59.3293, 18.0686);
const _drop = LatLng(59.3326, 18.0649);
const _fare = 25900;

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// The 402 of rideCard.ts / extraHold.ts.
http.Response _refusal(String reason) => _json({
  'code': 'conflict',
  'message': 'm',
  'reason': reason,
  if (reason == 'payment_action_required')
    'details': ['paymentIntentId:pi_check1'],
}, 402);

class _Server {
  final trips = <Map<String, dynamic>>[];
  final raises = <Map<String, dynamic>>[];
  final patches = <Map<String, dynamic>>[];
  final refusals = <String>[];
  final checks = <String>[];
  final sheets = <Money>[];
  static int _n = 0;

  late final http.Client client = MockClient((request) async {
    final path = request.url.path;
    Map<String, dynamic> body() =>
        jsonDecode(request.body) as Map<String, dynamic>;
    if (request.method == 'POST' && path == '/api/v1/quotes') {
      final b = body();
      return _json({
        'quotes': [
          {
            'quoteId': 'qte_again_${++_n}',
            'categoryId': 'economy',
            'total': {'amountMinor': _fare, 'currency': 'SEK'},
            'cardHold': {
              'amount': {'amountMinor': _fare * 12 ~/ 10, 'currency': 'SEK'},
            },
            'fareLines': <Object>[],
            'expiresAt': DateTime.now()
                .toUtc()
                .add(const Duration(minutes: 5))
                .toIso8601String(),
            'pickup': b['pickup'],
            'dropoff': b['dropoff'],
            'stops': b['stops'],
          },
        ],
      });
    }
    if (request.method == 'POST' && path == '/api/v1/trips') {
      final b = body();
      trips.add(b);
      if (refusals.isNotEmpty) return _refusal(refusals.removeAt(0));
      // rideCard.ts:122 placeCardHold.
      if (b['paymentMethod'] != 'cash' && b['paymentMethodId'] == null) {
        return _json({
          'code': 'invalid_request',
          'message': 'Choose a card first.',
          'reason': 'payment_method_required',
        }, 400);
      }
      return _json(_trip('trp_again_${trips.length}', b), 201);
    }
    if (request.method == 'POST' && path.endsWith('/raise-price')) {
      raises.add(body());
      if (refusals.isNotEmpty) return _refusal(refusals.removeAt(0));
      return _json({
        ..._trip('trp_1', const {'paymentMethod': 'card'}),
        'version': 5,
        'fare': {'amountMinor': _fare + 2000, 'currency': 'SEK'},
      });
    }
    if (request.method == 'PATCH' && path == '/api/v1/trips/trp_1') {
      patches.add(body());
      if (refusals.isNotEmpty) return _refusal(refusals.removeAt(0));
      return _json({
        ..._trip('trp_1', const {'paymentMethod': 'card'}),
        'version': 5,
      });
    }
    return _json({'code': 'not_found', 'message': 'no such route'}, 404);
  });

  static Map<String, dynamic> _trip(String id, Map<String, dynamic> b) => {
    'tripId': id,
    'kind': 'live',
    'status': 'searching',
    'version': 1,
    'categoryId': 'economy',
    'createdAt': DateTime.now().toUtc().toIso8601String(),
    'pickup': b['pickup'],
    'dropoff': b['dropoff'],
    'stops': b['stops'] ?? <Object>[],
    'fare': {'amountMinor': _fare, 'currency': 'SEK'},
    'paymentMethod': b['paymentMethod'],
    'paymentMethodId': b['paymentMethodId'],
  };

  ApiClient api() => ApiClient(client: client, env: _live);
}

class _Confirmer implements CardActionConfirmer {
  _Confirmer(this.server, this.result);
  final _Server server;
  final CardActionResult result;

  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    server.checks.add(paymentIntentId);
    return result;
  }
}

/// The app's booking with the phone's sheet and the bank's screen faked.
class _Booking extends BookingController {
  _Booking(this.server)
    : super(
        store: BookingRepository(
          coordinator: BookingCoordinator(api: server.api()),
        ),
      );
  final _Server server;

  @override
  CardActionConfirmer get cardActionConfirmer =>
      _Confirmer(server, const CardActionSucceeded());

  @override
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        server.sheets.add(amount);
        return (
          paymentMethodId: 'pm_sheet_${server.sheets.length}',
          cancelled: false,
        );
      };
}

class _Sheet implements PlatformPaySheet {
  final asked = <Money>[];

  @override
  Future<PlatformPayResult> paymentMethodFor({
    required Money amount,
    required String label,
    required String currency,
  }) async {
    asked.add(amount);
    return const PlatformPaySucceeded('pm_sheet_1');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Geo implements GeocodingRepository {
  @override
  Future<PlaceResult?> forward(String query) async => null;

  @override
  Future<String?> reverse(GeoPoint point) async => 'Sergels torg 1';
}

RideSnapshot _snapshot(String id, String brand) => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg 1',
  destinationAddress: 'Odenplan 2',
  pickupLat: _pickup.latitude,
  pickupLng: _pickup.longitude,
  destinationLat: _drop.latitude,
  destinationLng: _drop.longitude,
  rideType: 'Movera',
  categoryId: 'economy',
  price: _fare / 100,
  paymentMethod: brand,
  paymentMethodId: brand,
  rideId: id,
);

List<String> _texts(WidgetTester tester) => [
  for (final e in find.byType(Text).evaluate())
    ?((e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText()),
];

Future<void> _frames(WidgetTester tester, [int count = 30]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _brands = [
  ('cash', 'cash', null),
  ('card:pm_visa', 'card', 'pm_visa'),
  ('card:pm_mc', 'card', 'pm_mc'),
  ('apple', 'apple_pay', 'pm_sheet_1'),
  ('google_pay', 'google_pay', 'pm_sheet_1'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    useBlankMaps();
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });

  group('raised offer', () {
    Future<(bool, FindingDriverController, _Server)> raise(
      List<String> refusals,
    ) async {
      final server = _Server()..refusals.addAll(refusals);
      final realtime = MockRideRealtime(assignAfter: const Duration(days: 1));
      final ride = RideSession()..rideId = 'trp_1';
      ride.observeProjectionVersion('trp_1', 4);
      final controller = FindingDriverController(
        realtime: realtime,
        ride: ride,
        store: FindingDriverRepository(),
        api: server.api(),
        delayedAfter: Duration.zero,
      );
      addTearDown(realtime.dispose);
      addTearDown(controller.dispose);
      controller.start(
        snapshot: _snapshot('trp_1', 'card:pm_visa'),
        onTick: (_) {},
        onMatched: () {},
      );
      final done = await controller.confirmPriceIncrease(20);
      debugPrint(
        'ROW raise $refusals -> sent ${server.raises} done=$done '
        'says "${controller.editFeedback}"',
      );
      return (done, controller, server);
    }

    test('control: the raise is sent without a payment field', () async {
      final (done, controller, server) = await raise([]);
      expect(done, isTrue);
      expect(server.raises.single.keys.toSet(), {
        'increase',
        'expectedVersion',
      });
      expect(controller.currentPrice, _fare / 100 + 20);
    });

    test(
      'the bank wants a check: the same raise is sent again after it',
      () async {
        final (_, controller, server) = await raise([
          'payment_action_required',
        ]);
        expect(controller.editFeedback, isNot(L10n.current.editOfferFailed));
        expect(server.raises, hasLength(2));
      },
    );

    test('the card is refused: the rider reads that', () async {
      final (done, controller, server) = await raise(['payment_declined']);
      expect(done, isFalse);
      expect(server.raises, hasLength(1));
      expect(controller.editFeedback, isNot(L10n.current.editOfferFailed));
    });
  });

  group('dearer route change', () {
    Future<(Object?, _Server)> change(List<String> refusals) async {
      final server = _Server()..refusals.addAll(refusals);
      final session = RideSession()..rideId = 'trp_1';
      session.observeProjectionVersion('trp_1', 4);
      final controller = RouteChangeController(
        api: server.api(),
        geocoding: _Geo(),
        session: session,
        zoneAllows: true,
      );
      final at = GeoPoint(_drop.latitude, _drop.longitude);
      Object? error;
      try {
        await controller.propose(
          ride: _snapshot('trp_1', 'card:pm_visa'),
          quote: RouteChangeQuote(
            pickupAddress: 'Sergels torg 1',
            pickupPoint: GeoPoint(_pickup.latitude, _pickup.longitude),
            destinationAddress: 'Arlanda',
            destinationPoint: at,
            stops: const [],
            oldPriceKr: 259,
            newPriceKr: 600,
            routeQuoteId: 'rq_1',
          ),
        );
      } catch (e) {
        error = e;
      }
      debugPrint(
        'ROW route $refusals -> sent ${server.patches} '
        'says "${error is RouteChangeException ? error.message : error}"',
      );
      return (error, server);
    }

    test('control: sent with the quote only', () async {
      final (error, server) = await change([]);
      expect(error, isNull);
      expect(server.patches.single, {
        'expectedVersion': 4,
        'routeQuoteId': 'rq_1',
      });
    });

    test('the bank wants a check: the same change is sent again with the '
        'checked hold', () async {
      final (error, server) = await change(['payment_action_required']);
      expect(error, isNull);
      expect(server.patches, hasLength(2));
      expect(server.patches.last['paymentIntentId'], 'pi_check1');
    });

    test('the card is refused: the rider reads that', () async {
      final (error, server) = await change(['payment_declined']);
      expect(server.patches, hasLength(1));
      expect(
        (error! as RouteChangeException).message,
        isNot(L10n.current.routeChangeRefused),
      );
    });
  });

  group('payment change of a ride', () {
    for (final (brand, method, id) in _brands) {
      test('to $brand', () async {
        final server = _Server();
        final session = RideSession()..observeProjectionVersion('trp_1', 4);
        final sheet = _Sheet();
        await PaymentSwitchController(
          api: server.api(),
          session: session,
          confirmer: _Confirmer(server, const CardActionSucceeded()),
          walletSheet: sheet,
        ).switchTo(
          tripId: 'trp_1',
          brand: brand,
          price: const Money(_fare, 'SEK'),
        );
        debugPrint('ROW switch $brand -> ${server.patches}');
        expect(server.patches.single, {
          'expectedVersion': 4,
          'paymentMethod': method,
          'paymentMethodId': ?id,
        });
        expect(sheet.asked, hasLength(id == 'pm_sheet_1' ? 1 : 0));
      });
    }

    test('the bank wants a check: sent again with the checked hold', () async {
      final server = _Server()..refusals.add('payment_action_required');
      final session = RideSession()..observeProjectionVersion('trp_1', 4);
      await PaymentSwitchController(
        api: server.api(),
        session: session,
        confirmer: _Confirmer(server, const CardActionSucceeded()),
      ).switchTo(tripId: 'trp_1', brand: 'card:pm_visa');
      expect(server.checks, ['pi_check1']);
      expect(server.patches.last['paymentMethodId'], 'pi_check1');
    });
  });

  group('Search again after no driver was found', () {
    Future<_Server> again(
      WidgetTester tester,
      String brand, {
      List<String> refusals = const [],
      Future<void> Function(BookingController booking)? before,
    }) async {
      phone(tester);
      final server = _Server()..refusals.addAll(refusals);
      final booking = _Booking(server);
      await before?.call(booking);
      final realtime = MockRideRealtime(assignAfter: const Duration(days: 1));
      addTearDown(realtime.dispose);
      AppScope.instance.ride
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..restoreFromBackend(RideStatus.findingDriver, id: 'trp_1')
        ..bookedCategoryId = 'economy'
        ..bookedPaymentMethodId = brand;
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (_, _) => MaterialApp(
            navigatorKey: moveraNavigatorKey,
            home: const Scaffold(body: Text('home root')),
          ),
        ),
      );
      unawaited(
        moveraNavigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => FindingDrivers(
              pickupAddress: 'Sergels torg 1',
              destinationAddress: 'Odenplan 2',
              pickupPosition: _pickup,
              destinationPosition: _drop,
              rideType: 'Movera',
              price: _fare / 100,
              paymentMethod: brand,
              paymentMethodId: brand,
              realtime: realtime,
              controller: FindingDriverController(
                realtime: realtime,
                api: server.api(),
              ),
              booking: booking,
            ),
          ),
        ),
      );
      await _frames(tester, 10);
      server.trips.clear();
      realtime.emit(RideStatus.noDriverFound);
      await _frames(tester, 15);
      expect(find.text('Search again'), findsOneWidget, reason: 'set-up');
      await tester.tap(find.text('Search again'));
      final seen = <String>{};
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        seen.addAll(_texts(tester));
      }
      debugPrint(
        'ROW again-finding $brand $refusals -> '
        '${[for (final b in server.trips) (b['paymentMethod'], b['paymentMethodId'], b['walletFirst'], b['cardHoldShown'])]} '
        'sheets=${server.sheets.length} checks=${server.checks} '
        'failedText=${seen.contains(L10n.current.rebookFailed)} '
        'searching=${find.byType(FindingDrivers).evaluate().isNotEmpty}',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      return server;
    }

    for (final (brand, method, id) in _brands) {
      testWidgets('with $brand', (tester) async {
        final server = await again(tester, brand);
        final body = server.trips.first;
        expect(body['paymentMethod'], method);
        expect(body['paymentMethodId'], id);
      });
    }

    testWidgets('Apple Pay: the sheet of the ended ride is not used again', (
      tester,
    ) async {
      final server = await again(
        tester,
        'apple',
        // The ride before: booked with its sheet, as Choose a ride does.
        // Nothing forgets that sheet after a booking that went through
        // (select_ride_book_now.dart clears it on a failure only).
        before: (booking) async {
          const fare = Money(_fare, 'SEK');
          booking.useWalletSheetPaymentMethod(
            'apple_pay',
            'pm_of_the_ended_ride',
            fare,
          );
          final quote = await booking.freshQuote(
            rideType: 'economy',
            pickupAddress: 'Sergels torg 1',
            destinationAddress: 'Odenplan 2',
            pickupLat: _pickup.latitude,
            pickupLng: _pickup.longitude,
            destinationLat: _drop.latitude,
            destinationLng: _drop.longitude,
          );
          await booking.submitFinding(
            pickupAddress: 'Sergels torg 1',
            destinationAddress: 'Odenplan 2',
            pickupLat: _pickup.latitude,
            pickupLng: _pickup.longitude,
            destinationLat: _drop.latitude,
            destinationLng: _drop.longitude,
            rideType: 'economy',
            price: fare.major,
            quoteId: quote.id,
            quoteSignedPayload: quote.signedPayload,
            quoteExpiresAt: quote.expiresAt,
            quoteTotalMinor: quote.totalMinor,
            quoteCurrency: quote.currency,
            paymentMethod: 'apple',
          );
        },
      );
      expect(
        server.trips.first['paymentMethodId'],
        isNot('pm_of_the_ended_ride'),
      );
    });

    testWidgets('the bank wants a check: sent again with the checked hold', (
      tester,
    ) async {
      final server = await again(
        tester,
        'card:pm_visa',
        refusals: ['payment_action_required'],
      );
      expect(server.checks, ['pi_check1']);
      expect(server.trips, hasLength(2));
    });
  });

  group('Search again after a no-show', () {
    Future<(_Server, Set<String>)> again(
      WidgetTester tester,
      String brand, {
      List<String> refusals = const [],
    }) async {
      phone(tester);
      final server = _Server()..refusals.addAll(refusals);
      final realtime = MockRideRealtime(assignAfter: const Duration(days: 1));
      addTearDown(realtime.dispose);
      await RideSnapshotStore.save(
        _snapshot(
          'trp_1',
          brand,
        ).copyWith(status: RideStatus.driverAssigned, savedAt: DateTime.now()),
      );
      AppScope.instance.ride
        ..suppressRestore = false
        ..authoritativeVersion = null
        ..authoritativeUpdatedAt = null
        ..restoreFromBackend(RideStatus.driverAssigned, id: 'trp_1')
        ..bookedCategoryId = 'economy'
        ..bookedPaymentMethodId = brand;
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (_, _) => MaterialApp(
            navigatorKey: moveraNavigatorKey,
            home: const Scaffold(body: Text('home root')),
          ),
        ),
      );
      unawaited(
        moveraNavigatorKey.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => WaitingForDriver(
              pickupAddress: 'Sergels torg 1',
              destinationAddress: 'Odenplan 2',
              pickupPosition: _pickup,
              destinationPosition: _drop,
              rideType: 'Movera',
              price: _fare / 100,
              paymentMethod: brand,
              categoryId: 'economy',
              realtime: realtime,
              booking: _Booking(server),
            ),
          ),
        ),
      );
      await _frames(tester, 6);
      for (final step in [
        RideStatus.driverArriving,
        RideStatus.driverWaiting,
        RideStatus.noShow,
      ]) {
        realtime.emit(
          step,
          latitude: _pickup.latitude,
          longitude: _pickup.longitude,
        );
        await _frames(tester, 6);
      }
      await _frames(tester, 12);
      expect(find.text('Search again'), findsOneWidget, reason: 'set-up');
      await tester.tap(find.text('Search again'));
      final seen = <String>{};
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        seen.addAll(_texts(tester));
      }
      debugPrint(
        'ROW again-noshow $brand $refusals -> '
        '${[for (final b in server.trips) (b['paymentMethod'], b['paymentMethodId'], b['walletFirst'], b['cardHoldShown'])]} '
        'sheets=${server.sheets.length} checks=${server.checks} '
        'failedText=${seen.contains(L10n.current.rebookFailed)} '
        'searching=${find.byType(FindingDrivers).evaluate().isNotEmpty}',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      return (server, seen);
    }

    for (final (brand, method, id) in _brands) {
      testWidgets('with $brand', (tester) async {
        final (server, _) = await again(tester, brand);
        final body = server.trips.first;
        expect(body['paymentMethod'], method);
        expect(body['paymentMethodId'], id);
      });
    }

    testWidgets('the bank wants a check: sent again with the checked hold', (
      tester,
    ) async {
      final (server, _) = await again(
        tester,
        'card:pm_visa',
        refusals: ['payment_action_required'],
      );
      expect(server.checks, ['pi_check1']);
      expect(server.trips, hasLength(2));
    });

    testWidgets('the card is refused: the rider reads that', (tester) async {
      final (server, seen) = await again(
        tester,
        'card:pm_visa',
        refusals: ['payment_declined'],
      );
      expect(server.trips, hasLength(1));
      expect(seen, isNot(contains(L10n.current.rebookFailed)));
    });
  });
}
