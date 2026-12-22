import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/config/app_payment_method_ids.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';

/// Contract v0.18.229 `appPaymentMethods` (P2 step K5a): Klarna, Revolut Pay
/// and Link, paid in the app. Each is behind its country switch and the
/// server's readiness, and behind this app's own lock ([appMethodsOpen]) until
/// K5b, so today nothing here reaches a screen. This file is the
/// ONE source the Payment screens and the ride list read them from.
export 'package:movera_rider/core/config/app_payment_method_ids.dart';

/// One of the three (never a card method, never cash, never the wallet).
bool isAppMethod(String? method) => kAppMethods.contains(method?.trim());

/// The brand's name (not translated: a brand name), or null for any other id.
String? appMethodName(String? method) => switch (method?.trim()) {
  'klarna' => 'Klarna',
  'revolut_pay' => 'Revolut Pay',
  'link' => 'Link',
  _ => null,
};

/// One served app method: its id, its name and how far ahead it can book
/// (Revolut Pay: 5 days; null = the zone's own window).
@immutable
class AppMethodRow {
  const AppMethodRow({required this.id, required this.name, this.maxAheadDays});

  final String id;
  final String name;
  final int? maxAheadDays;

  @override
  bool operator ==(Object other) =>
      other is AppMethodRow &&
      other.id == id &&
      other.name == name &&
      other.maxAheadDays == maxAheadDays;

  @override
  int get hashCode => Object.hash(id, name, maxAheadDays);
}

/// The app methods [config] serves, in contract order: listed by the zone and
/// `available` in its paymentOptions (an older server without paymentOptions
/// serves none; coming soon is never used for them). Klarna is never offered
/// for a Business ride (contract `appPaymentMethods.business`, owner
/// 2026-12-15 "Klarna hidden in Business").
List<AppMethodRow> appMethodsServed(
  RiderAppConfig? config, {
  required bool business,
}) {
  if (config == null || !appMethodsOpen) return const [];
  return [
    for (final id in kAppMethods)
      if (config.appPaymentMethods.contains(id) &&
          config.appPaymentOptions[id] == 'available' &&
          !(business && id == 'klarna'))
        AppMethodRow(
          id: id,
          name: appMethodName(id)!,
          maxAheadDays: config.paymentMaxAheadDays[id],
        ),
  ];
}
