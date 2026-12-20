import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-7 (owner picture 6f): the Movera credit tile ("M" /
/// "credit"), Movera's own mark, in the 30 × 30 size of every payment logo
/// (SPEC: all logos same size). The same look as the Payment screen's credit
/// row (movera_balance_section.dart, D-2), made public so there is one tile:
/// the Payment screen is to use this one too (integration item, P2b).
class MoveraCreditTile extends StatelessWidget {
  const MoveraCreditTile({super.key});

  static const double size = 30;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      key: const ValueKey('movera-credit-tile'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE3E5E8)),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(2),
      // A mark: it fits its tile at any text size.
      child: FittedBox(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('M', style: paymentText(12, weight: FontWeight.w600)),
            Text(
              context.l10n.moveraCreditTile,
              style: paymentText(5.5, weight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );
}
