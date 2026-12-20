import 'package:flutter/foundation.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// W2 switch openers: the ONE current payment method of a booked ride, as
/// an app brand (`cash`, `card:<pm>`, `apple`, `google_pay`), that the ride
/// screens (Ride details row, ride card lines, route-change notes) listen
/// to. The server's projection is the truth: every answer that carries
/// `paymentMethod` replaces the value.
class RidePaymentMethod extends ValueNotifier<String> {
  RidePaymentMethod({required String label, String? id})
    : super(initialBrand(label, id));

  /// The booked value: the method id when the screen has it, else the
  /// stored label (any Pay in car name reads `cash`; other labels stay as
  /// they are and are shown as they are).
  static String initialBrand(String label, String? id) {
    final value = id?.trim() ?? '';
    if (value.isNotEmpty) {
      return value == 'apple_pay' ? 'apple' : value;
    }
    return L10n.isCashLabel(label) ? 'cash' : label;
  }

  /// What the ride screens show for [brand] (they pass it through
  /// `paymentLabelFor`): Apple Pay / Google Pay by name, the rest as is
  /// (`cash` = Pay in car, `card:<pm>` = Card).
  static String labelOf(String brand) => switch (brand) {
    'apple' || 'apple_pay' => 'Apple Pay',
    'google_pay' => 'Google Pay',
    _ => brand,
  };

  /// [labelOf] the current brand.
  String get label => labelOf(value);

  /// The same value as labels (for the Ride details Payment row).
  late final ValueListenable<String> labels = _Labels(this);

  /// The brand of a server projection (`paymentMethod` +
  /// `paymentMethodId`), null when the answer does not say.
  static String? brandOf(Object? response) {
    if (response is! Map) return null;
    final ride = response['projection'] ?? response['ride'] ?? response;
    if (ride is! Map) return null;
    final method = ride['paymentMethod'];
    if (method is! String || method.trim().isEmpty) return null;
    final id = ride['paymentMethodId'];
    return PaymentDefault(
      method: method.trim(),
      paymentMethodId: id is String && id.isNotEmpty ? id : null,
    ).brand;
  }

  /// Takes the projection's method; true when it said one.
  bool observeProjection(Object? response) {
    final brand = brandOf(response);
    if (brand == null) return false;
    value = brand;
    return true;
  }

  /// After a stale or network answer: reads the ride again
  /// (`GET /trips/{id}`) and takes its method and version. A failed read
  /// leaves the value as it was.
  Future<void> reread(
    ApiClient api,
    String tripId, {
    RideSession? session,
  }) async {
    try {
      final response = await api.get(api.tripPath(tripId));
      session?.observeProjection(response);
      observeProjection(response);
    } catch (_) {
      // Kept: the last known method stays shown.
    }
  }
}

/// The app's re-read (the app's API and ride session).
Future<void> appRereadRidePayment(String tripId, RidePaymentMethod method) {
  final scope = AppScope.instance;
  return method.reread(scope.api, tripId, session: scope.ride);
}

/// The methods a BOOKED ride can switch to: what its zone offers now
/// (Pay in car, Apple Pay on iPhone, Google Pay on Android, the usable
/// saved cards), its current method always listed. A config that cannot be
/// read: the current method only (no guessing).
Future<RideMethods> bookedRideMethods({
  required String current,
  required Future<MethodOffer> Function(String method) offer,
  required Future<List<SavedCard>> Function() cards,
  TargetPlatform platform = TargetPlatform.android,
}) async {
  final brands = <String>[];
  Future<bool> on(String method) async {
    try {
      return await offer(method) == MethodOffer.available;
    } catch (_) {
      return false;
    }
  }

  if (await on('cash')) brands.add('cash');
  if (platform == TargetPlatform.iOS && await on('apple_pay')) {
    brands.add('apple');
  }
  if (platform == TargetPlatform.android && await on('google_pay')) {
    brands.add('google_pay');
  }
  if (await on('card')) {
    for (final card in await cards()) {
      brands.add('card:${card.id}');
    }
  }
  if (!brands.contains(current)) brands.insert(0, current);
  return RideMethods(selectable: brands, current: current);
}

/// The app's [bookedRideMethods]: the rider's zone config, the saved cards.
Future<RideMethods> appBookedRideMethods(String current) {
  final scope = AppScope.instance;
  return bookedRideMethods(
    current: current,
    offer: (method) async {
      final zone = await currentRiderZone();
      return methodOfferIn(await scope.riderConfig.forZone(zone.id), method);
    },
    cards: () async {
      await scope.savedCards.load();
      return scope.savedCards.usable();
    },
    platform: defaultTargetPlatform,
  );
}

class _Labels implements ValueListenable<String> {
  _Labels(this._method);
  final RidePaymentMethod _method;

  @override
  String get value => _method.label;

  @override
  void addListener(VoidCallback listener) => _method.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _method.removeListener(listener);
}
