import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/wallet/application/card_debt_pay_now.dart';

/// Wave 2 D-8 (E): Pay now's phone wallet only with the zone's method, the
/// zone's publishable key and a phone that has it set up.
void main() {
  late List<http.Request> calls;
  ApiClient api(Map<String, dynamic> body) => ApiClient(
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://x.invalid',
    ),
    client: MockClient((r) async {
      calls.add(r);
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );

  setUp(() => calls = []);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('the zone does not list apple_pay: null, no agreement call', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final method = await cardDebtWalletMethod(
      zoneId: 'se-sto',
      zoneMethods: const ['cash', 'card'],
      api: api({}),
    );
    expect(method, isNull);
    expect(calls, isEmpty);
  });

  test('no publishable key in the wallet agreement: null', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final method = await cardDebtWalletMethod(
      zoneId: 'se-sto',
      zoneMethods: const ['cash', 'apple_pay'],
      api: api({
        'version': 1,
        'text': 'Agreement',
        'accepted': false,
        'publishableKey': null,
      }),
    );
    expect(method, isNull);
    expect(calls, hasLength(1));
  });

  test('a desktop platform: null', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(
      await cardDebtWalletMethod(
        zoneId: 'se-sto',
        zoneMethods: const ['apple_pay', 'google_pay'],
        api: api({}),
      ),
      isNull,
    );
  });
}
