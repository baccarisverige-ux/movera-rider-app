import 'dart:async';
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
import 'package:movera_rider/features/payments/application/dearer_wallet_sheet.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Contract 0.18.277 cardPayments.bookedDearerWallet (leading session
/// 2026-12-24, money): a ride booked for later by Apple Pay / Google Pay
/// that gets dearer opens the wallet sheet again for the price the server
/// names, and the same change goes again with the new payment method. Not
/// approved: nothing more is sent and the rider reads why. A stand-in
/// server only: it answers as movera-server's extraHold.ts.
const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);
const _old = 25900;
const _new = 60000;

enum _Say { ok, sheet, noSheetNamed, bank, declined, lost }

class _Server {
  _Server(this.answers, {this.method = 'apple_pay'});
  final List<_Say> answers;
  final String method;

  /// (body, Idempotency-Key) of every change of the price.
  final sent = <(Map<String, dynamic>, String?)>[];
  final sheets = <(String, Money, double?)>[];
  final checks = <String>[];

  /// What the rider does on the next sheets; empty: approves.
  final List<bool> closes = [];

  Future<String?> openSheet({
    required String method,
    required Money amount,
    double? pickupLat,
    double? pickupLng,
  }) async {
    sheets.add((method, amount, pickupLat));
    if (closes.isNotEmpty && closes.removeAt(0)) return null;
    return 'pm_new${sheets.length}';
  }

  Map<String, dynamic> trip({int fare = _old, int version = 4}) => {
    'tripId': 'trp_1',
    'rideId': 'trp_1',
    'kind': 'scheduled',
    'status': 'requested',
    'version': version,
    'categoryId': 'economy',
    'scheduledAt': '2027-01-10T08:00:00Z',
    'createdAt': '2026-12-24T06:00:00Z',
    'updatedAt': '2026-12-24T06:00:00Z',
    'pickup': {'address': 'Sergels torg 1', 'lat': 59.3293, 'lng': 18.0686},
    'dropoff': {'address': 'Odenplan 2', 'lat': 59.3426, 'lng': 18.0498},
    'stops': <Object>[],
    'fare': {'amountMinor': fare, 'currency': 'SEK'},
    'paymentMethod': method,
    'paymentMethodId': 'pm_old',
  };

  late final ApiClient api = ApiClient(
    env: _live,
    tokens: _signedIn(),
    client: MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/v1/quotes') {
        return _json({
          'quotes': [
            {
              'quoteId': 'qte_1',
              'categoryId': 'economy',
              'total': {'amountMinor': _new, 'currency': 'SEK'},
              'fareLines': <Object>[],
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(const Duration(minutes: 5))
                  .toIso8601String(),
            },
          ],
        });
      }
      if (path == '/api/v1/rider/trips') {
        return _json({
          'items': [trip()],
        });
      }
      final change =
          path.endsWith('/raise-price') ||
          path.endsWith('/reschedule') ||
          (request.method == 'PATCH' && path == '/api/v1/trips/trp_1');
      if (!change) return _json(trip());
      sent.add((
        jsonDecode(request.body) as Map<String, dynamic>,
        request.headers['Idempotency-Key'],
      ));
      return switch (answers.removeAt(0)) {
        _Say.ok => _json({
          ...trip(fare: _new, version: 5),
          if (!path.endsWith('/reschedule')) 'status': 'searching',
        }),
        _Say.sheet => _refuse('wallet_no_higher_price', ['walletSheet:$_new']),
        _Say.noSheetNamed => _refuse('wallet_no_higher_price'),
        _Say.bank => _refuse('payment_action_required', [
          'paymentIntentId:pi_check1',
        ]),
        _Say.declined => _refuse('payment_declined'),
        _Say.lost => throw http.ClientException('connection lost'),
      };
    }),
  );

  static http.Response _refuse(String reason, [List<String>? details]) => _json(
    {'code': 'conflict', 'message': 'm', 'reason': reason, 'details': ?details},
    402,
  );

  static http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  List<Object?> get methods => [for (final s in sent) s.$1['paymentMethodId']];
  Set<String?> get keys => {for (final s in sent) s.$2};
}

