import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/payments/application/wallet_ride_approval.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contract 0.18.311 (cardPayments.walletRiderApproval), owner 2026-12-25:
/// on an Apple Pay or Google Pay ride the rider approves their own dearer
/// change (a dearer route, a raised offer, a booked ride changed) in the
/// wallet's sheet. The server answers 402 wallet_no_higher_price when more
/// must be held; the sheet opens once for the ride's NEW total; the same
/// change goes again with walletPaymentMethodId under a new key. The sheet
/// closed: nothing is sent, the ride stays and nothing is said.
enum _A { ok, noHigherPrice, bank, declined, lost }

class _Server {
  _Server(this.answers);
  final List<_A> answers;
  final sent = <(Map<String, dynamic>, String?)>[];
  String wire = 'apple_pay';

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Map<String, Object?> _booked(int version, int fare) => {
    'tripId': 'trp_1',
    'rideId': 'trp_1',
    'kind': 'scheduled',
    'status': 'searching',
    'version': version,
    'categoryId': 'economy',
    'scheduledAt': '2026-11-05T08:00:00Z',
    'createdAt': '2026-11-05T05:00:00Z',
    'updatedAt': '2026-10-26T06:00:00Z',
    'pickup': {'address': 'Sergels torg 1', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {'address': 'Odenplan 2', 'lat': 59.3426, 'lng': 18.0498},
    'stops': <Object>[],
    'fare': {'amountMinor': fare, 'currency': 'SEK'},
    'paymentMethod': wire,
    'paymentMethodId': 'pm_first',
  };

  Map<String, Object?> _refusal(String reason, [List<String>? details]) => {
    'code': 'conflict',
    'message': 'm',
    'reason': reason,
    'details': ?details,
  };

  late final ApiClient api = ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    tokens: _SignedIn(),
    client: MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/v1/quotes') {
        return _json({
          'quotes': [
            {
              'quoteId': 'qte_1',
              'categoryId': 'economy',
              'total': {'amountMinor': 26700, 'currency': 'SEK'},
            },
          ],
        });
      }
      final change =
          path.endsWith('/raise-price') ||
          path.endsWith('/reschedule') ||
          (request.method == 'PATCH' && path == '/api/v1/trips/trp_1');
      if (!change) {
        return path == '/api/v1/trips/trp_1'
            ? _json(_booked(4, 24200))
            : _json({'code': 'OK', 'vehicles': <Object>[]});
      }
      sent.add((
        jsonDecode(request.body) as Map<String, dynamic>,
        request.headers['Idempotency-Key'],
      ));
      return switch (answers.removeAt(0)) {
        _A.ok => _json(_booked(6, 27900)),
        _A.noHigherPrice => _json(_refusal('wallet_no_higher_price'), 402),
        _A.bank => _json(
          _refusal('payment_action_required', ['paymentIntentId:pi_9']),
          402,
        ),
        _A.declined => _json(_refusal('payment_declined'), 402),
        _A.lost => throw http.ClientException('connection lost'),
      };
    }),
  );
}

/// A signed-in rider: a change is only sent again for the same rider.
class _SignedIn implements TokenStore {
  @override
  Future<void> save({required String access, required String refresh}) async {}
  @override
  Future<String?> readRefresh() async => null;
  @override
  Future<void> clear() async {}
  @override
  Future<String?> readAccess() async =>
      'e30.${base64Url.encode(utf8.encode('{"sub":"rdr_1"}'))}.x';
}

class _Confirmer implements CardActionConfirmer {
  final asked = <String>[];
  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    asked.add(paymentIntentId);
    return const CardActionSucceeded();
  }
}

class _Geo implements GeocodingRepository {
  @override
  Future<PlaceResult?> forward(String query) async => null;
  @override
  Future<String?> reverse(GeoPoint point) async => null;
}

/// The phone's sheet: the methods and totals asked, a new pm each time.
class _Sheet {
  _Sheet({this.closed = false, this.none = false});
  bool closed;
  final bool none;
  final asked = <(String, Money)>[];
  void Function()? whileOpen;

  Future<({String? paymentMethodId, bool cancelled})> open({
    required String method,
    required Money total,
    double? pickupLat,
    double? pickupLng,
  }) async {
    asked.add((method, total));
    expect(pickupLat, isNotNull);
    whileOpen?.call();
    return (
      paymentMethodId: closed || none ? null : 'pm_new_${asked.length}',
      cancelled: closed,
    );
  }
}

