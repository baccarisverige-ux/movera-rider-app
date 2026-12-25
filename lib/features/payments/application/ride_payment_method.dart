import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// W2 switch openers: the ONE current payment method of a booked ride, as
/// an app brand (`cash`, `card:<pm>`, `apple`, `google_pay`), that the ride
/// screens (Ride details row, ride card lines, route-change notes) listen
/// to. The server's projection is the truth: every answer that carries
/// `paymentMethod` replaces the value.
class RidePaymentMethod extends ValueNotifier<String> {
  RidePaymentMethod({required String label, String? id, this.onChange})
    : _bookedLabel = label,
      _bookedBrand = initialBrand(label, id),
      super(initialBrand(label, id));

  /// The booked label stays what is shown while the method is unchanged
  /// ("Cash", "Visa •••• 4242").
  final String _bookedLabel;
  final String _bookedBrand;

  /// Called with every new brand (a projection that said another method, a
  /// switch): the app writes it to the ride session and the saved ride, so
  /// "Search again" / "Try again" book with it ([appRememberRidePayment]).
  final ValueChanged<String>? onChange;

  @override
  set value(String brand) {
    final changed = brand != super.value;
    super.value = brand;
    if (changed && isBrandValue(brand)) onChange?.call(brand);
  }

  /// A booking brand (`cash`, `card:<pm>`, `apple`, `google_pay`, an app
  /// method), not a shown label such as "Visa •••• 4242".
  static bool isBrandValue(String value) =>
      value == 'cash' ||
      value == 'apple' ||
      value == 'google_pay' ||
      value.startsWith('card:') ||
      isAppMethod(value);

  /// [isBrandValue] of the current value.
  bool get isBrand => isBrandValue(value);

  /// Whether the ride is paid in the car: the method itself; the shown name
  /// only while no method is known.
  bool get paidInCar => isBrand ? value == 'cash' : L10n.isCashLabel(value);

  /// N1: back on a screen after another one changed the method (Finding
  /// after Waiting): takes [stored] (the session's or the saved ride's
  /// method) when it is a brand; a label or nothing changes nothing.
  void adopt(String? stored) {
    final brand = stored?.trim() ?? '';
    if (isBrandValue(brand)) value = brand;
  }

  /// The method "Try again" / "Search again" book with: the current brand,
  /// else [fallback] (the session's / ended ride's id).
  String? rebookBrand(String? fallback) => isBrand ? value : fallback;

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
  /// (`cash` = Pay in car, `card:<pm>` = "Card").
  static String labelOf(String brand) => switch (brand) {
    'apple' || 'apple_pay' => 'Apple Pay',
    'google_pay' => 'Google Pay',
    // Never a pm_… id on screen: the rider's saved card by its name, one
    // that is not known here reads "Card" (translated).
    final String b when b.startsWith('card:') =>
      AppScope.instance.savedCards.byMethodBrand(b)?.displayName ?? 'Card',
    _ => brand,
  };

  /// [labelOf] the current brand.
  /// After the app was opened again the server's answer says only "Card":
  /// then too the card's own name.
  String get label =>
      value == _bookedBrand &&
          !(_bookedLabel == 'Card' && value.startsWith('card:'))
      ? _bookedLabel
      : labelOf(value);

  /// The same value as labels (for the Ride details Payment row).
  late final ValueListenable<String> labels = _Labels(this);

  /// `TripProjection.switchCardHold.amount` of the last read (contract
  /// 0.18.247): what would be held if the ride moved to a card, Apple Pay or
  /// Google Pay now. Null: the server names none (an older one, or nothing
  /// is held); the app shows no amount then and never works one out.
  Money? switchCardHold;

  /// `TripProjection.payInCarUntil` of the last read, on the phone's clock
  /// (contract 0.18.277 `cardPayments.bookedToPayInCar`): a ride booked for
  /// later by card, Apple Pay or Google Pay may be changed to pay in the car
  /// until then. Null: Pay in car stays locked on a card ride.
  DateTime? payInCarUntil;

  /// Whether Pay in car is locked while the ride is paid with [brand].
  bool locksPayInCar(String brand, {DateTime? now}) {
    if (!isCardRide(brand)) return false;
    final until = payInCarUntil;
    return until == null || !(now ?? DateTime.now()).isBefore(until);
  }

