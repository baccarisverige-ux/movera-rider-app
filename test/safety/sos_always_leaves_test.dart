// S1 (a), safety: an SOS always leaves. Whatever the phone answers for its
// place, the press reaches Movera: with the saved place when the phone's own
// cannot be used, else without a place. The call to 112 is not touched here.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A phone whose last known place is [lat], [lng].
class _Phone extends GeolocatorPlatform {
  _Phone(this.lat, this.lng);

  final double lat;
  final double lng;

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => Position(
    latitude: lat,
    longitude: lng,
    timestamp: DateTime.utc(2026, 12, 27, 9),
    accuracy: 8,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Map<String, dynamic>> sent;
  late GeolocatorPlatform original;

  ApiClient api() => ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.staging.movera.example',
    ),
    client: MockClient((request) async {
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('{}', 200);
    }),
  );

  final measured = DateTime.utc(2026, 12, 27, 8, 59);

  void savedPlace() => SharedPreferences.setMockInitialValues({
    LocationRepository.lastGoodFixKey: jsonEncode({
      'lat': 59.33,
      'lng': 18.06,
      'measuredAt': measured.toIso8601String(),
      'accuracyM': 12.5,
    }),
  });

  Future<bool> press() async => SosSender(
    api(),
    retryInBackground: false,
  ).send('trp_1', position: await lastSosPosition());

  setUp(() {
    sent = [];
    original = GeolocatorPlatform.instance;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async {
    GeolocatorPlatform.instance = original;
    await SosSender.resetForTesting();
  });

  const odd = <String, (double, double)>{
    'latitude NaN': (double.nan, 18.06),
    'longitude NaN': (59.33, double.nan),
    'both NaN': (double.nan, double.nan),
    'latitude infinite': (double.infinity, 18.06),
    'longitude -infinite': (59.33, double.negativeInfinity),
  };

  for (final MapEntry(key: name, value: (lat, lng)) in odd.entries) {
    test('$name from the phone: the SOS leaves with the saved place', () async {
      GeolocatorPlatform.instance = _Phone(lat, lng);
      savedPlace();
      expect(await press(), isTrue);
      expect(sent, hasLength(1));
      expect(sent.single['position'], {
        'lat': 59.33,
        'lng': 18.06,
        'accuracyM': 12.5,
        'at': measured.toIso8601String(),
      });
    });

    test('$name from the phone, nothing saved: the SOS leaves without a '
        'place', () async {
      GeolocatorPlatform.instance = _Phone(lat, lng);
      expect(await press(), isTrue);
      expect(sent, hasLength(1));
      expect(sent.single.containsKey('position'), isFalse);
      expect(sent.single['at'], isA<String>());
    });

    test('$name: no SOS place is made of it', () {
      expect(
        sosPositionOf(
          latitude: lat,
          longitude: lng,
          accuracy: 8,
          timestamp: measured,
        ),
        isNull,
      );
    });
  }

  test('a good place from the phone still goes, with its own time', () async {
    GeolocatorPlatform.instance = _Phone(59.34, 18.07);
    savedPlace();
    expect(await press(), isTrue);
    expect(sent.single['position'], {
      'lat': 59.34,
      'lng': 18.07,
      'accuracyM': 8.0,
      'at': DateTime.utc(2026, 12, 27, 9).toIso8601String(),
    });
  });

  test('the edges of the map are still places', () {
    for (final (lat, lng) in const [(90.0, 180.0), (-90.0, -180.0)]) {
      expect(
        sosPositionOf(
          latitude: lat,
          longitude: lng,
          accuracy: 8,
          timestamp: measured,
        ),
        isNotNull,
      );
    }
  });
}