RideSnapshot _ride(String brand, {int off = 0}) => RideSnapshot(
  status: RideStatus.findingDriver,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg 1',
  destinationAddress: 'Odenplan 2',
  pickupLat: 59.3293,
  pickupLng: 18.0686,
  destinationLat: 59.3426,
  destinationLng: 18.0498,
  rideType: 'Movera',
  categoryId: 'economy',
  price: 259,
  moveraDiscountMinor: off,
  paymentMethod: brand,
  paymentMethodId: brand,
  rideId: 'trp_1',
);

RideSession _session() => RideSession()
  ..rideId = 'trp_1'
  ..observeProjectionVersion('trp_1', 4);

/// One way to make a ride dearer. [run]: null = changed, else the words the
/// rider reads ('' = nothing said).
abstract class _Way {
  _Way(this.server, this.sheet, this.brand, this.confirmer);
  final _Server server;
  final _Sheet sheet;
  final String brand;
  final _Confirmer confirmer;
  Money get total;
  Future<String?> run();
  void dispose() {}
}

class _Raise extends _Way {
  _Raise(super.server, super.sheet, super.brand, super.confirmer) {
    controller = FindingDriverController(
      realtime: realtime,
      ride: _session(),
      store: FindingDriverRepository(),
      api: server.api,
      delayedAfter: Duration.zero,
      confirmer: confirmer,
      walletApproval: sheet.open,
    );
    // 20 kr of it Movera pays: the sheet shows what the rider pays.
    controller.start(
      snapshot: _ride(brand, off: 2000),
      onTick: (_) {},
      onMatched: () {},
    );
  }
  final realtime = MockRideRealtime(assignAfter: const Duration(days: 1));
  late final FindingDriverController controller;
  @override
  Money get total => const Money(25900, 'SEK');
  @override
  Future<String?> run() async => await controller.confirmPriceIncrease(20)
      ? null
      : controller.editFeedback;
  @override
  void dispose() {
    controller.dispose();
    realtime.dispose();
  }
}

class _Route extends _Way {
  _Route(super.server, super.sheet, super.brand, super.confirmer);
  late final controller = RouteChangeController(
    confirmer: confirmer,
    walletApproval: sheet.open,
    api: server.api,
    geocoding: _Geo(),
    session: _session(),
    zoneAllows: true,
  );
  @override
  Money get total => const Money(60050, 'SEK');
  @override
  Future<String?> run() async {
    try {
      await controller.propose(
        ride: _ride(brand),
        quote: const RouteChangeQuote(
          pickupAddress: 'Sergels torg 1',
          pickupPoint: GeoPoint(59.3293, 18.0686),
          destinationAddress: 'Arlanda',
          destinationPoint: GeoPoint(59.6519, 17.9186),
          stops: [],
          oldPriceKr: 259,
          newPriceKr: 600.5,
          newTotalMinor: 60050,
          routeQuoteId: 'rq_1',
        ),
      );
      return null;
    } on RouteChangeException catch (error) {
      return error.message;
    }
  }
}

class _Booked extends _Way {
  _Booked(super.server, super.sheet, super.brand, super.confirmer);
  late final repo = ApiReservationRepository(
    api: server.api,
    confirmer: confirmer,
    walletApproval: sheet.open,
  );
  @override
  Money get total => const Money(26700, 'SEK');
  @override
  Future<String?> run() async {
    try {
      await repo.updateReservation('trp_1', const ReservationPatch(price: 267));
      return null;
    } on WalletApprovalClosed {
      return '';
    } on ApiError catch (error) {
      return error.detail;
    } catch (error) {
      return '$error';
    }
  }
}

