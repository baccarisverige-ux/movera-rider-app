import 'dart:async';

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/payments/application/add_card_controller.dart';
import 'package:movera_rider/features/payments/data/card_setup_repository.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// Payment screens D-3: fakes for the Add card tests. The secret, the key
/// and the pm_ id are test values; tests check none of them is ever logged.
const testSecret = 'seti_1Test_secret_Abc123';
const testKey = 'pk_test_51TestKey';
const testPm = 'pm_1TestCard';

const newCard = SavedCard(
  id: testPm,
  brand: 'visa',
  last4: '1881',
  expMonth: 9,
  expYear: 2030,
  holder: '',
);

ApiError apiError(int? status, {String code = 'x', String? reason}) =>
    ApiError(code: code, message: 'm', statusCode: status, reason: reason);

class FakeCardSetup implements CardSetupRepository {
  FakeCardSetup({this.consentText = 'Server consent text.'});

  final String? consentText;
  Object? startError;
  final saveErrors = <Object>[];
  int starts = 0;
  final saved = <String>[];

  @override
  Future<CardSetup> start() async {
    starts++;
    final e = startError;
    if (e != null) throw e;
    return CardSetup(
      setupIntentId: 'seti_1Test',
      clientSecret: testSecret,
      publishableKey: testKey,
      consentText: consentText,
    );
  }

  @override
  Future<SavedCard> save(
    String paymentMethodId, {
    String? setupIntentId,
  }) async {
    saved.add(paymentMethodId);
    if (saveErrors.isNotEmpty) throw saveErrors.removeAt(0);
    return newCard;
  }
}

/// Stripe's confirm: answers [result], or waits for [gate] when set.
class FakeConfirm {
  FakeConfirm([this.result = const CardSetupAdded(testPm)]);

  CardSetupResult result;
  Completer<CardSetupResult>? gate;
  final calls = <(String, String?)>[];

  Future<CardSetupResult> call(String secret, String? key) {
    calls.add((secret, key));
    final g = gate;
    return g != null ? g.future : Future.value(result);
  }
}

class AddFlow {
  AddFlow({String? consentText = 'Server consent text.'})
    : setup = FakeCardSetup(consentText: consentText);

  final FakeCardSetup setup;
  final confirm = FakeConfirm();
  int refreshes = 0;

  AddCardController controller() => AddCardController(
    setup: setup,
    confirm: confirm.call,
    refreshCards: () async => refreshes++,
  );
}