class _Check implements CardActionConfirmer {
  _Check(this.server);
  final _Server server;
  @override
  Future<CardActionResult> confirm(String paymentIntentId) async {
    server.checks.add(paymentIntentId);
    return const CardActionSucceeded();
  }
}

class _Geo implements GeocodingRepository {
  @override
  Future<PlaceResult?> forward(String query) async => null;
  @override
  Future<String?> reverse(GeoPoint point) async => null;
}

RideSnapshot _ride(String brand) => RideSnapshot(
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
  price: _old / 100,
  paymentMethod: brand == 'apple' ? 'Apple Pay' : 'Google Pay',
  paymentMethodId: brand,
  rideId: 'trp_1',
);

RideSession _session() => RideSession()
  ..rideId = 'trp_1'
  ..observeProjectionVersion('trp_1', 4);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => L10n.use('en'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });

  /// Each change of the price: true = changed, else what the rider reads.
  final changes = <String, Future<Object?> Function(_Server, String brand)>{
    'the booked ride': (server, brand) async {
      final repository = ApiReservationRepository(
        api: server.api,
        confirmer: _Check(server),
        walletSheet: server.openSheet,
      );
      await repository.hydrate();
      return _edit(repository, brand);
    },
    'the route': (server, brand) async {
      try {
        await RouteChangeController(
          api: server.api,
          geocoding: _Geo(),
          session: _session(),
          zoneAllows: true,
          confirmer: _Check(server),
          walletSheet: server.openSheet,
        ).propose(
          ride: _ride(brand),
          quote: const RouteChangeQuote(
            pickupAddress: 'Sergels torg 1',
            pickupPoint: GeoPoint(59.3293, 18.0686),
            destinationAddress: 'Arlanda',
            destinationPoint: GeoPoint(59.6519, 17.9186),
            stops: [],
            oldPriceKr: 259,
            newPriceKr: 600,
            routeQuoteId: 'rq_1',
          ),
        );
        return true;
      } on RouteChangeException catch (error) {
        return error.message;
      }
    },
    'the offer': (server, brand) async {
      final realtime = MockRideRealtime(assignAfter: const Duration(days: 1));
      final controller = FindingDriverController(
        realtime: realtime,
        ride: _session(),
        store: FindingDriverRepository(),
        api: server.api,
        delayedAfter: Duration.zero,
        confirmer: _Check(server),
        walletSheet: server.openSheet,
      );
      controller.start(
        snapshot: _ride(brand),
        onTick: (_) {},
        onMatched: () {},
      );
      final raised = await controller.confirmPriceIncrease(20);
      final said = controller.editFeedback;
      controller.dispose();
      realtime.dispose();
      return raised ? true : said;
    },
  };

  for (final MapEntry(key: what, value: change) in changes.entries) {
    group('$what gets dearer', () {
      for (final (brand, method, name) in const [
        ('apple', 'apple_pay', 'Apple Pay'),
        ('google_pay', 'google_pay', 'Google Pay'),
      ]) {
        test('$name: the sheet opens once for the new price, the same change '
            'goes again with its payment method and its own key', () async {
          final server = _Server([_Say.sheet, _Say.ok], method: method);
          expect(await change(server, brand), isTrue);
          expect(server.sheets, [(method, const Money(_new, 'SEK'), 59.3293)]);
          expect(server.methods, [null, 'pm_new1']);
          expect(server.keys, hasLength(2));
          expect(
            {...server.sent[1].$1}..remove('paymentMethodId'),
            server.sent[0].$1,
          );
        });

        test('$name: the sheet is closed: nothing more is sent, the rider '
            'reads to choose another method', () async {
          final server = _Server([_Say.sheet], method: method)
            ..closes.add(true);
          expect(
            await change(server, brand),
            L10n.current.walletNoHigherPrice(name),
          );
          expect(server.sent, hasLength(1));
        });
      }

      test(
        'the bank wants a check on the new sheet\'s card: one sheet, one '
        'check, the change goes again with the same payment method',
        () async {
          final server = _Server([_Say.sheet, _Say.bank, _Say.ok]);
          expect(await change(server, 'apple'), isTrue);
          expect(server.sheets, hasLength(1));
          expect(server.checks, ['pi_check1']);
          expect(server.methods, [null, 'pm_new1', 'pm_new1']);
        },
      );

      test('the new sheet\'s card is refused: said so, no second sheet by '
          'itself', () async {
        final server = _Server([_Say.sheet, _Say.declined]);
        expect(await change(server, 'apple'), isNot(true));
        expect(server.sheets, hasLength(1));
        expect(server.sent, hasLength(2));
      });

      test('a server that names no price (a ride now, or an older server): '
          'no sheet, as before', () async {
        final server = _Server([_Say.noSheetNamed]);
        expect(
          await change(server, 'apple'),
          L10n.current.walletNoHigherPrice('Apple Pay'),
        );
        expect(server.sheets, isEmpty);
        expect(server.sent, hasLength(1));
      });
    });
  }

  group('the booked ride, tried again', () {
    late ApiReservationRepository repository;
    Future<Object?> again(_Server server) => _edit(repository, 'apple');
    Future<void> start(_Server server) async {
      repository = ApiReservationRepository(
        api: server.api,
        confirmer: _Check(server),
        walletSheet: server.openSheet,
      );
      await repository.hydrate();
    }

    test('after a refused card: a new sheet, never the refused one', () async {
      final server = _Server([_Say.sheet, _Say.declined, _Say.sheet, _Say.ok]);
      await start(server);
      expect(await again(server), L10n.current.resErrEditCardDeclined);
      expect(await again(server), isTrue);
      expect(server.methods, [null, 'pm_new1', null, 'pm_new2']);
    });

    test(
      'after a lost answer: the very same request, no second sheet',
      () async {
        final server = _Server([_Say.sheet, _Say.lost, _Say.lost, _Say.ok]);
        await start(server);
        expect(await again(server), isNot(true));
        expect(await again(server), isTrue);
        expect(server.sheets, hasLength(1));
        expect(server.methods, [null, 'pm_new1', 'pm_new1', 'pm_new1']);
        expect({for (final x in server.sent.skip(1)) x.$2}, hasLength(1));
        expect({
          for (final x in server.sent.skip(1)) jsonEncode(x.$1),
        }, hasLength(1));
      },
    );
  });

  test('only this refusal with a price asks for a sheet', () {
    ApiError error(String reason, [List<String>? details]) => ApiError(
      code: 'conflict',
      message: '',
      statusCode: 402,
      reason: reason,
      details: details,
    );
    expect(
      DearerWallet.priceOf(
        error('wallet_no_higher_price', ['walletSheet:500']),
      ),
      500,
    );
    expect(DearerWallet.priceOf(error('wallet_no_higher_price')), isNull);
    expect(
      DearerWallet.priceOf(error('wallet_no_higher_price', ['walletSheet:x'])),
      isNull,
    );
    expect(
      DearerWallet.priceOf(error('payment_declined', ['walletSheet:500'])),
      isNull,
    );
  });
}

Future<Object?> _edit(ApiReservationRepository repository, String brand) async {
  try {
    await repository.updateReservation(
      'trp_1',
      const ReservationPatch(
        destination: ReservationPlace(
          label: 'Arlanda',
          lat: 59.6519,
          lng: 17.9186,
        ),
        price: _new / 100,
      ),
    );
    return true;
  } catch (error) {
    return reservationErrorMessage(
      error,
      ReservationAction.edit,
      paidWith: brand,
    );
  }
}

/// A signed-in rider (a request is sent again only for the same one).
TokenStore _signedIn() {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': 'rdr_a'})))
      .replaceAll('=', '');
  final tokens = MemoryTokenStore();
  unawaited(tokens.save(access: 'h.$payload.s', refresh: 'r'));
  return tokens;
}