typedef _Make =
    _Way Function(_Server, _Sheet, String brand, _Confirmer confirmer);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => L10n.use('en'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });

  final ways = <(String, _Make)>[
    ('a raised offer', _Raise.new),
    ('a dearer route', _Route.new),
    ('a booked ride changed', _Booked.new),
  ];
  for (final (name, make) in ways) {
    group(name, () {
      late _Confirmer confirmer;
      _Way open(_Server server, _Sheet sheet, [String brand = 'apple']) {
        server.wire = brand == 'apple' ? 'apple_pay' : brand;
        confirmer = _Confirmer();
        final way = make(server, sheet, brand, confirmer);
        addTearDown(way.dispose);
        return way;
      }

      for (final (brand, wire) in [
        ('apple', 'apple_pay'),
        ('google_pay', 'google_pay'),
      ]) {
        test('$wire: the sheet opens once for the new total; the same change '
            'goes again with the approval, under a new key', () async {
          final server = _Server([_A.noHigherPrice, _A.ok]);
          final sheet = _Sheet();
          final way = open(server, sheet, brand);
          expect(await way.run(), isNull);
          expect(sheet.asked, [(wire, way.total)]);
          expect(server.sent, hasLength(2));
          expect(
            server.sent[0].$1.containsKey('walletPaymentMethodId'),
            isFalse,
          );
          expect(server.sent[1].$1, {
            ...server.sent[0].$1,
            'walletPaymentMethodId': 'pm_new_1',
          });
          expect(server.sent[1].$2, isNot(server.sent[0].$2));
        });
      }

      test('inside what is held: no sheet', () async {
        final server = _Server([_A.ok]);
        final sheet = _Sheet();
        expect(await open(server, sheet).run(), isNull);
        expect(sheet.asked, isEmpty);
        expect(server.sent, hasLength(1));
      });

      test('the sheet closed: nothing more is sent; the next try asks '
          'again', () async {
        final server = _Server([_A.noHigherPrice, _A.noHigherPrice, _A.ok]);
        final sheet = _Sheet(closed: true);
        final way = open(server, sheet);
        final said = await way.run();
        expect(said, isEmpty);
        expect(sheet.asked, hasLength(1));
        expect(server.sent, hasLength(1));
        sheet.closed = false;
        expect(await way.run(), isNull);
        expect(sheet.asked, hasLength(2));
        expect(server.sent, hasLength(3));
      });

      test('the bank asks after the approval: one check, sent again with the '
          'same approval', () async {
        final server = _Server([_A.noHigherPrice, _A.bank, _A.ok]);
        final sheet = _Sheet();
        expect(await open(server, sheet).run(), isNull);
        expect(confirmer.asked, ['pi_9']);
        expect(sheet.asked, hasLength(1));
        expect(server.sent, hasLength(3));
        expect(server.sent[2].$1['walletPaymentMethodId'], 'pm_new_1');
      });

      test('the approval refused: said, and the next try is a new '
          'approval', () async {
        final server = _Server([
          _A.noHigherPrice,
          _A.declined,
          _A.noHigherPrice,
          _A.ok,
        ]);
        final sheet = _Sheet();
        final way = open(server, sheet);
        expect(await way.run(), isNotEmpty);
        expect(server.sent, hasLength(2));
        expect(await way.run(), isNull);
        expect(server.sent[3].$1['walletPaymentMethodId'], 'pm_new_2');
        expect({for (final s in server.sent) s.$2}.length, greaterThan(2));
      });

      test('the answer to the approved change is lost: the same request goes '
          'again, no second sheet', () async {
        final server = _Server([_A.noHigherPrice, _A.lost, _A.lost, _A.ok]);
        final sheet = _Sheet();
        final way = open(server, sheet);
        expect(await way.run(), isNotNull);
        expect(await way.run(), isNull);
        expect(sheet.asked, hasLength(1));
        expect(server.sent, hasLength(4));
        for (final i in [2, 3]) {
          expect(server.sent[i].$1, server.sent[1].$1);
          expect(server.sent[i].$2, server.sent[1].$2);
        }
      });

      test('no sheet on this phone or on the web: as before, nothing more is '
          'sent', () async {
        final server = _Server([_A.noHigherPrice]);
        final sheet = _Sheet(none: true);
        final way = open(server, sheet);
        final said = await way.run();
        if (way is _Booked) {
          expect(said, 'wallet_no_higher_price');
        } else {
          expect(said, L10n.current.walletNoHigherPrice('Apple Pay'));
        }
        expect(sheet.asked, hasLength(1));
        expect(server.sent, hasLength(1));
      });
    });
  }

  test('a booked change whose first answer was lost: the next try still '
      'opens the sheet', () async {
    final server = _Server([_A.lost, _A.lost, _A.noHigherPrice, _A.ok]);
    final sheet = _Sheet();
    final way = _Booked(server, sheet, 'apple', _Confirmer());
    expect(await way.run(), isNotEmpty);
    expect(sheet.asked, isEmpty);
    expect(await way.run(), isNull);
    expect(sheet.asked, [('apple_pay', way.total)]);
    expect(server.sent[3].$1['walletPaymentMethodId'], 'pm_new_1');
  });

  test('a driver takes the ride while the sheet is open: the raise is not '
      'sent again', () async {
    final server = _Server([_A.noHigherPrice]);
    final sheet = _Sheet();
    final way = _Raise(server, sheet, 'apple', _Confirmer());
    addTearDown(way.dispose);
    sheet.whileOpen = () => way.realtime.emit(RideStatus.driverAssigned);
    expect(await way.run(), L10n.current.editOfferTooLate);
    expect(server.sent, hasLength(1));
  });
}
