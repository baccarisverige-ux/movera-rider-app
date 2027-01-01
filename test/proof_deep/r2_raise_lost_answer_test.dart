// Deep check 2026-12-31 (rider app): "Raise your offer" reaches the server,
// both answers are lost (bad net). The ride really costs the raised price;
// the server's next trip says so. SAFE behaviour: the app then shows the
// price the ride really has. RED = the fault is real.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'r1_upgrade_price_test.dart' show FeedRealtime, booked, sek, staging;

/// Applies the raise once per key; its answers never arrive.
class LostRaise extends http.BaseClient {
  final fares = <String, int>{};
  int fare = 25900;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.endsWith('/raise-price')) {
      final key = request.headers.entries
          .firstWhere((h) => h.key.toLowerCase() == 'idempotency-key')
          .value;
      if (!fares.containsKey(key)) fares[key] = fare += 5000;
      throw http.ClientException('connection lost');
    }
    return http.StreamedResponse(const Stream.empty(), 404);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('R2 the raise was done but its answers were lost: the next trip from '
      'the server corrects the price shown', () async {
    SharedPreferences.setMockInitialValues({});
    final rt = FeedRealtime();
    addTearDown(rt.dispose);
    final server = LostRaise();
    final c = FindingDriverController(
      realtime: rt,
      ride: RideSession()
        ..rideId = 'r2'
        ..status = RideStatus.findingDriver,
      api: ApiClient(client: server, env: staging),
    );
    addTearDown(c.dispose);
    c.start(snapshot: booked('r2'), onTick: (_) {}, onMatched: () {});
    final ok = await c.confirmPriceIncreaseBy(const Money(5000, 'SEK'));
    // ignore: avoid_print
    print(
      'REAL raise answered: $ok, words: "${c.editFeedback}", server fare '
      '${server.fare / 100}',
    );
    for (final n in [3, 4, 5]) {
      rt.c.add(
        RideRealtimeEvent(
          tripId: 'r2',
          status: RideStatus.findingDriver,
          sequence: n,
          version: n,
          payload: {wholeProjectionKey: true, fareKey: sek(server.fare)},
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(server.fare, 30900);
    expect(c.currentPrice, 309);
  });
}
