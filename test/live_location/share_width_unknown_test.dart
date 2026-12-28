// LOC-6c (ledger row "LOC-6b MEDIUM", L's find on 2998f58a, 12:27 UTC): a
// shared place whose width the phone does not know left with accuracyM 0 and
// read as exact. Only a real width above 0 and at most 100 m goes out; a
// place without one (0, no number, negative, not a number) is not sent at
// all: it could be wider than 100 m.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<List<Map<String, Object?>>> oneTick(
    double? Function()? accuracy,
  ) async {
    final bodies = <Map<String, Object?>>[];
    final sender = LiveLocationSender(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((r) async {
          bodies.add(jsonDecode(r.body) as Map<String, Object?>);
          return http.Response('{}', 200);
        }),
      ),
      tripId: 'trp_1',
      every: const Duration(hours: 1),
      position: () async => const GeoPoint(59.34, 18.07),
      accuracyMeters: accuracy,
    )..start();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sender.stop(tellServer: false);
    return [
      for (final b in bodies)
        if (b['sharing'] == true) b,
    ];
  }

  test('width 0 (the phone does not know it): not sent', () async {
    final sent = await oneTick(() => 0);
    expect(sent, isEmpty, reason: 'sent as exact: $sent');
  });

  test('no number (no width at all): not sent', () async {
    final sent = await oneTick(() => null);
    expect(sent, isEmpty, reason: 'sent without a width: $sent');
  });

  test('no width reader at all: not sent', () async {
    final sent = await oneTick(null);
    expect(sent, isEmpty, reason: 'sent without a width: $sent');
  });

  test('negative or not a number: not sent', () async {
    expect(await oneTick(() => -1), isEmpty);
    expect(await oneTick(() => double.nan), isEmpty);
    expect(await oneTick(() => double.infinity), isEmpty);
  });

  test('a real width: sent with it; the edges 0.1 m and 100 m go, 100.5 '
      'does not (as LOC-6a)', () async {
    final five = await oneTick(() => 5);
    expect(five, hasLength(1));
    expect(five.single['accuracyM'], 5);
    expect((await oneTick(() => 0.1)).single['accuracyM'], 0.1);
    expect((await oneTick(() => 100)).single['accuracyM'], 100);
    expect(await oneTick(() => 100.5), isEmpty);
  });
}
