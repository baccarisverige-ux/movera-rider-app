import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-2 (pictures 1a / 1i): "Paying as Personal / Business"
/// with "Switch" and, small and grey under it, the other profile. Business
/// is light blue (#EAF2FF fill, #1D4ED8 text and outline).
class PayingAsCard extends StatelessWidget {
  const PayingAsCard({
    super.key,
    required this.business,
    required this.onSwitch,
  });

  final bool business;
  final VoidCallback onSwitch;

  static const Color businessFill = Color(0xFFEAF2FF);
  static const Color businessInk = Color(0xFF1D4ED8);
  static const Color _ink = Color(0xFF111111);
  static const Color _grey = Color(0xFF6E6E73);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ink = business ? businessInk : _ink;
    final current = business ? l10n.profileBusiness : l10n.profilePersonal;
    final other = business ? l10n.profilePersonal : l10n.profileBusiness;
    return Semantics(
      container: true,
      child: Container(
        key: ValueKey(business ? 'paying-as-business' : 'paying-as-personal'),
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 0),
        decoration: BoxDecoration(
          color: business ? businessFill : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ink, width: 1.4),
        ),
        constraints: const BoxConstraints(minHeight: 54),
        child: Row(
          children: [
            Icon(
              business ? Icons.business_center_rounded : Icons.person_rounded,
              size: 19,
              color: ink,
            ),
            const SizedBox(width: 11.5),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.payingAs, style: paymentText(11.5, color: _grey)),
                  Text(
                    current,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: paymentText(15, weight: FontWeight.w600, color: ink),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              child: InkWell(
                key: const ValueKey('paying-as-switch'),
                onTap: onSwitch,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        l10n.scUpgradeSwitch,
                        style: paymentText(
                          13,
                          weight: FontWeight.w600,
                          color: ink,
                        ).copyWith(decoration: TextDecoration.underline),
                      ),
                      Text(other, style: paymentText(10.5, color: _grey)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
