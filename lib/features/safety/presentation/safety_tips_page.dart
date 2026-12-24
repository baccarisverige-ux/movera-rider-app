import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/presentation/safety_look.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_safety_picture.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';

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
      children: [
        RiderLeadCard(
          picture: const RiderSafetyArt(RiderSafetyPicture.lamp),
          text: l10n.safetyTipsSubtitle,
        ),
        const SizedBox(height: 6),
        Column(
          children: [
            for (final (i, tip) in tips.indexed)
              RiderTextPart(
                number: '${i + 1}'.padLeft(2, '0'),
                title: tip.$1,
                body: tip.$2,
                line: i != tips.length - 1,
              ),
          ],
        ),
      ],
    );
  }
}
