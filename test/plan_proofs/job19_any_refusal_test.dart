import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/account_refusals.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan job 19, contract 0.18.231 `supportDesk.releaseConditions`: any call
/// answered 403 account_suspended leads to the blocked screen once, with no
/// loop of calls or of screens.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const refusal = {
    'code': 'forbidden',
    'message': 'This account is suspended.',
    'reason': 'account_suspended',
    'requestId': 'q1',
    'retryable': false,
    'projection': {'level': 'banned', 'reason': 'Unpaid fees'},
  };

  late List<String> sent;
  late MemoryTokenStore tokens;
  late Map<String, Object?> answer;
  late int status;
  late int shown;
  late ApiClient api;

  void count() => shown++;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppScope.instance;
    sent = [];
    shown = 0;
    status = 403;
    answer = refusal;
    tokens = MemoryTokenStore();
    await tokens.save(access: 'a1', refresh: 'r1');
    api = ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://api.staging.movera.example',
      ),
      tokens: tokens,
      client: MockClient((request) async {
        sent.add('${request.method} ${request.url.path}');
        return http.Response(jsonEncode(answer), status);
      }),
    );
    RiderModeration.current.value = RiderModeration.none;
    RiderModeration.current.addListener(count);
  });
  tearDown(() {
    RiderModeration.current.removeListener(count);
    RiderModeration.current.value = RiderModeration.none;
  });

  Future<void> refused(Future<Object?> call) => expectLater(
    call,
    throwsA(
      isA<ApiError>().having((e) => e.detail, 'detail', 'account_suspended'),
    ),
  );

  final calls = <String, Future<Object?> Function()>{
    'a read': () => api.get('/api/v1/rider/payment-methods'),
    'a write': () => api.post('/api/v1/quotes', body: {}),
    'a change': () => api.patch('/api/v1/rider/profile', body: {}),
    'a put': () => api.put('/api/v1/trips/t1/live-location', body: {}),
    'a delete': () => api.delete('/api/v1/rider/saved-places/p1'),
    'a picture': () => api.getBytes('/api/v1/rider/trips/t1/driver-photo'),
    'a live stream': () => api.openEventStream('/api/v1/rider/config/stream'),
  };
  for (final MapEntry(key: name, value: call) in calls.entries) {
    test('$name refused: the blocked screen, asked once', () async {
      await refused(call());
      expect(RiderModeration.current.value.level, ModerationLevel.banned);
      expect(RiderModeration.current.value.reason, 'Unpaid fees');
      expect(sent, hasLength(1));
      expect(shown, 1);
    });
  }

  test('a read repeated by a timer: sent once, one screen', () async {
    for (var i = 0; i < 20; i++) {
      await refused(api.get('/api/v1/rider/nearby-vehicles?lat=$i'));
    }
    expect(sent, hasLength(1));
    expect(shown, 1);
  });

  test('the block has ended: the same read is sent again', () async {
    await refused(api.get('/api/v1/rider/home'));
    RiderModeration.current.value = RiderModeration.none;
    status = 200;
    answer = {'ok': true};
    expect((await api.get('/api/v1/rider/home'))['ok'], isTrue);
  });

  test('back in the app: the same read is sent again', () async {
    await refused(api.get('/api/v1/rider/home'));
    api.askAgain();
    await refused(api.get('/api/v1/rider/home'));
    expect(sent, hasLength(2));
    expect(shown, 1);
  });

  test('a read of the ride is only held for a moment (safety)', () {
    fakeAsync((async) {
      final start = DateTime(2026);
      AccountRefusals.now = () => start.add(async.elapsed);
      addTearDown(() => AccountRefusals.now = DateTime.now);
      Future<void> read() async {
        try {
          await api.get('/api/v1/trips/t1');
        } catch (_) {}
      }

      for (var second = 0; second < 60; second += 5) {
        read();
        async.elapse(const Duration(seconds: 5));
      }
      expect(sent.length, 2);
    });
  });

  test('the settings stream: no loop in ten minutes', () {
    fakeAsync((async) {
      final config = ApiRiderConfigRepository(api: api, homeZoneId: 'z1');
      config.watch('z1');
      async.elapse(const Duration(minutes: 10));
      expect(
        sent.where((call) => call.endsWith('/rider/config/stream')),
        hasLength(1),
      );
      expect(sent.length, lessThanOrEqualTo(2));
      expect(shown, 1);
      config.dispose();
    });
  });

  test('another 403 is not a block', () async {
    answer = {...refusal, 'reason': 'zone_out_of_scope'};
    await expectLater(api.get('/api/v1/quotes'), throwsA(isA<ApiError>()));
    expect(shown, 0);
  });

  test('a refused sign-in keeps its own text', () async {
    await refused(api.post('/api/v1/auth/otp/verify', body: {}));
    expect(shown, 0);
  });

  test('the rider signed out meanwhile: a late answer blocks nobody', () async {
    final late = api.get('/api/v1/rider/home');
    await tokens.clear();
    await refused(late);
    expect(shown, 0);
  });
}
