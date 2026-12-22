import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/api_saved_cards_store.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/data/profile_payment_defaults_repository.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';

/// The zone's offer of a method as far as the app knows it (Fable D-1
/// fix 2): `off` = the config was loaded and does not list the method;
/// `unknown` = the config could not be read.
enum MethodOffer { available, comingSoon, off, unknown }

/// Payment screens D-1 (P2b foundations, `contract.json#riderPaymentDefaults`):
/// the default payment method of a ride profile.
/// - From the server (`GET /rider/payment-defaults`); an older server (404),
///   a server that cannot be reached, or a profile with no default yet:
///   today's single default ([legacy]), never an error.
/// - A default that cannot be used on this phone now falls back to Apple Pay
///   (iOS) / Google Pay (Android) when the zone offers it, else Pay in car.
/// - The fallback is written back with PUT (a failed write is no error) ONLY
///   for a card default that a card list that was really read says is
///   removed or expired (Fable D-1 fix 4). Never for a method off or coming
///   soon in THIS zone (the default is the rider's, for every zone), never
///   on an unknown offer (config not readable), never for unreadable cards,
///   never for Apple Pay on Android / Google Pay on iOS (the other phone
///   keeps it), never for today's single default.
class ProfilePaymentDefaultController {
  ProfilePaymentDefaultController({
    required ProfilePaymentDefaultsRepository repository,
    required DefaultPaymentStore legacy,
    required Future<MethodOffer> Function(String method) offer,
    required Future<List<SavedCard>?> Function() cards,
    String? Function()? offerZoneId,
    TargetPlatform Function()? platform,
    DateTime Function()? clock,
  }) : _offerZoneId = offerZoneId,
       _repository = repository,
       _legacy = legacy,
       _offer = offer,
       _cards = cards,
       _platform = platform ?? (() => defaultTargetPlatform),
       _clock = clock ?? DateTime.now;

  final ProfilePaymentDefaultsRepository _repository;
  final DefaultPaymentStore _legacy;
  final Future<MethodOffer> Function(String method) _offer;

  /// The zone [_offer] last answered for (plan job 6), sent with a fallback
  /// that is written back; null: none is sent.
  final String? Function()? _offerZoneId;

  /// The rider's saved cards; null when they could not be read.
  final Future<List<SavedCard>?> Function() _cards;
  final TargetPlatform Function() _platform;
  final DateTime Function() _clock;

  /// The default to use for [profile] now.
  Future<PaymentDefault> defaultFor(RideProfileKind profile) async {
    ProfilePaymentDefaults? server;
    var reached = true;
    try {
      server = await _repository.load();
    } catch (error) {
      reached = false;
      AppLog.warning(
        'payments.profile_default_read_failed',
        extra: {'error': '$error'},
      );
    }
    final stored = server?.of(profile);
    if (!reached || server == null) {
      // An older or unreachable server: today's single default as it is.
      return PaymentDefault.fromBrand(await _legacy.read());
    }
    if (stored == null) {
      final today = PaymentDefault.fromBrand(await _legacy.read());
      return _checked(profile, today, mayWriteBack: false);
    }
    return _checked(profile, stored, mayWriteBack: true);
  }

  /// Sets [profile]'s default; an older server keeps today's single default.
  /// [zoneId]: the zone the rider's list was built with.
  Future<void> setDefault(
    RideProfileKind profile,
    PaymentDefault value, {
    String? zoneId,
  }) async {
    try {
      await _repository.save(profile, value, zoneId: zoneId);
    } on Object catch (error) {
      final older = await _olderServer();
      if (!older) rethrow;
      AppLog.info(
        'payments.profile_default_older_server',
        extra: {'error': '$error'},
      );
      await _legacy.save(value.brand);
    }
  }

  Future<bool> _olderServer() async {
    try {
      return await _repository.load() == null;
    } catch (_) {
      return false;
    }
  }

  bool get _ios => _platform() == TargetPlatform.iOS;
  bool get _android => _platform() == TargetPlatform.android;

  Future<PaymentDefault> _checked(
    RideProfileKind profile,
    PaymentDefault value, {
    required bool mayWriteBack,
  }) async {
    final verdict = await _verdict(value);
    if (verdict == _Verdict.usable) return value;
    final fallback = await _fallback();
    if (mayWriteBack && verdict == _Verdict.cardGone) {
      try {
        await _repository.save(profile, fallback, zoneId: _offerZoneId?.call());
      } catch (error) {
        AppLog.warning(
          'payments.profile_default_write_back_failed',
          extra: {'error': '$error'},
        );
      }
    }
    return fallback;
  }

  /// usable; cardGone = a card removed / expired in a list that was read (the
  /// only cause that is true for every zone and phone); notHere = not usable
  /// here or now only (off / coming soon / unknown in this zone, wrong-platform
  /// wallet pay, unreadable cards).
  Future<_Verdict> _verdict(PaymentDefault value) async {
    if (value.method == 'apple_pay' && !_ios) return _Verdict.notHere;
    if (value.method == 'google_pay' && !_android) return _Verdict.notHere;
    switch (await _offer(value.method)) {
      case MethodOffer.unknown || MethodOffer.off || MethodOffer.comingSoon:
        return _Verdict.notHere;
      case MethodOffer.available:
        break;
    }
    if (value.method != 'card') return _Verdict.usable;
    final cards = await _cards();
    if (cards == null) return _Verdict.notHere;
    final now = _clock();
    final ok = cards.any(
      (c) => c.id == value.paymentMethodId && !c.expiredAt(now),
    );
    return ok ? _Verdict.usable : _Verdict.cardGone;
  }

  Future<PaymentDefault> _fallback() async {
    final wallet = _ios ? 'apple_pay' : (_android ? 'google_pay' : null);
    if (wallet != null && await _offer(wallet) == MethodOffer.available) {
      return PaymentDefault(method: wallet);
    }
    return const PaymentDefault(method: 'cash');
  }
}

enum _Verdict { usable, notHere, cardGone }

/// Payment screens D-2 (found while wiring D-1): the saved cards the
/// per-profile default is checked against. Null (= not read) when the
/// server store's last read failed: an unread list is never "card removed",
/// so a card default is never written back because of a failed read.
Future<List<SavedCard>?> cardsForDefaults(
  SavedCardsController controller,
  SavedCardsStore store,
) async {
  await controller.load();
  if (store is ApiSavedCardsStore && !store.lastReadOk) return null;
  return controller.list();
}
