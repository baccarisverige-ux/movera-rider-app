import 'package:flutter/services.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/fee_payment/data/stripe_fee_payment_sheet.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/stripe_card_setup.dart';
// The plugin's real channel class (not exported): it builds what iOS receives.
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:stripe_platform_interface/src/method_channel_stripe.dart';

/// Proof (Rules plan/REMINDERS.md "OPEN (Apple step)"): when the bank's own
/// app runs the 3-D Secure check on an iPhone, Stripe needs a return address
/// to bring the rider back into Movera. These tests read what the app really
/// hands to Stripe's iPhone plugin. A stand-in answers; no real Stripe.
///
/// The address is the one contract.json#appPaymentMethods.redirect reserves.
/// confirmSetupIntent has no address of its own: the plugin builds
/// `<urlScheme>://safepay` from the scheme set at start (stripe_ios 11.5.0,
/// StripeSdk.swift:296, Mappers.swift:770).
const _scheme = 'movera-rider';
const _address = '$_scheme://stripe-redirect';
const _pluginAddress = '$_scheme://safepay';

/// Mappers.mapToReturnURL of the plugin.
String? _pluginReturnUrl(Object? urlScheme) =>
    urlScheme == null ? null : '$urlScheme://safepay';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('bank-return-stand-in', JSONMethodCodec());
  final sent = <String, Map<String, dynamic>>{};

  setUpAll(() {
    // flutter_stripe keeps the first platform it sees: the iPhone one here.
    StripePlatform.instance = MethodChannelStripe(
      methodChannel: channel,
      platformIsIos: true,
      platformIsAndroid: false,
    );
  });

  setUp(() {
    sent.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          sent[call.method] = Map<String, dynamic>.from(call.arguments as Map);
          // The bank check is closed: every path accepts this answer.
          return switch (call.method) {
            'handleNextAction' ||
            'confirmSetupIntent' ||
            'presentPaymentSheet' => {
              'error': {'code': 'Canceled', 'message': 'closed'},
            },
            _ => <String, dynamic>{},
          };
        });
  });

  test('stand-in check: a bank check reaches the iPhone plugin', () async {
    expect(
      await stripeNextAction('pi_1_secret_x', 'pk_test_x'),
      isA<CardActionCancelledByRider>(),
    );
    expect(sent['initialise']!['publishableKey'], 'pk_test_x');
    expect(
      sent['handleNextAction']!['paymentIntentClientSecret'],
      'pi_1_secret_x',
    );
  });

  test(
    'ride hold, payment switch, Pay now: the bank check has a return address',
    () async {
      await stripeNextAction('pi_1_secret_x', 'pk_test_x');
      expect(sent['handleNextAction']!['returnURL'], _address);
    },
  );

  test('Add card: the bank check has a return address', () async {
    expect(
      await stripeConfirmCardSetup('seti_1_secret_x', 'pk_test_x'),
      isA<CardSetupCancelled>(),
    );
    expect(sent, contains('confirmSetupIntent'));
    expect(_pluginReturnUrl(sent['initialise']!['urlScheme']), _pluginAddress);
  });

  test('Fee payment sheet: the bank check has a return address', () async {
    await const StripeFeePaymentSheet().present(
      clientSecret: 'pi_2_secret_x',
      publishableKey: 'pk_test_x',
      countryCode: 'SE',
      googlePay: false,
    );
    final params = sent['initPaymentSheet']!['params'] as Map;
    expect(params['paymentIntentClientSecret'], 'pi_2_secret_x');
    expect(params['returnURL'], _address);
  });
}
