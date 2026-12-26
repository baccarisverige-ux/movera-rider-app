// A2 SOS place (CRITICAL): without a fix from the phone, an SOS (and a Ride
// Check report) carries the place the app saved with the time the phone
// MEASURED it and its own width, or no place at all. Never a place stamped
// with the time of sending, never a width of 0 that reads as "perfect".
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // No location plugin in tests: the phone has no last known fix (as on the
  // web, where the phone's cached place is never available).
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

  Future<Map<String, dynamic>> sosBody() async {
    await SosSender(
      api(),
      retryInBackground: false,
    ).send('trp_1', position: await lastSosPosition());
    return sent.single;
  }

  setUp(() => sent = []);
  tearDown(SosSender.resetForTesting);

  final yesterday = DateTime.utc(2026, 12, 25, 8, 30);
  final savedLater = DateTime.utc(2026, 12, 25, 8, 31);

  test('a place from yesterday goes out with yesterday\'s time and its width',
      () async {
    saved({
      'lat': 59.33,
      'lng': 18.06,
      'measuredAt': yesterday.toIso8601String(),
      'accuracyM': 12.5,
      'savedAt': savedLater.toIso8601String(),
    });
    final body = await sosBody();
    expect(body['position'], {
      'lat': 59.33,
      'lng': 18.06,
      'accuracyM': 12.5,
      'at': yesterday.toIso8601String(),
    });
    // The press time stays the time of the press.
    expect(
      DateTime.parse(body['at'] as String).isAfter(yesterday),
      isTrue,
    );
  });

  test('a place without any time is not sent', () async {
    saved({'lat': 59.33, 'lng': 18.06});
    final body = await sosBody();
    expect(body.containsKey('position'), isFalse);
    // The map camera may still start there.
    expect(await const LocationRepository().readLastGoodFix(), isNotNull);
  });

  for (final at in ['yesterday', 12, '']) {
    test('a place with the unreadable time "$at" is not sent', () async {
      saved({'lat': 59.33, 'lng': 18.06, 'measuredAt': at, 'savedAt': at});
      final body = await sosBody();
      expect(body.containsKey('position'), isFalse);
    });
  }

  test('a place saved by an older app (save time only) keeps that time',
      () async {
    saved({'lat': 59.33, 'lng': 18.06, 'savedAt': savedLater.toIso8601String()});
    final body = await sosBody();
    expect(body['position'], {
      'lat': 59.33,
      'lng': 18.06,
      'at': savedLater.toIso8601String(),
    });
  });

  for (final width in [0, -1, 'wide']) {
    test('a width of $width is left out, never sent as a width', () async {
      saved({
        'lat': 59.33,
        'lng': 18.06,
        'measuredAt': yesterday.toIso8601String(),
        'accuracyM': width,
      });
      final position = (await sosBody())['position'] as Map;
      expect(position.containsKey('accuracyM'), isFalse);
      expect(position['at'], yesterday.toIso8601String());
    });
  }

  test('the Ride Check report uses the same measured time', () async {
    saved({
      'lat': 59.33,
      'lng': 18.06,
      'measuredAt': yesterday.toIso8601String(),
      'accuracyM': 12.5,
    });
    await RideCheckReporter(api()).report(
      tripId: 'trp_1',
      checkId: 'rc_1',
      trigger: RideCheckTrigger.longStop,
      at: DateTime.now(),
    );
    final position = sent.single['position'] as Map;
    expect(position['at'], yesterday.toIso8601String());
    expect(position['accuracyM'], 12.5);
  });
}
