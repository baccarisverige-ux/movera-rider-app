// PROMOTIONS price (contract 0.18.213): after the trip's fare changes while
// the rider is still before boarding (a raise, an upgrade, a route change)
// the discount shown is the fresh trip's own: the answer's fare lines, else
// the whole trip read again at once. Before boarding the server may drop
// the Movera discount line after a route change or an upgrade (boarding
// applies it again): the screen then shows the full fare. A discount is
// never kept or made up without a discount line on the fresh trip. A trip
// without a promotion makes no extra request.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/features/promotions/data/trip_discount_refresh.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'promo_kit.dart';

const _id = 'ride-promo';

Map<String, Object?> _sek(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

/// Answers every request with [handler]; other reads get a 404.
class _Server extends http.BaseClient {
  _Server(this.handler);
  final http.Response? Function(http.BaseRequest) handler;
  final requests = <http.BaseRequest>[];

  /// Whole reads of the trip (`GET /rides/{id}`), not its sub-resources.
  int get tripReads => requests
      .where((r) => r.method == 'GET' && r.url.path == '/api/v1/rides/$_id')
      .length;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final r = handler(request) ?? http.Response('{"code":"not_found"}', 404);
    return http.StreamedResponse(
      Stream.value(utf8.encode(r.body)),
      r.statusCode,
      headers: {'content-type': 'application/json'},
    );
  }
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

/// The trip as the server answers: fare [fare]; with [off] its Movera
/// discount line; [lines] false leaves the fare lines out altogether.
Map<String, Object?> _trip(int fare, {int? off, bool lines = true}) => {
  'id': _id,
  'status': 'findingDriver',
  'version': 2,
  'fare': _sek(fare),
  if (lines)
    'fareLines': [
      {'code': 'base', 'amount': _sek(fare)},
      if (off != null) promoFareLine(off),
    ],
};

RideSnapshot _ride({int discountMinor = promoOff}) => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg 1',
  destinationAddress: 'Klockarvägen 37',
  pickupLat: 59.3326,
  pickupLng: 18.0649,
  destinationLat: 59.2411,
  destinationLng: 17.6031,
  rideType: 'Movera',
  price: promoFull / 100,
  moveraDiscountMinor: discountMinor,
  currency: 'SEK',
  paymentMethod: 'cash',
  rideId: _id,
  bookedFareMinor: promoFull,
);

