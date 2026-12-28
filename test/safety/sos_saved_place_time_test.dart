// W1-3: without a fix from the phone, an SOS carries the place the app saved,
// with the time it was saved. Never an old place as if it were now.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // No location plugin in tests: the phone has no last known fix.
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Map<String, dynamic>> sent;
  ApiClient api() => ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.staging.movera.example',
    ),
    client: MockClient((request) async {
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(jsonEncode({'checkId': 'rc_1'}), 200);
    }),
  );

  void saved(Map<String, Object?> fix) =>
      SharedPreferences.setMockInitialValues({
        LocationRepository.lastGoodFixKey: jsonEncode(fix),
      });

  setUp(() => sent = []);
  tearDown(SosSender.resetForTesting);

  final savedAt = DateTime.now().toUtc().subtract(const Duration(hours: 3));

  test('the saved place goes with the time it was saved', () async {
    saved({'lat': 59.33, 'lng': 18.06, 'savedAt': savedAt.toIso8601String()});
    final press = DateTime.now().toUtc();
    await SosSender(
      api(),
      clock: () => press,
    ).send('trp_1', position: await lastSosPosition());
    expect(sent.single['position'], {
      'lat': 59.33,
      'lng': 18.06,
      'at': savedAt.toIso8601String(),
    });
    expect(sent.single['at'], press.toIso8601String());
  });

  test('the Ride Check report uses the same time', () async {
    saved({'lat': 59.33, 'lng': 18.06, 'savedAt': savedAt.toIso8601String()});
    await RideCheckReporter(api()).report(
      tripId: 'trp_1',
      checkId: 'rc_1',
      trigger: RideCheckTrigger.longStop,
      at: DateTime.now(),
    );
    expect((sent.single['position'] as Map)['at'], savedAt.toIso8601String());
  });

  for (final at in [null, 'yesterday', 12]) {
    test('a saved place with the time $at is not sent', () async {
      saved({'lat': 59.33, 'lng': 18.06, 'savedAt': ?at});
      await SosSender(api()).send('trp_1', position: await lastSosPosition());
      expect(sent.single.containsKey('position'), isFalse);
      // The map camera may still start there.
      expect(await const LocationRepository().readLastGoodFix(), isNotNull);
    });
  }

  test('a place saved by the app is read back with its time', () async {
    SharedPreferences.setMockInitialValues({});
    final before = DateTime.now().toUtc();
    await const LocationRepository().saveLastGoodFix(
      const GeoPoint(59.33, 18.06),
    );
    final position = await lastSosPosition();
    expect(position?.lat, 59.33);
    expect(position!.at.isBefore(before), isFalse);
  });
}