  /// The brand of a server projection (`paymentMethod` +
  /// `paymentMethodId`), null when the answer does not say.
  static String? brandOf(Object? response) {
    if (response is! Map) return null;
    final ride = response['projection'] ?? response['ride'] ?? response;
    if (ride is! Map) return null;
    final app = ride['appPaymentMethod'];
    if (app is String && isAppMethod(app)) return app.trim();
    final method = ride['paymentMethod'];
    if (method is! String || method.trim().isEmpty) return null;
    final id = ride['paymentMethodId'];
    // L-METHOD-CARD-EMPTY-ID: a card without its id names no card to book
    // with: no brand, the method known here stays.
    if (method.trim() == 'card' && (id is! String || id.trim().isEmpty)) {
      return null;
    }
    return PaymentDefault(
      method: method.trim(),
      paymentMethodId: id is String && id.isNotEmpty ? id : null,
    ).brand;
  }

  /// The highest projection version whose method was taken; null while no
  /// answer said one.
  int? _version;

  /// The ride [_version] belongs to; null while no answer named one.
  String? _versionRide;

  /// The ride id of [response] (`tripId`), null when it does not say.
  static String? rideOf(Object? response) {
    if (response is! Map) return null;
    final ride = response['projection'] ?? response['ride'] ?? response;
    final id = ride is Map ? ride['tripId'] : null;
    return id is String && id.isNotEmpty ? id : null;
  }

  /// The projection version of [response], null when it does not say.
  static int? versionOf(Object? response) {
    if (response is! Map) return null;
    final ride = response['projection'] ?? response['ride'] ?? response;
    final version = ride is Map ? ride['version'] : null;
    return version is num ? version.toInt() : null;
  }

  /// Takes the projection's method; true when it said one. An answer older
  /// than the one taken before is refused (L-METHOD-NEWS-CASH, H).
  bool observeProjection(Object? response) {
    final brand = brandOf(response);
    if (brand == null) return false;
    final version = versionOf(response);
    // The kept version is one ride's: after Search again the new ride's
    // versions start low again.
    final ride = rideOf(response);
    if (ride != null && ride != _versionRide) {
      _versionRide = ride;
      _version = null;
    }
    final known = _version;
    if (version != null && known != null && version < known) return false;
    if (version != null) _version = version;
    value = brand;
    return true;
  }

  /// Live news or the normal read ([RideRealtimeEvent.ridePayment]). A
  /// card named without its id never replaces the same method known better.
  void observeLive(Map<Object?, Object?> payment) {
    if (payment['paymentMethodId'] == null &&
        payment['paymentMethod'] == PaymentDefault.fromBrand(value).method) {
      return;
    }
    // L-METHOD-NEWS-CASH: a ride paid by card, Apple Pay or Google Pay never
    // goes back to Pay in the car on news (news without a version passes
    // the order check); the read of the ride ([reread]) stays the truth.
    // Contract 0.18.277: a booked card ride may be changed to pay in the car
    // (on her other phone): news with a NEWER version than the known one.
    if (isCardRide(value) &&
        brandOf(payment) == 'cash' &&
        !movedToPayInCar(payment) &&
        !_newerThanKnown(payment)) {
      return;
    }
    observeProjection(payment);
  }

  bool _newerThanKnown(Map<Object?, Object?> payment) {
    final (version, known) = (versionOf(payment), _version);
    if (version == null || known == null || version <= known) return false;
    final ride = rideOf(payment);
    return ride == null || ride == _versionRide;
  }

  /// Decision 122 (contract 0.18.252 `cardPayments.renewalRefused`): the
  /// server changed the booked card ride to pay in the car
  /// (`cardRenewal.state` moved_to_pay_in_car). That change is taken.
  static bool movedToPayInCar(Map<Object?, Object?> payment) =>
      switch (payment['cardRenewal']) {
        {'state': 'moved_to_pay_in_car'} => true,
        _ => false,
      };

  /// A ride whose card is held: Pay in the car is locked for it (the same
  /// methods as the payment switch's lock).
  static bool isCardRide(String brand) =>
      brand == 'apple' ||
      brand == 'apple_pay' ||
      brand == 'google_pay' ||
      brand.startsWith('card:');

  /// After a stale or network answer: reads the ride again
  /// (`GET /trips/{id}`) and takes its method and version. A failed read
  /// leaves the value as it was. True when the server answered.
  Future<bool> reread(
    ApiClient api,
    String tripId, {
    RideSession? session,
  }) async {
    try {
      final response = await api.get(api.tripPath(tripId));
      session?.observeProjection(response);
      final ride = response['projection'] ?? response['ride'] ?? response;
      switchCardHold = ride is Map
          ? CardHold.fromWire(ride['switchCardHold'])
          : null;
      final until = ride is Map
          ? WireTime.tryParse(ride['payInCarUntil'])
          : null;
      payInCarUntil = until == null ? null : ServerClock.toDevice(until);
      observeProjection(response);
      return true;
    } catch (_) {
      // Kept: the last known method stays shown.
      return false;
    }
  }
}

