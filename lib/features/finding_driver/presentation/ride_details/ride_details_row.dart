import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/payment_opening_ring.dart';

import 'ride_details_style.dart';

/// c4: one 48 px receipt row, grey label on the left, value on the right,
/// a "›" when the row opens something. A hairline above it.
class RideDetailsRow extends StatelessWidget {
  const RideDetailsRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
    this.leading,
    this.opening = false,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  /// An icon before the label (the kept "Move pickup" row).
  final Widget? leading;

  /// What the row opens is on its way: a small ring in the place of "›".
  final bool opening;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: RideDetailsStyle.rowHeight),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Text(
              label,
              style: value.isEmpty
                  ? RideDetailsStyle.value()
                  : RideDetailsStyle.labelText(),
            ),
          ),
          if (value.isNotEmpty)
            Expanded(
              flex: 2,
              child: Text(
                value,
                textAlign: TextAlign.end,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RideDetailsStyle.value(),
              ),
            ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            if (opening)
              const PaymentOpeningRing(
                key: ValueKey('ride-details-row-opening'),
                size: 20,
              )
            else
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: RideDetailsStyle.ink,
              ),
          ],
        ],
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RideDetailsStyle.hairline)),
      ),
      child: onTap == null
          ? row
          : InkWell(
              onTap: onTap,
              // Owner: no tap circles, the real look.
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.transparent,
              child: row,
            ),
    );
  }
}
