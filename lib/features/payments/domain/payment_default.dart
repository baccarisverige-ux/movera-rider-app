import 'package:flutter/foundation.dart';

/// Payment screens D-1 (P2b foundations): the ride profile a default
/// belongs to (`contract.json#riderPaymentDefaults`).
enum RideProfileKind { personal, business }

/// One profile's default payment method in contract words: a method
/// (`cash`, `card`, `apple_pay`, `google_pay`) and, for a card, its saved
/// card id.
@immutable
class PaymentDefault {
  const PaymentDefault({required this.method, this.paymentMethodId});

  final String method;
  final String? paymentMethodId;

  /// The brand the app's ride selection uses (`cash`, `apple`,
  /// `google_pay`, `card:<id>`).
  String get brand => switch (method) {
    'apple_pay' => 'apple',
    'card' => 'card:${paymentMethodId ?? ''}',
    _ => method,
  };

  /// Today's single default brand in contract words; nothing → Pay in car.
  static PaymentDefault fromBrand(String? brand) => switch (brand) {
    null || '' => const PaymentDefault(method: 'cash'),
    'apple' || 'apple_pay' => const PaymentDefault(method: 'apple_pay'),
    'google' || 'google_pay' => const PaymentDefault(method: 'google_pay'),
    final String b when b.startsWith('card:') => PaymentDefault(
      method: 'card',
      paymentMethodId: b.substring('card:'.length),
    ),
    final String b => PaymentDefault(method: b),
  };

  static PaymentDefault? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final method = raw['method'];
    final id = raw['paymentMethodId'];
    if (method is! String || method.isEmpty) return null;
    return PaymentDefault(
      method: method,
      paymentMethodId: id is String ? id : null,
    );
  }

  Map<String, Object> toJson() => {
    'method': method,
    if (method == 'card' && paymentMethodId != null)
      'paymentMethodId': paymentMethodId!,
  };

  @override
  bool operator ==(Object other) =>
      other is PaymentDefault &&
      other.method == method &&
      other.paymentMethodId == paymentMethodId;

  @override
  int get hashCode => Object.hash(method, paymentMethodId);

  @override
  String toString() => 'PaymentDefault($method, $paymentMethodId)';
}

/// Both profiles' defaults; each null until set.
@immutable
class ProfilePaymentDefaults {
  const ProfilePaymentDefaults({this.personal, this.business});

  final PaymentDefault? personal;
  final PaymentDefault? business;

  PaymentDefault? of(RideProfileKind profile) =>
      profile == RideProfileKind.personal ? personal : business;

  static ProfilePaymentDefaults fromJson(Map<String, dynamic> json) =>
      ProfilePaymentDefaults(
        personal: PaymentDefault.fromJson(json['personal']),
        business: PaymentDefault.fromJson(json['business']),
      );
}
