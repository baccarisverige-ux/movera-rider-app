import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The bank's check for a raised offer and a dearer route change (worker 5,
/// 2026-12-22; Stop A bank-check-raise-and-route-stop-a.md). The server
/// answers 402 payment_action_required with the intent; the app opens the
/// bank's check it has and sends the same request once more. Stand-in only:
/// an intent the server calls `succeeded` is a check that passed.
const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);
const _fare = 25900;

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// What the stand-in answers to one raise / route change.
enum _Answer {
  ok,
  bank,
  declined,
  accepted,
  acceptedNewVersion,
  blocked,
  noHigherPrice,
  cardsDown,
  lost,
}

class _Server {
  _Server(this.answers);
  final List<_Answer> answers;

  /// (body, Idempotency-Key) of every raise / route change.
  final sent = <(Map<String, dynamic>, String?)>[];
  final checks = <String>[];

  /// The check waits for this; [startable] false: the intent is not found.
  Completer<void>? checking;
  bool startable = true;

  late final ApiClient api = ApiClient(
    env: _live,
    client: MockClient((request) async {
      final path = request.url.path;
      if (path.startsWith('/api/v1/rider/cards/intents/')) {
        checks.add(path.split('/').last);
        await checking?.future;
        return startable
            ? _json({
                'paymentIntentId': path.split('/').last,
                'clientSecret': 'stand-in',
                'status': 'succeeded',
              })
            : _json({'code': 'not_found', 'message': 'm'}, 404);
      }
      final change =
          path.endsWith('/raise-price') ||
          (request.method == 'PATCH' && path == '/api/v1/trips/trp_1');
      if (!change) return _json({'code': 'OK', 'vehicles': <Object>[]});
      sent.add((
        jsonDecode(request.body) as Map<String, dynamic>,
        request.headers['Idempotency-Key'],
      ));
      return switch (answers.removeAt(0)) {
        _Answer.ok => _json({
          'tripId': 'trp_1',
          'rideId': 'trp_1',
          'status': 'searching',
          'version': 5,
          'paymentMethod': 'card',
          'fare': {'amountMinor': _fare + 2000, 'currency': 'SEK'},
          'updatedAt': '2026-10-26T06:00:00Z',
        }),
        _Answer.bank => _json({
          'code': 'conflict',
          'message': 'm',
          'reason': 'payment_action_required',
          'details': ['paymentIntentId:pi_check1'],
        }, 402),
        _Answer.declined => _json({
          'code': 'conflict',
          'message': 'm',
          'reason': 'payment_declined',
        }, 402),
        _Answer.accepted => _json({
          'code': 'invalid_transition',
          'message': 'm',
          'projection': {'tripId': 'trp_1', 'status': 'accepted', 'version': 6},
        }, 409),
        // The driver came first: the trip's version moved on (service.ts
        // raisePrice checks the version before the status).
        _Answer.acceptedNewVersion => _json({
          'code': 'version_mismatch',
          'message': 'm',
          'projection': {'tripId': 'trp_1', 'status': 'accepted', 'version': 6},
        }, 409),
        _Answer.blocked => _json({
          'code': 'rate_limited',
          'message': 'm',
          'reason': 'card_attempts_blocked',
        }, 429),
        _Answer.noHigherPrice => _json({
          'code': 'conflict',
          'message': 'm',
          'reason': 'wallet_no_higher_price',
        }, 402),
        _Answer.cardsDown => _json({
          'code': 'unavailable',
          'message': 'm',
          'reason': 'payments_unavailable',
        }, 503),
        _Answer.lost => throw http.ClientException('connection lost'),
      };
    }),
  );
}

class _Confirmer implements CardActionConfirmer {
  _Confirmer(this.result);
  final CardActionResult result;

  @override
  Future<CardActionResult> confirm(String paymentIntentId) async => result;
}

class _Geo implements GeocodingRepository {
  @override
  Future<PlaceResult?> forward(String query) async => null;

  @override
  Future<String?> reverse(GeoPoint point) async => null;
}

RideSnapshot _ride([String brand = 'card:pm_visa']) => RideSnapshot(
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
  price: _fare / 100,
  paymentMethod: 'Visa •••• 4242',
  paymentMethodId: brand,
  rideId: 'trp_1',
);

RideSession _session() => RideSession()
  ..rideId = 'trp_1'
  ..observeProjectionVersion('trp_1', 4);