FindingDriverController _finding(http.Client client, RideSnapshot s) {
  final rt = MockRideRealtime(assignAfter: const Duration(days: 1));
  addTearDown(rt.dispose);
  final controller = FindingDriverController(
    realtime: rt,
    ride: RideSession()..rideId = s.rideId,
    store: FindingDriverRepository(),
    api: ApiClient(client: client),
    delayedAfter: Duration.zero,
    priceBumpAfter: Duration.zero,
  );
  addTearDown(controller.dispose);
  controller.start(snapshot: s, onTick: (_) {}, onMatched: () {});
  return controller;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  group('raise ("add money") while searching', () {
    /// The raise answers [raised]; a whole trip read answers [read].
    _Server server({
      required Map<String, Object?> raised,
      http.Response? Function()? read,
    }) => _Server((request) {
      if (request.method == 'PATCH') return _json({'ride': raised});
      if (request.method == 'GET' && request.url.path == '/api/v1/rides/$_id') {
        return read?.call();
      }
      return null;
    });

    test('the answer carries the fare lines: the new fare less the '
        'answer\'s own discount, no extra read', () async {
      final s = server(raised: _trip(27000, off: 5400));
      final c = _finding(s, _ride());
      expect(c.payPrice, 200);
      expect(await c.confirmPriceIncrease(20), isTrue);
      expect(c.currentPrice, 270);
      expect(c.moveraDiscountMinor, 5400);
      expect(c.payPrice, 216);
      // The rider reads what they pay, not the full fare.
      expect(c.offerConfirmation, contains(kr(21600)));
      expect(c.offerConfirmation, isNot(contains(kr(27000))));
      expect(s.tripReads, 0);
    });

    test('the answer has no fare lines: the trip is read again at once and '
        'its discount line is shown', () async {
      final s = server(
        raised: _trip(27000, lines: false),
        read: () => _json({'ride': _trip(27000, off: promoOff)}),
      );
      final c = _finding(s, _ride());
      expect(await c.confirmPriceIncrease(20), isTrue);
      expect(s.tripReads, 1);
      expect(c.currentPrice, 270);
      expect(c.moveraDiscountMinor, promoOff);
      expect(c.payPrice, 220);
      expect(c.offerConfirmation, contains(kr(22000)));
    });

    test('the fresh trip has no discount line: the full fare is shown, the '
        'old discount is not kept', () async {
      final s = server(
        raised: _trip(27000, lines: false),
        read: () => _json({'ride': _trip(27000)}),
      );
      final c = _finding(s, _ride());
      expect(await c.confirmPriceIncrease(20), isTrue);
      expect(s.tripReads, 1);
      expect(c.moveraDiscountMinor, 0);
      expect(c.payPrice, 270);
      expect(c.offerConfirmation, contains(kr(27000)));
    });

    test(
      'the answer says "no discount line" itself: full fare, no read',
      () async {
        final s = server(raised: _trip(27000));
        final c = _finding(s, _ride());
        expect(await c.confirmPriceIncrease(20), isTrue);
        expect(s.tripReads, 0);
        expect(c.moveraDiscountMinor, 0);
        expect(c.payPrice, 270);
      },
    );

    test(
      'the trip cannot be read: no discount is shown (never invented)',
      () async {
        final s = server(
          raised: _trip(27000, lines: false),
          read: () => _json({'code': 'bad_request'}, 400),
        );
        final c = _finding(s, _ride());
        expect(await c.confirmPriceIncrease(20), isTrue);
        expect(c.moveraDiscountMinor, 0);
        expect(c.payPrice, 270);
      },
    );

    test('a trip without a promotion: as before, no extra read', () async {
      final s = server(raised: _trip(27000, lines: false));
      final c = _finding(s, _ride(discountMinor: 0));
      expect(await c.confirmPriceIncrease(20), isTrue);
      expect(s.tripReads, 0);
      expect(c.currentPrice, 270);
      expect(c.payPrice, 270);
      expect(c.offerConfirmation, contains(kr(27000)));
    });
  });

  group('upgrade while searching', () {
    UpgradeQuote offer() => UpgradeQuote.fromJson({
      'kind': 'category',
      'fromCategoryId': 'economy',
      'toCategoryId': 'comfort',
      'upgradeQuoteId': 'upq_1',
      'fare': _sek(30000),
      'difference': _sek(5000),
      'etaMinutes': 4,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(seconds: 30))
          .toIso8601String(),
    })!;

    test('the offer counts from what the rider pays; without a discount it '
        'is the server\'s offer itself', () {
      final shown = offer().paying(promoOff);
      expect(shown.fare, const Money(25000, 'SEK'));
      expect(shown.difference, const Money(5000, 'SEK'));
      expect(shown.upgradeQuoteId, 'upq_1');
      expect(shown.etaMinutes, 4);
      final plain = offer();
      expect(identical(plain.paying(0), plain), isTrue);
      expect(offer().paying(99999).fare, const Money(0, 'SEK'));
    });

    testWidgets('the confirm sheet: now 200 kr crossed out, then 250 kr, '
        '+50 kr (not 250 / 300)', (tester) async {
      final shown = offer().paying(promoOff);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpgradeConfirmSheet(
              quote: shown,
              fromName: 'Movera',
              toName: 'Comfort',
              // As the screen works it out: the offer less its difference.
              currentFare: Money(
                shown.fare!.amountMinor - shown.difference!.amountMinor,
                'SEK',
              ),
            ),
          ),
        ),
      );
      expect(find.text(kr(20000)), findsOneWidget);
      expect(find.text(kr(25000)), findsOneWidget);
      expect(find.text('+${kr(5000)}'), findsOneWidget);
      expect(find.text(kr(30000)), findsNothing);
    });

    _Server server(Map<String, Object?> upgraded) => _Server((request) {
      if (request.method == 'POST' && request.url.path.endsWith('/upgrade')) {
        return _json(upgraded);
      }
      return null;
    });

    test('confirmed, the answer keeps the discount line: the new fare less '
        'it is shown at once', () async {
      final c = _finding(server(_trip(30000, off: promoOff)), _ride());
      expect(await c.confirmUpgrade('upq_1'), isA<UpgradeConfirmed>());
      expect(c.currentPrice, 300);
      expect(c.moveraDiscountMinor, promoOff);
      expect(c.payPrice, 250);
    });

    test('confirmed, the upgrade dropped the discount line (the server '
        'applies it again at boarding): the full new fare is shown', () async {
      final c = _finding(server(_trip(30000)), _ride());
      expect(await c.confirmUpgrade('upq_1'), isA<UpgradeConfirmed>());
      expect(c.currentPrice, 300);
      expect(c.moveraDiscountMinor, 0);
      expect(c.payPrice, 300);
    });

    test('a trip without a promotion is left as before', () async {
      final c = _finding(server(_trip(30000)), _ride(discountMinor: 0));
      expect(await c.confirmUpgrade('upq_1'), isA<UpgradeConfirmed>());
      expect(c.currentPrice, promoFull / 100);
      expect(c.payPrice, promoFull / 100);
    });
  });

  group('route change accepted (searching or waiting)', () {
    const change = TripRouteChange(
      changeId: 'chg_1',
      status: 'accepted',
      total: Money(28000, 'SEK'),
    );

    _Server server(http.Response? Function() read) => _Server((request) {
      if (request.method == 'GET' && request.url.path == '/api/v1/rides/$_id') {
        return read();
      }
      return null;
    });

    test('the trip is read again at once: the new price less the fresh '
        'trip\'s discount line', () async {
      final s = server(() => _json({'ride': _trip(28000, off: 5600)}));
      final updated = await RouteChangeController.adoptAccepted(
        _ride(),
        change,
        api: ApiClient(client: s),
      );
      expect(s.tripReads, 1);
      expect(updated.price, 280);
      expect(updated.moveraDiscountMinor, 5600);
      expect(updated.payPrice, 224);
      // And it is what the saved ride holds.
      expect((await RideSnapshotStore.read())!.payPrice, 224);
    });

    test('the change dropped the discount line (applied again at boarding): '
        'the full new fare is shown, the old 50 kr is not kept', () async {
      final s = server(() => _json({'ride': _trip(28000)}));
      final updated = await RouteChangeController.adoptAccepted(
        _ride(),
        change,
        api: ApiClient(client: s),
      );
      expect(s.tripReads, 1);
      expect(updated.price, 280);
      expect(updated.moveraDiscountMinor, 0);
      expect(updated.payPrice, 280);
    });

    test(
      'the trip cannot be read: the full new fare (never invented)',
      () async {
        final s = server(() => _json({'code': 'bad_request'}, 400));
        final updated = await RouteChangeController.adoptAccepted(
          _ride(),
          change,
          api: ApiClient(client: s),
        );
        expect(updated.moveraDiscountMinor, 0);
        expect(updated.payPrice, 280);
      },
    );

    test('a trip without a promotion: as before, no read', () async {
      final s = server(() => _json({'ride': _trip(28000, off: 5600)}));
      final updated = await RouteChangeController.adoptAccepted(
        _ride(discountMinor: 0),
        change,
        api: ApiClient(client: s),
      );
      expect(s.tripReads, 0);
      expect(updated.price, 280);
      expect(updated.payPrice, 280);
    });
  });

  test('TripDiscountRefresh: a contract trip (not wrapped in `ride`) is read '
      'the same way', () async {
    final s = _Server((request) {
      if (request.method == 'GET') {
        return _json({
          'tripId': _id,
          'status': 'searching',
          'fare': _sek(28000),
          'fareLines': [promoFareLine(5600)],
        });
      }
      return null;
    });
    expect(
      await TripDiscountRefresh.after(
        lastMinor: promoOff,
        tripId: _id,
        currency: 'SEK',
        fareMajor: 280,
        api: ApiClient(client: s),
      ),
      5600,
    );
  });
}
