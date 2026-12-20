import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/payments/data/platform_pay_available.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';

/// W3 (Fable M2, contract 0.18.229 walletAgreement.publishableKey): the
/// zone's public key from GET /rider/wallet-agreement decides whether the
/// Apple Pay / Google Pay row is offered.
class _Repo implements WalletAgreementRepository {
  _Repo(this.answer);
  final Object answer;
  final reads = <(String, String)>[];
  @override
  Future<WalletAgreement> read({
    required String method,
    required String zoneId,
  }) async {
    reads.add((method, zoneId));
    if (answer is WalletAgreement) return answer as WalletAgreement;
    throw answer;
  }
}

class _Controller extends BookingController {
  _Controller(this.repo);
  final _Repo repo;
  @override
  WalletAgreementRepository get walletAgreements => repo;
}

ApiClient _api(Map<String, Object?> body) => ApiClient(
  client: MockClient((_) async => http.Response(jsonEncode(body), 200)),
  env: const AppEnv(flavor: AppFlavor.staging, apiBaseUrl: 'https://x.invalid'),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GET /rider/wallet-agreement publishableKey', () {
    test('present: parsed', () async {
      final a = await ApiWalletAgreementRepository(
        api: _api({
          'version': 1,
          'text': 't',
          'accepted': true,
          'publishableKey': 'pk_test_abc123',
        }),
      ).read(method: 'apple_pay', zoneId: 'z1');
      expect(a.publishableKey, 'pk_test_abc123');
    });

    test('absent: null (older server)', () async {
      final a = await ApiWalletAgreementRepository(
        api: _api({'version': 1, 'text': 't', 'accepted': false}),
      ).read(method: 'google_pay', zoneId: 'z1');
      expect(a.publishableKey, isNull);
    });
  });

  test('only pk_test_ / pk_live_ keys are taken', () {
    expect(isUsablePublishableKey('pk_test_abc123'), isTrue);
    expect(isUsablePublishableKey('pk_live_XYZ9'), isTrue);
    for (final bad in [
      null,
      '',
      'sk_test_abc',
      'rk_live_abc',
      'pk_other_abc',
      'pk_test_',
      'pk_live_a b',
    ]) {
      expect(isUsablePublishableKey(bad), isFalse, reason: '$bad');
      expect(platformPayAvailableWithKey(bad), completion(isFalse));
    }
  });

  group('BookingController.walletPayAvailable on a phone', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('no key: hidden; the GET is read for the zone', () async {
      final repo = _Repo(
        const WalletAgreement(version: 1, text: 't', accepted: false),
      );
      expect(
        await _Controller(
          repo,
        ).walletPayAvailable(method: 'apple_pay', zoneId: 'z1'),
        isFalse,
      );
      expect(repo.reads, [('apple_pay', 'z1')]);
    });

    test('bad key prefix: hidden', () async {
      final repo = _Repo(
        const WalletAgreement(
          version: 1,
          text: 't',
          accepted: true,
          publishableKey: 'sk_live_secret',
        ),
      );
      expect(
        await _Controller(
          repo,
        ).walletPayAvailable(method: 'apple_pay', zoneId: 'z1'),
        isFalse,
      );
    });

    test('GET fails (or 400): hidden', () async {
      expect(
        await _Controller(
          _Repo(const FormatException('x')),
        ).walletPayAvailable(method: 'apple_pay', zoneId: 'z1'),
        isFalse,
      );
    });
  });
}
