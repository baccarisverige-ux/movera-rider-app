import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/application/profile_default_payment_store.dart';
import 'package:movera_rider/features/payments/data/profile_payment_defaults_repository.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L-RIDER-DEFAULT-NOT-APPLIED (owner 2026-12-20): the card ticked as the
/// default on the Payment screen (PUT /rider/payment-defaults, per profile)
/// was not chosen when Choose a ride opened (from Home or Rebook): it read
/// the old single default (GET /payment-methods), which answers cash.
const _visa = SavedCard(
  id: 'pm_visa4242',
  brand: 'visa',
  last4: '4242',
  expMonth: 12,
  expYear: 2034,
  holder: '',
);

class _Server implements ProfilePaymentDefaultsRepository {
  _Server(this.defaults);
  ProfilePaymentDefaults defaults;
  final puts = <String>[];

  @override
  Future<ProfilePaymentDefaults?> load() async => defaults;

  @override
  Future<ProfilePaymentDefaults> save(
    RideProfileKind profile,
    PaymentDefault value,
  ) async {
    puts.add('${profile.name}:${value.brand}');
    return defaults;
  }
}

/// The old single default: always cash, like GET /payment-methods.
class _Legacy implements DefaultPaymentStore {
  final saves = <String>[];
  @override
  Future<String?> read() async => 'cash';
  @override
  Future<void> save(String brand) async => saves.add(brand);
}

const _cardDefault = PaymentDefault(
  method: 'card',
  paymentMethodId: 'pm_visa4242',
);

Future<(RideSelectionController, _Server, _Legacy)> _open({
  required Set<String> offered,
  PaymentDefault personal = _cardDefault,
  PaymentDefault business = const PaymentDefault(method: 'cash'),
}) async {
  final cardsStore = MemorySavedCardsStore([_visa]);
  final cards = SavedCardsController(store: cardsStore);
  await cards.load();
  final server = _Server(
    ProfilePaymentDefaults.fromJson({
      'personal': personal.toJson(),
      'business': business.toJson(),
    }),
  );
  final legacy = _Legacy();
  final defaults = ProfilePaymentDefaultController(
    repository: server,
    legacy: legacy,
    offer: (m) async =>
        offered.contains(m) ? MethodOffer.available : MethodOffer.off,
    cards: () async => cards.usable(),
  );
  final s = RideSelectionController(
    currency: 'SEK',
    savedCards: cards,
    paymentStore: ProfileDefaultPaymentStore(defaults),
  );
  s.platformPayReady = true;
  addTearDown(s.dispose);
  return (s, server, legacy);
}

String? _chosen(RideSelectionController s) => s.selectedPaymentItem()?.brand;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('Choose a ride opens with the profile default card', () async {
    final (s, _, _) = await _open(offered: {'cash', 'card'});
    s.setZonePaymentMethods(const ['cash', 'card']);
    await s.restoreDefaultPayment();
    expect(_chosen(s), 'card:pm_visa4242');
  });

  test('the Business profile uses its own default', () async {
    await RideProfileChoice.save(true);
    final (s, _, _) = await _open(
      offered: {'cash', 'card'},
      personal: const PaymentDefault(method: 'cash'),
      business: _cardDefault,
    );
    s.setZonePaymentMethods(const ['cash', 'card']);
    await s.restoreDefaultPayment();
    expect(_chosen(s), 'card:pm_visa4242');
  });

  test('card not offered in the zone: Pay in car', () async {
    final (s, server, _) = await _open(offered: {'cash'});
    s.setZonePaymentMethods(const ['cash']);
    await s.restoreDefaultPayment();
    expect(_chosen(s), 'cash');
    expect(server.puts, isEmpty, reason: 'the default is kept for other zones');
  });

  test('a card row offered late (zone config after) is still chosen', () async {
    final (s, _, _) = await _open(offered: {'cash', 'card'});
    s.setZonePaymentMethods(const ['cash']);
    await s.restoreDefaultPayment();
    expect(_chosen(s), 'cash');
    s.setZonePaymentMethods(const ['cash', 'card']);
    expect(_chosen(s), 'card:pm_visa4242');
  });

  test('a per-ride pick writes no default (no double write)', () async {
    final (s, server, legacy) = await _open(offered: {'cash', 'card'});
    s.setZonePaymentMethods(const ['cash', 'card']);
    await s.restoreDefaultPayment();
    s.selectPayment(s.payments().indexWhere((i) => i.brand == 'cash'));
    await Future<void>.delayed(Duration.zero);
    expect(server.puts, isEmpty);
    expect(legacy.saves, isEmpty);
  });

  test('Choose a ride (Home and Rebook) reads the profile default', () {
    // Rebook from Activity opens the same screen with no payment name, so
    // it restores the default through the same store (select_ride_loaders).
    final src = File(
      'lib/features/ride_selection/presentation/select_ride.dart',
    ).readAsStringSync().replaceAll(RegExp(r'\s'), '');
    expect(
      src,
      contains(
        'ProfileDefaultPaymentStore(AppScope.instance.profilePaymentDefaults,)',
      ),
    );
    expect(
      src,
      isNot(contains('paymentStore:AppScope.instance.defaultPayment')),
    );
    final loaders = File(
      'lib/features/ride_selection/presentation/select_ride_loaders.dart',
    ).readAsStringSync();
    expect(loaders, contains('await _selection.restoreDefaultPayment();'));
  });
}
