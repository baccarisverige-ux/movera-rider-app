// Bad net (owner 2026-12-23 19:28, "the bad net and the killed app"):
// the upgrade while searching is done by the server but its answer is lost.
// The rider taps again. The server uses an upgrade offer once: a new key
// gets 409 upgrade_quote_used, the same key gets the first answer again.
// The rider must then be told the upgrade went through, at its price,
// never "could not upgrade" for an upgrade she has.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/data/finding_driver_repository.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../promotions/promo_kit.dart';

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

  test('the first answer is lost after the server upgraded: the second tap '
      'says confirmed, at the new fare, and is the same request', () async {
    final keys = <String>[];
    String? doneKey;
    var loseNext = true;
    final s = _Server((request) {
      if (request.method == 'POST' && request.url.path.endsWith('/upgrade')) {
        final key =
            request.headers['Idempotency-Key'] ??
            request.headers['idempotency-key'] ??
            '';
        keys.add(key);
        if (doneKey == null) {
          doneKey = key;
          if (loseNext) {
            loseNext = false;
            throw http.ClientException('connection lost');
          }
        }
        if (key == doneKey) return _json(_trip(30000));
        return _json({
          'code': 'conflict',
          'reason': 'upgrade_quote_used',
          'message': 'used',
        }, 409);
      }
      return null;
    });
    final c = _finding(s, _ride(discountMinor: 0));
    final first = await c.confirmUpgrade('upq_1');
    if (first is UpgradeConfirmed) return; // the client resent it itself
    expect(first, isA<UpgradeFailed>());
    expect(await c.confirmUpgrade('upq_1'), isA<UpgradeConfirmed>());
    expect(keys.toSet(), hasLength(1), reason: 'one upgrade, one key');
  });

  // L 2026-12-23 20:42: a REAL refusal is an answer, not a lost one. The
  // next tap is a new request with the version the app sees now.
  test(
    'a real 409 (another change first), then the app sees version 3: '
    'the second tap sends version 3 under a new key and is confirmed',
    () async {
      final sent = <(String, Object?)>[];
      late RideSession session;
      final s = _Server((request) {
        if (request.method == 'POST' && request.url.path.endsWith('/upgrade')) {
          final key =
              request.headers['Idempotency-Key'] ??
              request.headers['idempotency-key'] ??
              '';
          final version =
              (jsonDecode((request as http.Request).body)
                  as Map)['expectedVersion'];
          sent.add((key, version));
          if (version == 2) {
            return _json({
              'code': 'version_conflict',
              'message': 'moved on',
            }, 409);
          }
          return _json(_trip(30000));
        }
        return null;
      });
      final rt = MockRideRealtime(assignAfter: const Duration(days: 1));
      addTearDown(rt.dispose);
      session = RideSession()..rideId = _id;
      session.observeProjectionVersion(_id, 2);
      final c = FindingDriverController(
        realtime: rt,
        ride: session,
        store: FindingDriverRepository(),
        api: ApiClient(client: s),
        delayedAfter: Duration.zero,
        priceBumpAfter: Duration.zero,
      );
      addTearDown(c.dispose);
      c.start(
        snapshot: _ride(discountMinor: 0),
        onTick: (_) {},
        onMatched: () {},
      );
      expect(await c.confirmUpgrade('upq_1'), isA<UpgradeFailed>());
      session.observeProjectionVersion(_id, 3);
      expect(await c.confirmUpgrade('upq_1'), isA<UpgradeConfirmed>());
      expect([for (final (_, v) in sent) v], [2, 3]);
      expect(sent[0].$1, isNot(sent[1].$1));
    },
  );
}
