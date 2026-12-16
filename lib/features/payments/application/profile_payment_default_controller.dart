import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/profile_payment_defaults_repository.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';

/// Payment screens D-1 (P2b foundations, `contract.json#riderPaymentDefaults`):
/// the default payment method of a ride profile.
/// - From the server (`GET /rider/payment-defaults`); an older server (404),
///   a server that cannot be reached, or a profile with no default yet:
///   today's single default ([legacy]), never an error.
/// - A default that can no longer be used (its card removed or expired, its
///   method not offered here now, Apple Pay on Android / Google Pay on iOS)
///   falls back to Apple Pay (iOS) / Google Pay (Android) when the zone
///   offers it, else Pay in car; the fallback is written back with PUT
///   (a failed write is no error). When the saved cards could not be read a
///   card default falls back for now but is not overwritten.
class ProfilePaymentDefaultController {
  ProfilePaymentDefaultController({
    required ProfilePaymentDefaultsRepository repository,
    required DefaultPaymentStore legacy,
    required Future<String?> Function(String method) offer,
    required Future<List<SavedCard>?> Function() cards,
    TargetPlatform Function()? platform,
    DateTime Function()? clock,
  }) : _repository = repository,
       _legacy = legacy,
       _offer = offer,
       _cards = cards,
       _platform = platform ?? (() => defaultTargetPlatform),
       _clock = clock ?? DateTime.now;

  final ProfilePaymentDefaultsRepository _repository;
  final DefaultPaymentStore _legacy;

  /// The zone's state of a method: `available`, `coming_soon` or null.
  final Future<String?> Function(String method) _offer;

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
    if (!reached || server == null || stored == null) {
      final today = PaymentDefault.fromBrand(await _legacy.read());
      // An older or unreachable server: today's single default as it is.
      if (!reached || server == null) return today;
      return _checked(profile, today, writeBack: false);
    }
    return _checked(profile, stored, writeBack: true);
  }

  /// Sets [profile]'s default; an older server keeps today's single default.
  Future<void> setDefault(RideProfileKind profile, PaymentDefault value) async {
    try {
      await _repository.save(profile, value);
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

  Future<PaymentDefault> _checked(
    RideProfileKind profile,
    PaymentDefault value, {
    required bool writeBack,
  }) async {
    final cards = value.method == 'card' ? await _cards() : const <SavedCard>[];
    if (await _usable(value, cards)) return value;
    final fallback = await _fallback();
    // Cards that could not be read never overwrite a card default.
    if (value.method == 'card' && cards == null) return fallback;
    try {
      await _repository.save(profile, fallback);
    } catch (error) {
      AppLog.warning(
        'payments.profile_default_write_back_failed',
        extra: {'error': '$error'},
      );
    }
    return fallback;
  }

  bool get _ios => _platform() == TargetPlatform.iOS;

  Future<bool> _usable(PaymentDefault value, List<SavedCard>? cards) async {
    if (value.method == 'apple_pay' && !_ios) return false;
    final android = _platform() == TargetPlatform.android;
    if (value.method == 'google_pay' && !android) return false;
    if (await _offer(value.method) != 'available') return false;
    if (value.method != 'card') return true;
    if (cards == null) return false;
    final now = _clock();
    return cards.any((c) => c.id == value.paymentMethodId && !c.expiredAt(now));
  }

  Future<PaymentDefault> _fallback() async {
    final wallet = _ios
        ? 'apple_pay'
        : (_platform() == TargetPlatform.android ? 'google_pay' : null);
    if (wallet != null && await _offer(wallet) == 'available') {
      return PaymentDefault(method: wallet);
    }
    return const PaymentDefault(method: 'cash');
  }
}
