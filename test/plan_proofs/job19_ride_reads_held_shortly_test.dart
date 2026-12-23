import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/account_refusals.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Safety for the ride that is going (contract 0.18.231
/// `supportDesk.releaseConditions`): the two reads that end the block or
/// bring a ride back (the going ride, the profile) are held only for a
/// moment after a 403 account_suspended, never until the app is reopened.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final path in ['/api/v1/rider/trips/active', '/api/v1/rider/profile']) {
    test('$path is sent again after a moment', () async {
      SharedPreferences.setMockInitialValues({});
      AppScope.instance;
      final tokens = MemoryTokenStore();
      await tokens.save(access: 'a1', refresh: 'r1');
      final sent = <String>[];
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.staging.movera.example',
        ),
        tokens: tokens,
        client: MockClient((request) async {
          sent.add(request.url.path);
          return http.Response(
            jsonEncode({
              'code': 'forbidden',
              'message': 'x',
              'reason': 'account_suspended',
              'requestId': 'q1',
              'retryable': false,
            }),
            403,
          );
        }),
      );
      addTearDown(() => RiderModeration.current.value = RiderModeration.none);
      fakeAsync((async) {
        final start = DateTime(2026);
        AccountRefusals.now = () => start.add(async.elapsed);
        addTearDown(() => AccountRefusals.now = DateTime.now);
        for (var second = 0; second < 60; second += 5) {
          api.get(path).catchError((_) => <String, dynamic>{});
          async.elapse(const Duration(seconds: 5));
        }
      });
      expect(sent.length, 2);
      expect(RiderModeration.current.value.blocksRiding, isTrue);
    });
  }
}
