import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/presentation/safety_look.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_safety_picture.dart';

class SafetyTipsPage extends StatelessWidget {
  const SafetyTipsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tips = [
      (l10n.tipWellLitTitle, l10n.tipWellLitBody),
      (l10n.tipCheckCarTitle, l10n.tipCheckCarBody),
      (l10n.tipShareTitle, l10n.tipShareBody),
      (l10n.tipSitTitle, l10n.tipSitBody),
      (l10n.tip112Title, l10n.tip112Body),
    ];
    return SafetyLookScaffold(
      title: l10n.safetyTipsTitle,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          const Center(child: RiderSafetyArt(RiderSafetyPicture.lamp)),
          const SizedBox(height: 16),
          Text(
            l10n.safetyTipsSubtitle,
            textAlign: TextAlign.center,
            style: SafetyLook.text(15, color: SafetyLook.lead, height: 1.45),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: SafetyLook.card(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
            child: Column(
              children: [
                for (var i = 0; i < tips.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${i + 1}'.padLeft(2, '0'),
                          style: SafetyLook.text(
                            13,
                            color: RiderLook.blueText,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tips[i].$1,
                                style: SafetyLook.text(
                                  15.5,
                                  weight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tips[i].$2,
                                style: SafetyLook.text(
                                  13.5,
                                  color: SafetyLook.muted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i != tips.length - 1)
                    const Divider(height: 1, color: SafetyLook.line),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