/// The app's re-read (the app's API and ride session).
Future<bool> appRereadRidePayment(String tripId, RidePaymentMethod method) {
  final scope = AppScope.instance;
  return method.reread(scope.api, tripId, session: scope.ride);
}

/// The methods a BOOKED ride can switch to: what its trip zone offers now
/// (Pay in car, Apple Pay on iPhone, Google Pay on Android, the usable
/// saved cards), its current method always listed. Apple Pay / Google Pay
/// only where [walletReady] says the phone can (never on the web). A config
/// that cannot be read: the current method only (no guessing).
Future<RideMethods> bookedRideMethods({
  required String current,
  required Future<MethodOffer> Function(String method) offer,
  required Future<List<SavedCard>> Function() cards,
  Future<bool> Function(String method)? walletReady,
  TargetPlatform platform = TargetPlatform.android,
  bool web = kIsWeb,
}) => startBookedRideMethods(
  offer: offer,
  cards: cards,
  walletReady: walletReady,
  platform: platform,
  web: web,
)(current);

/// [bookedRideMethods] with its reads started now, at the same time (the
/// cards do not wait for the phone's wallet); the ride's current method is
/// told later, when the ride itself has been read.
Future<RideMethods> Function(String current) startBookedRideMethods({
  required Future<MethodOffer> Function(String method) offer,
  required Future<List<SavedCard>> Function() cards,
  Future<bool> Function(String method)? walletReady,
  TargetPlatform platform = TargetPlatform.android,
  bool web = kIsWeb,
}) {
  Future<bool> on(String method) async {
    try {
      return await offer(method) == MethodOffer.available;
    } catch (_) {
      return false;
    }
  }

  Future<bool> wallet(String method) async {
    if (web || !await on(method)) return false;
    try {
      return await (walletReady?.call(method) ?? Future.value(false));
    } catch (_) {
      return false;
    }
  }

  var cardsRead = false;
  Future<List<String>> cardBrands() async {
    if (!await on('card')) return const [];
    final saved = await cards();
    cardsRead = true;
    return [for (final card in saved) 'card:${card.id}'];
  }

  final reads = Future.wait([
    on('cash').then((yes) => [if (yes) 'cash']),
    if (platform == TargetPlatform.iOS)
      wallet('apple_pay').then((yes) => [if (yes) 'apple']),
    if (platform == TargetPlatform.android)
      wallet('google_pay').then((yes) => [if (yes) 'google_pay']),
    cardBrands(),
  ]);
  // A failure is thrown to the one who asks for the list, not before.
  reads.ignore();
  return (current) async {
    final brands = [for (final part in await reads) ...part];
    if (!brands.contains(current)) brands.insert(0, current);
    return RideMethods(
      selectable: brands,
      current: current,
      cardsRead: cardsRead,
    );
  };
}

/// M1: the ride's new method goes to the ride session (what "Search again"
/// / "Try again" book with) and to the saved ride (paymentMethod +
/// paymentMethodId), only for the session's own ride.
Future<void> rememberRidePayment(
  String brand, {
  required RideSession session,
  required Future<RideSnapshot?> Function() read,
  required Future<void> Function(RideSnapshot snapshot) save,
}) async {
  session.bookedPaymentMethodId = brand;
  try {
    final saved = await read();
    final id = session.rideId;
    if (saved == null || id == null || saved.rideId != id) return;
    await save(
      saved.copyWith(
        paymentMethod: RidePaymentMethod.labelOf(brand),
        paymentMethodId: brand,
      ),
    );
  } catch (_) {
    // The session holds it; the next snapshot save carries it.
  }
}

/// The app's [rememberRidePayment].
void appRememberRidePayment(String brand) {
  unawaited(
    rememberRidePayment(
      brand,
      session: AppScope.instance.ride,
      read: RideSnapshotStore.read,
      save: RideSnapshotStore.save,
    ),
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

/// N2: loads the deferred switch; a failed load (no connection on the web)
/// shows the usual "no connection" words. True when loaded and [context]
/// is still mounted.
Future<bool> loadPaySwitch(
  BuildContext context,
  Future<void> Function() load,
) async {
  try {
    await load();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            key: const ValueKey('payment-switch-load-failed'),
            content: Text(L10n.current.apiUnreachable),
          ),
        );
    }
    return false;
  }
  return context.mounted;
}
