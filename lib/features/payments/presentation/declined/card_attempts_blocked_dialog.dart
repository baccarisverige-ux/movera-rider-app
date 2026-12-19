import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-4a (ruling 2026-12-16): 429 card_attempts_blocked on a
/// booking. The P1 text; "Pay in car" only when the ride lists it. Answers
/// true when the rider chose Pay in car. No retry loop, no countdown.
abstract final class CardAttemptsBlockedDialog {
  static Future<bool> show(
    BuildContext context, {
    required bool offerPayInCar,
  }) async {
    final l10n = context.l10n;
    final payInCar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('card-attempts-blocked'),
        content: Text(l10n.cardAttemptsBlocked),
        actions: [
          TextButton(
            key: const ValueKey('card-attempts-blocked-ok'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.gotIt),
          ),
          if (offerPayInCar)
            TextButton(
              key: const ValueKey('card-attempts-blocked-pay-in-car'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.payCash),
            ),
        ],
      ),
    );
    return payInCar ?? false;
  }
}
