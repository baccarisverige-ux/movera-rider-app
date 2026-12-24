import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment screens D-2 (pictures 1a / 1i): "Paying as Personal / Business"
/// with "Switch" and, small and grey under it, the other profile. Business
/// shows a briefcase. Rider look 2026-12-24: the first row of the card with
/// Movera balance.
class PayingAsCard extends StatelessWidget {
  const PayingAsCard({
    super.key,
    required this.business,
    required this.onSwitch,
  });

  final bool business;
  final VoidCallback onSwitch;

  /// Large text (job C3): from this text scale "Switch" sits under
  /// "Paying as" (as the app's other large-text layouts, 1.6).
  static const _stackedFrom = 1.6;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = business ? l10n.profileBusiness : l10n.profilePersonal;
    final other = business ? l10n.profilePersonal : l10n.profileBusiness;
    // Large text (job C3): from text 1.6 (the app's large text) "Switch"
    // goes under "Paying as" and the profile's name may wrap, so nothing
    // overflows. Below, one row as before.
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= _stackedFrom;
    final icon = RiderStickerIcon(
      business ? RiderSticker.business : RiderSticker.person,
      size: 30,
    );
    const gap = SizedBox(width: 11.25);
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.payingAs, style: RiderRow.subtitleStyle),
        Text(
          current,
          maxLines: stacked ? null : 1,
          overflow: stacked ? null : TextOverflow.ellipsis,
          style: RiderRow.titleStyle,
        ),
      ],
    );
    final switchButton = Semantics(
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
                textAlign: TextAlign.end,
                style: RiderRow.titleStyle.copyWith(
                  color: const Color(0xFF1B65C5),
                  fontWeight: FontWeight.w600,
                  fontSize: 44 / 3,
                ),
              ),
              Text(
                other,
                textAlign: TextAlign.end,
                style: RiderRow.subtitleStyle,
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      child: Container(
        key: ValueKey(business ? 'paying-as-business' : 'paying-as-personal'),
        padding: const EdgeInsetsDirectional.only(start: 11.375, end: 40 / 3),
        constraints: const BoxConstraints(minHeight: 54),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      icon,
                      gap,
                      Expanded(child: texts),
                    ],
                  ),
                  Align(alignment: Alignment.centerRight, child: switchButton),
                ],
              )
            : Row(
                children: [
                  icon,
                  gap,
                  Expanded(child: texts),
                  const SizedBox(width: 8),
                  // Half the room each, so a long word wraps in its own half.
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: switchButton,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
