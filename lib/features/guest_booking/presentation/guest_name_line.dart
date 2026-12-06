import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Guest booking R6 (owner 2026-12-06): the ride screens keep their design;
/// a ride booked for a guest only adds "Ali Omar · Guest". Not editable.
/// A ride for the account holder shows nothing.
class GuestNameLine extends StatelessWidget {
  const GuestNameLine({
    super.key,
    required this.tripId,
    this.padding = EdgeInsets.zero,
    this.style,
  });

  final String? tripId;
  final EdgeInsets padding;
  final TextStyle? style;

  static const Color _muted = Color(0xFF5C656C);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: GuestNames.instance,
    builder: (context, _) {
      final name = GuestNames.instance.of(tripId?.trim());
      if (name == null) return const SizedBox.shrink();
      return Padding(
        key: const ValueKey('guest-name-line'),
        padding: padding,
        child: Text(
          '$name · ${context.l10n.guestTag}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              style ??
              GoogleFonts.poppins(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: _muted,
              ),
        ),
      );
    },
  );
}
