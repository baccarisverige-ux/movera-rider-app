import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// G6 (contract v0.18.8 `arrivedWaiting.pin`): the trip PIN the rider
/// tells the driver before the trip starts. Owner 2026-11-30 ("Now build
/// all"): a light grey row with the tell-the-driver line and a white PIN
/// badge with a thin black border ("PIN 4827").
class TripPinCard extends StatelessWidget {
  const TripPinCard({super.key, required this.pin, this.compact = false});

  final String pin;

  /// The smaller popup version (owner: PIN 17 px).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final digits = pin.split('').join(' ');
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final tell = Text(
      context.l10n.tripPinTellDriver,
      style: moveraFont(
        fontSize: compact ? 12.5 : 13.5,
        fontWeight: FontWeight.w500,
        color: compact ? RiderLook.ink : const Color(0xFF3F4850),
      ),
    );
    return Semantics(
      container: true,
      label: '${context.l10n.tripPinTellDriver}: $digits',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('trip-pin-card'),
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: compact ? 8 : 10,
        ),
        decoration: BoxDecoration(
          color: compact ? RiderLook.card : const Color(0xFFF1F3F5),
          borderRadius: BorderRadius.circular(compact ? 18 : 14),
        ),
        // M1 (large text, from 1.6): the sentence stands above the PIN;
        // beside it, it was squeezed to a letter per line. Below 1.6
        // exactly as before.
        child: (large ? Column.new : Row.new)(
          crossAxisAlignment: large
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            if (large) tell else Expanded(child: tell),
            if (large) const SizedBox(height: 8) else const SizedBox(width: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: PinBadge(
                pin: pin,
                size: compact ? 17 : 20,
                line: compact ? RiderLook.fieldFrame : const Color(0xFF111111),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// White PIN badge, thin border (black, or grey on the arrived sheet), "PIN" + the spaced digits.
class PinBadge extends StatelessWidget {
  const PinBadge({
    super.key,
    required this.pin,
    this.size = 20,
    this.line = const Color(0xFF111111),
  });

  final String pin;
  final double size;
  final Color line;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('pin-badge'),
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: size * 0.2),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: line, width: 1.4),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'PIN',
          style: moveraFont(
            fontSize: size * 0.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: const Color(0xFF6B7280),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          pin.split('').join(' '),
          style: moveraFont(
            fontSize: size,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: const Color(0xFF111111),
          ),
        ),
      ],
    ),
  );
}
