// The real push service and consent gate on a phone whose network can be
// down, for the push_*_again tests.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/notifications/firebase_push_service.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';

class _Gateway implements FirebasePushGateway {
  PushAuthorizationStatus permission = PushAuthorizationStatus.authorized;

  @override
  Future<void> initialize(AppEnv environment) async {}
  @override
  Future<PushAuthorizationStatus> requestPermission() async => permission;
  @override
  Future<void> ensureAppleTransportReady() async {}
  @override
  Future<String?> getToken({String? vapidKey}) async => 'fcm-1';
  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
  @override
  Stream<PushPayload> get onForegroundMessage => const Stream.empty();
  @override
  Stream<PushPayload> get onOpenedMessage => const Stream.empty();
  @override
  Future<PushPayload?> getInitialMessage() async => null;
  @override
  Future<void> deleteToken() async {}
}

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

class PushPhone {
  PushPhone() {
    tokens.save(access: 'a1', refresh: 'r1');
  }

  /// Paths that get no answer.
  final down = <String>{};
  bool off = false;
  bool refused = false;
  int reads = 0;
  final registered = <String>[];
  final tokens = MemoryTokenStore();
  final gateway = _Gateway();

  void deny() => gateway.permission = PushAuthorizationStatus.denied;

  late final service = FirebasePushService(
    api: ApiClient(env: _env, tokens: tokens, client: MockClient(_answer)),
    environment: _env,
    gateway: gateway,
  );

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    if (path == '/api/v1/push/config') reads++;
    if (down.contains(path)) throw http.ClientException('no network');
    if (path == '/api/v1/push/config') {
      const settings = {
        'apiKey': 'k',
        'appId': '1:42:android:rider',
        'messagingSenderId': '42',
        'projectId': 'p',
      };
      return _json({
        'enabled': !off,
        'provider': 'fcm',
        if (!off) 'androidConfig': settings,
      });
    }
    if (refused) return _json({'code': 'forbidden'}, 403);
    registered.add((jsonDecode(request.body) as Map)['token'] as String);
    return _json({'status': 'registered'});
  }

  static http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  /// The app goes away and comes back to the front.
  static Future<void> resume() async {
    final binding = TestWidgetsFlutterBinding.instance;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    await pumpEventQueue();
  }
}

const pushConfigPath = '/api/v1/push/config';
const pushDevicesPath = '/api/v1/push/devices';
