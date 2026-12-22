import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/profile_payment_defaults_repository.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';

/// Payment screens D-2: fakes shared by the Payment screen tests.
final paymentNow = DateTime.utc(2026, 12, 17, 12);

const visa = SavedCard(
  id: 'pm_visa',
  brand: 'visa',
  last4: '4242',
  expMonth: 8,
  expYear: 2029,
  holder: '',
);
const expiredCard = SavedCard(
  id: 'pm_old',
  brand: 'mastercard',
  last4: '4444',
  expMonth: 11,
  expYear: 2026,
  holder: '',
);

class FakeDefaults implements ProfilePaymentDefaultsRepository {
  FakeDefaults([this.defaults = const ProfilePaymentDefaults()]);

  ProfilePaymentDefaults? defaults;
  Object? saveError;
  final saves = <String>[];

  @override
  Future<ProfilePaymentDefaults?> load() async => defaults;

  @override
  Future<ProfilePaymentDefaults> save(
    RideProfileKind profile,
    PaymentDefault value, {
    String? zoneId,
  }) async {
    saves.add('${profile.name} ${value.brand}');
    final e = saveError;
    if (e != null) throw e;
    final d = defaults ?? const ProfilePaymentDefaults();
    return defaults = profile == RideProfileKind.personal
        ? ProfilePaymentDefaults(personal: value, business: d.business)
        : ProfilePaymentDefaults(personal: d.personal, business: value);
  }
}

class Harness {
  Harness({
    this.platform = TargetPlatform.iOS,
    Map<String, String>? offer,
    List<SavedCard> cards = const [visa, expiredCard],
    ProfilePaymentDefaults defaults = const ProfilePaymentDefaults(),
    this.businessAllowed = true,
    this.business = false,
    this.balance,
    this.cardAddable = true,
    this.vouchersEnabled = true,
  }) : offer =
           offer ??
           const {
             'cash': 'available',
             'card': 'available',
             'apple_pay': 'available',
             'google_pay': 'available',
           },
       server = FakeDefaults(defaults),
       store = MemorySavedCardsStore(cards);

  final TargetPlatform platform;
  final Map<String, String> offer;
  final FakeDefaults server;
  final MemorySavedCardsStore store;
  final bool businessAllowed;

  /// D-3: "+ Add payment method" shown (card on in the zone).
  final bool cardAddable;

  /// D-V: "Add voucher code" shown (vouchers on in the zone).
  final bool vouchersEnabled;
  bool business;
  Money? balance;
  final businessSaves = <bool>[];

  Future<MethodOffer> offerOf(String method) async => switch (offer[method]) {
    'available' => MethodOffer.available,
    'coming_soon' => MethodOffer.comingSoon,
    _ => MethodOffer.off,
  };

  late final controller = PaymentScreenController(
    defaults: ProfilePaymentDefaultController(
      repository: server,
      legacy: MemoryDefaultPaymentStore('cash'),
      offer: offerOf,
      cards: () async => store.cards,
      platform: () => platform,
      clock: () => paymentNow,
    ),
    cards: SavedCardsController(store: store),
    offer: offerOf,
    shownBalance: () async => balance,
    loadBusiness: () async => business,
    saveBusiness: (value) async {
      businessSaves.add(value);
      business = value;
    },
    businessAllowed: businessAllowed,
    cardAddable: () async => cardAddable,
    vouchersAvailable: () async => vouchersEnabled,
    platform: () => platform,
    clock: () => paymentNow,
  );
}