/// contract.json cardPayments.errorTexts.payments_unavailable[lang].
String _cardsDownWords(String lang) {
  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync())
          as Map<String, dynamic>;
  final texts =
      ((contract['cardPayments'] as Map)['errorTexts']
              as Map)['payments_unavailable']
          as Map;
  return texts[lang] as String;
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(done(), isTrue, reason: 'set-up: never happened');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => L10n.use('en'));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
  });

  group('raised offer', () {
    late MockRideRealtime realtime;
    FindingDriverController open(
      _Server server, {
      CardActionConfirmer? check,
      String brand = 'card:pm_visa',
    }) {
      realtime = MockRideRealtime(assignAfter: const Duration(days: 1));
      final controller = FindingDriverController(
        realtime: realtime,
        ride: _session(),
        store: FindingDriverRepository(),
        api: server.api,
        delayedAfter: Duration.zero,
        confirmer: check,
      );
      controller.start(
        snapshot: _ride(brand),
        onTick: (_) {},
        onMatched: () {},
      );
      addTearDown(realtime.dispose);
      return controller;
    }

    test('the check passed: the same body with the same key, once; the new '
        'price is shown', () async {
      final server = _Server([_Answer.bank, _Answer.ok]);
      final controller = open(server);
      addTearDown(controller.dispose);
      expect(await controller.confirmPriceIncrease(20), isTrue);
      expect(server.checks, ['pi_check1']);
      expect(server.sent, hasLength(2));
      expect(server.sent[1].$1, server.sent[0].$1);
      expect(server.sent[1].$2, server.sent[0].$2);
      expect(controller.currentPrice, _fare / 100 + 20);
    });

    test('refused: the rider reads that the card was declined', () async {
      final server = _Server([_Answer.declined]);
      final controller = open(server);
      addTearDown(controller.dispose);
      expect(await controller.confirmPriceIncrease(20), isFalse);
      expect(server.sent, hasLength(1));
      expect(controller.editFeedback, L10n.current.paymentSwitchDeclined);
      expect(controller.currentPrice, _fare / 100);
    });

    test('a second question after the repeat is a refusal: one check, two '
        'sends', () async {
      final server = _Server([_Answer.bank, _Answer.bank]);
      final controller = open(server);
      addTearDown(controller.dispose);
      expect(await controller.confirmPriceIncrease(20), isFalse);
      expect(server.checks, hasLength(1));
      expect(server.sent, hasLength(2));
      expect(controller.editFeedback, L10n.current.paymentSwitchDeclined);
    });

    test('while the bank asks, a second raise cannot be sent; the first '
        'amount is the one that is sent again', () async {
      final server = _Server([_Answer.bank, _Answer.ok])
        ..checking = Completer<void>();
      final controller = open(server);
      addTearDown(controller.dispose);
      final first = controller.confirmPriceIncrease(20);
      await _until(() => server.checks.isNotEmpty);
      expect(await controller.confirmPriceIncrease(50), isFalse);
      expect(server.sent, hasLength(1));
      server.checking!.complete();
      expect(await first, isTrue);
      expect(server.sent, hasLength(2));
      expect(server.sent[1].$1['increase'], {
        'amountMinor': 2000,
        'currency': 'SEK',
      });
    });

    test('a driver accepted meanwhile: the words of a late raise', () async {
      final server = _Server([_Answer.bank, _Answer.accepted]);
      final controller = open(server);
      addTearDown(controller.dispose);
      expect(await controller.confirmPriceIncrease(20), isFalse);
      expect(server.sent, hasLength(2));
      expect(controller.editFeedback, L10n.current.editOfferTooLate);
    });

    test(
      'the answer of the repeat is lost: sent again with the same key',
      () async {
        final server = _Server([_Answer.bank, _Answer.lost, _Answer.ok]);
        final controller = open(server);
        addTearDown(controller.dispose);
        expect(await controller.confirmPriceIncrease(20), isTrue);
        expect(server.sent, hasLength(3));
        expect({for (final s in server.sent) s.$2}, hasLength(1));
        expect({for (final s in server.sent) jsonEncode(s.$1)}, hasLength(1));
        expect(server.checks, hasLength(1));
      },
    );

    test('the app is closed during the check: nothing is sent any more, also '
        'not after a restart', () async {
      final server = _Server([_Answer.bank])..checking = Completer<void>();
      final controller = open(server);
      final raise = controller.confirmPriceIncrease(20);
      await _until(() => server.checks.isNotEmpty);
      controller.dispose();
      server.checking!.complete();
      expect(await raise, isFalse);
      FindingDriverController.active = null;
      final again = open(server);
      addTearDown(again.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(server.sent, hasLength(1));
      expect(again.currentPrice, _fare / 100);
    });

    test(
      'a driver accepted and the trip moved on: not sent a third time',
      () async {
        final server = _Server([_Answer.bank, _Answer.acceptedNewVersion]);
        final controller = open(server);
        addTearDown(controller.dispose);
        expect(await controller.confirmPriceIncrease(20), isFalse);
        expect(server.sent, hasLength(2));
        expect(controller.editFeedback, L10n.current.editOfferTooLate);
      },
    );

    test('the app hears of the driver while the bank asks: the raise is not '
        'sent again', () async {
      final server = _Server([_Answer.bank])..checking = Completer<void>();
      final controller = open(server);
      addTearDown(controller.dispose);
      final raise = controller.confirmPriceIncrease(20);
      await _until(() => server.checks.isNotEmpty);
      realtime.emit(RideStatus.driverAssigned);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      server.checking!.complete();
      expect(await raise, isFalse);
      expect(server.sent, hasLength(1));
      expect(controller.editFeedback, L10n.current.editOfferTooLate);
    });

    for (final (name, check, words) in [
      ('she closed it', const CardActionCancelledByRider(), () => ''),
      (
        'the check failed',
        const CardActionFailed(),
        () => L10n.current.paymentSwitchDeclined,
      ),
    ]) {
      test('$name: sent once, the old offer stands', () async {
        final server = _Server([_Answer.bank]);
        final controller = open(server, check: _Confirmer(check));
        addTearDown(controller.dispose);
        expect(await controller.confirmPriceIncrease(20), isFalse);
        expect(server.sent, hasLength(1));
        expect(controller.editFeedback, words());
        expect(controller.currentPrice, _fare / 100);
        // The next tap is a new request.
        server.answers.add(_Answer.ok);
        expect(await controller.confirmPriceIncrease(20), isTrue);
        expect(server.sent[1].$2, isNot(server.sent[0].$2));
      });
    }

    for (final (brand, name) in [
      ('apple', 'Apple Pay'),
      ('google_pay', 'Google Pay'),
    ]) {
      test('$name without an agreement: no higher price, said with its '
          'name', () async {
        final server = _Server([_Answer.noHigherPrice]);
        final controller = open(server, brand: brand);
        addTearDown(controller.dispose);
        expect(await controller.confirmPriceIncrease(20), isFalse);
        expect(server.sent, hasLength(1));
        expect(controller.editFeedback, L10n.current.walletNoHigherPrice(name));
      });
    }

    test('too many card attempts: said so', () async {
      final server = _Server([_Answer.blocked]);
      final controller = open(server);
      addTearDown(controller.dispose);
      expect(await controller.confirmPriceIncrease(20), isFalse);
      expect(server.sent, hasLength(1));
      expect(controller.editFeedback, L10n.current.cardAttemptsBlocked);
    });

    // 503 payments_unavailable (Stripe cannot be asked, no raise): the
    // contract gives the words; the general "could not update" was shown.
    for (final lang in ['en', 'sv', 'fr']) {
      test('card payments down ($lang): the contract\'s words', () async {
        L10n.use(lang);
        addTearDown(() => L10n.use('en'));
        final server = _Server([_Answer.cardsDown, _Answer.cardsDown]);
        final controller = open(server);
        addTearDown(controller.dispose);
        expect(await controller.confirmPriceIncrease(20), isFalse);
        // A 503 is sent once more with the same key (rider-u97), as before.
        expect(server.sent, hasLength(2));
        expect(server.sent[1].$2, server.sent[0].$2);
        expect(controller.editFeedback, _cardsDownWords(lang));
        expect(controller.currentPrice, _fare / 100);
      });
    }

    test(
      'the check cannot start: the rider reads that the bank asks',
      () async {
        final server = _Server([_Answer.bank])..startable = false;
        final controller = open(server);
        addTearDown(controller.dispose);
        expect(await controller.confirmPriceIncrease(20), isFalse);
        expect(server.sent, hasLength(1));
        expect(controller.editFeedback, L10n.current.paymentSwitchBankCheck);
      },
    );
  });

  group('dearer route change', () {
    RouteChangeController open(_Server server, {CardActionConfirmer? check}) =>
        RouteChangeController(
          confirmer: check,
          api: server.api,
          geocoding: _Geo(),
          session: _session(),
          zoneAllows: true,
        );

    Future<Object?> propose(
      RouteChangeController controller, [
      String brand = 'card:pm_visa',
    ]) async {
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
            newPriceKr: 600,
            routeQuoteId: 'rq_1',
          ),
        );
        return null;
      } on RouteChangeException catch (error) {
        return error.message;
      }
    }

    test('the check passed: sent again with the checked hold, under its own '
        'key', () async {
      final server = _Server([_Answer.bank, _Answer.ok]);
      expect(await propose(open(server)), isNull);
      expect(server.checks, ['pi_check1']);
      expect(server.sent, hasLength(2));
      expect(server.sent[1].$1, {
        ...server.sent[0].$1,
        'paymentIntentId': 'pi_check1',
      });
      expect(server.sent[1].$2, isNot(server.sent[0].$2));
    });

    test('refused: the rider reads that the card was declined', () async {
      final server = _Server([_Answer.declined]);
      expect(await propose(open(server)), L10n.current.paymentSwitchDeclined);
      expect(server.sent, hasLength(1));
    });

    test('a second question after the repeat is a refusal', () async {
      final server = _Server([_Answer.bank, _Answer.bank]);
      expect(await propose(open(server)), L10n.current.paymentSwitchDeclined);
      expect(server.sent, hasLength(2));
      expect(server.checks, hasLength(1));
    });

    test('the answer of the repeat is lost: the next try is that same '
        'repeat, same key, no second check', () async {
      final server = _Server([_Answer.bank, _Answer.lost, _Answer.ok]);
      final controller = open(server);
      final first = await propose(controller);
      if (first != null) {
        expect(first, L10n.current.routeUpdateFailed);
        expect(await propose(controller), isNull);
      }
      expect(server.sent, hasLength(3));
      expect(server.sent[2].$1, server.sent[1].$1);
      expect(server.sent[2].$2, server.sent[1].$2);
      expect(server.checks, hasLength(1));
    });

    test('both answers of the repeat are lost: the next tap is that same '
        'repeat', () async {
      final server = _Server([
        _Answer.bank,
        _Answer.lost,
        _Answer.lost,
        _Answer.ok,
      ]);
      final controller = open(server);
      expect(await propose(controller), L10n.current.routeUpdateFailed);
      expect(await propose(controller), isNull);
      expect(server.sent, hasLength(4));
      expect({for (final s in server.sent.skip(1)) s.$2}, hasLength(1));
      expect(server.checks, hasLength(1));
    });

    test('after a restart nothing is kept: a plain first request', () async {
      final server = _Server([
        _Answer.bank,
        _Answer.lost,
        _Answer.lost,
        _Answer.ok,
      ]);
      await propose(open(server));
      await propose(open(server));
      expect(server.sent.last.$1, server.sent.first.$1);
    });

    for (final (name, check, words) in [
      ('she closed it', const CardActionCancelledByRider(), () => ''),
      (
        'the check failed',
        const CardActionFailed(),
        () => L10n.current.paymentSwitchDeclined,
      ),
    ]) {
      test('$name: sent once, the route stays', () async {
        final server = _Server([_Answer.bank]);
        expect(await propose(open(server, check: _Confirmer(check))), words());
        expect(server.sent, hasLength(1));
      });
    }

    for (final (brand, name) in [
      ('apple', 'Apple Pay'),
      ('google_pay', 'Google Pay'),
    ]) {
      test('$name without an agreement: no higher price, said with its '
          'name', () async {
        final server = _Server([_Answer.noHigherPrice]);
        expect(
          await propose(open(server), brand),
          L10n.current.walletNoHigherPrice(name),
        );
        expect(server.sent, hasLength(1));
      });
    }

    test('too many card attempts: said so', () async {
      final server = _Server([_Answer.blocked]);
      expect(await propose(open(server)), L10n.current.cardAttemptsBlocked);
    });

    for (final lang in ['en', 'sv', 'fr']) {
      test('card payments down ($lang): the contract\'s words', () async {
        L10n.use(lang);
        addTearDown(() => L10n.use('en'));
        final server = _Server([_Answer.cardsDown]);
        expect(await propose(open(server)), _cardsDownWords(lang));
        expect(server.sent, hasLength(1));
      });
    }

    test(
      'the check cannot start: the rider reads that the bank asks',
      () async {
        final server = _Server([_Answer.bank])..startable = false;
        expect(
          await propose(open(server)),
          L10n.current.paymentSwitchBankCheck,
        );
        expect(server.sent, hasLength(1));
      },
    );
  });
}
