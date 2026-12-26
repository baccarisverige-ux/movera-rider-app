import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/application/add_card_controller.dart';
import 'package:movera_rider/features/payments/data/card_setup_repository.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';

import 'add_card_fakes.dart';

const _env = AppEnv(
  flavor: AppFlavor.test,
  apiBaseUrl: 'https://api.test.movera.invalid',
);

/// The server keeps the consent text it gave with a setup; the save names
/// that setup, so exactly the text the rider read is stored.
void main() {
  late List<Map<String, dynamic>> saves;
  late List<int> saveStatus;
  late int setups;
  late bool noId;

  AddCardController page(FakeConfirm confirm) => AddCardController(
    setup: ApiCardSetupRepository(
      api: ApiClient(
        env: _env,
        client: MockClient((request) async {
          http.Response json(Object body, int status) => http.Response(
            jsonEncode(body),
            status,
            headers: {'content-type': 'application/json'},
          );
          if (request.url.path.endsWith('/setup-intent')) {
            setups++;
            return json({
              'setupIntentId': noId ? '' : 'seti_$setups',
              'clientSecret': 'secret_$setups',
              'consentText': 'text $setups',
            }, 200);
          }
          saves.add(jsonDecode(request.body) as Map<String, dynamic>);
          final status = saveStatus.isEmpty ? 201 : saveStatus.removeAt(0);
          return json({
            'paymentMethodId': testPm,
            'brand': 'visa',
            'last4': '1881',
          }, status);
        }),
      ),
    ),
    confirm: confirm.call,
    refreshCards: () async {},
  );

  setUp(() {
    saves = [];
    saveStatus = [];
    setups = 0;
    noId = false;
  });

  Map<String, dynamic> body(String setup) => {
    'paymentMethodId': testPm,
    'consent': true,
    'setupIntentId': setup,
  };

  test('the save names the setup whose text was shown, also on Try '
      'again', () async {
    saveStatus = [503];
    final add = page(FakeConfirm());
    await add.start();
    expect(add.consentText, 'text 1');
    add.cardChanged(complete: true);
    await add.submit();
    expect(add.isTryAgain, isTrue);
    await add.submit();
    expect(saves, [body('seti_1'), body('seti_1')]);
  });

  test('after a decline it names the new setup', () async {
    final confirm = FakeConfirm(const CardSetupFailed());
    final add = page(confirm);
    await add.start();
    add.cardChanged(complete: true);
    await add.submit();
    confirm.result = const CardSetupAdded(testPm);
    await add.submit();
    expect(saves, [body('seti_2')]);
  });

  test('an empty id is never sent', () async {
    noId = true;
    final add = page(FakeConfirm());
    await add.start();
    add.cardChanged(complete: true);
    await add.submit();
    expect(saves, [
      {'paymentMethodId': testPm, 'consent': true},
    ]);
  });

  test('two pages open at once: each names its own setup', () async {
    final first = page(FakeConfirm());
    await first.start();
    final second = page(FakeConfirm());
    await second.start();
    first.cardChanged(complete: true);
    await first.submit();
    expect(saves, [body('seti_1')]);
  });
}
