import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';

/// v0.18.202 step 4d (contract.json#headers.X-Movera-Client,
/// driverNoticeGroups.clientHeader; Fable 2026-12-05): the iOS / Android app
/// names itself and its system on every API request, e.g.
/// `MoveraRider/1.4.0 (iOS 26.1)`; the web build never sends it. Nothing
/// personal: no device name the person set, no advertising id.
void main() {
  // The contract's own pattern (contract.json#driverNoticeGroups.clientHeader).
  final form = RegExp(
    r'^Movera(Rider|Driver)/(\d+\.\d+\.\d+|dev) \((iOS|Android)( \d+(\.\d+){0,2})?\)$',
  );
  const live = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://x.invalid',
  );

  group('the value', () {
    test('iOS and Android with the real app version, in the contract form', () {
      final ios = ApiClient.clientHeaderValue(
        platform: 'ios',
        appVersion: '1.4.0',
        osVersion: 'Version 26.1 (Build 23B85)',
      );
      expect(ios, 'MoveraRider/1.4.0 (iOS 26.1)');
      final android = ApiClient.clientHeaderValue(
        platform: 'android',
        appVersion: '2.0.13+57',
        osVersion: null,
      );
      expect(android, 'MoveraRider/2.0.13 (Android)');
      for (final v in [ios!, android!]) {
        expect(form.hasMatch(v), isTrue, reason: v);
        expect(v.length, lessThanOrEqualTo(120));
      }
    });
    test('a local build says dev, never a version it is not', () {
      expect(
        ApiClient.clientHeaderValue(
          platform: 'ios',
          appVersion: 'dev',
          osVersion: '18.1.1',
        ),
        'MoveraRider/dev (iOS 18.1.1)',
      );
    });
    test('web (and any other platform) sends nothing', () {
      expect(
        ApiClient.clientHeaderValue(
          platform: null,
          appVersion: '1.4.0',
          osVersion: null,
        ),
        isNull,
      );
    });
    test('nothing personal: an odd system string never adds words', () {
      final v = ApiClient.clientHeaderValue(
        platform: 'ios',
        appVersion: '1.4.0',
        osVersion: "Pär's iPhone 15 Version 26.1",
      );
      expect(form.hasMatch(v!), isTrue);
      expect(v.contains('Pär'), isFalse);
    });
  });

  group('every request', () {
    late List<http.BaseRequest> seen;
    http.Client recorder() => MockClient((request) async {
      seen.add(request);
      return http.Response('{}', 200);
    });
    setUp(() => seen = []);
    tearDown(() => ApiClient.moveraClient = null);

    test('iOS / Android: GET, POST and bytes carry X-Movera-Client', () async {
      ApiClient.moveraClient = 'MoveraRider/1.4.0 (iOS 26.1)';
      final api = ApiClient(client: recorder(), env: live);
      await api.get('/rider/profile');
      await api.post('/auth/refresh', body: {'refreshToken': 'r'});
      await api.getBytes('/trips/t1/driver-photo');
      expect(seen, hasLength(3));
      for (final r in seen) {
        expect(
          r.headers['X-Movera-Client'],
          'MoveraRider/1.4.0 (iOS 26.1)',
          reason: r.url.path,
        );
      }
    });
    test('web: no request carries it', () async {
      ApiClient.moveraClient = null;
      final api = ApiClient(client: recorder(), env: live);
      await api.get('/rider/profile');
      await api.post('/auth/refresh', body: {'refreshToken': 'r'});
      await api.getBytes('/trips/t1/driver-photo');
      for (final r in seen) {
        expect(r.headers.containsKey('X-Movera-Client'), isFalse);
      }
    });
  });
}
