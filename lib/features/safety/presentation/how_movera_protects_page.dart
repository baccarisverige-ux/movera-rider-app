import 'package:flutter/material.dart';
import 'package:movera_rider/features/safety/presentation/safety_look.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_safety_picture.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_inside_page.dart';

class HowMoveraProtectsPage extends StatelessWidget {
  const HowMoveraProtectsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = [
      (l10n.safetyPinTitle, l10n.protectPinBody),
      (l10n.safetyContactsTitle, l10n.protectContactsBody),
      (l10n.protectSharingTitle, l10n.protectSharingBody),
      (l10n.rideCheckTitle, l10n.protectRideCheckBody),
      (l10n.protectMaskedTitle, l10n.protectMaskedBody),
    ];
    return SafetyLookScaffold(
      title: l10n.safetyProtectsTitle,
      children: [
        RiderLeadCard(
          picture: const RiderSafetyArt(RiderSafetyPicture.book),
          text: l10n.safetyProtectsSubtitle,
        ),
        const SizedBox(height: 6),
        Column(
          children: [
            for (final (i, item) in items.indexed)
              RiderTextPart(
                title: item.$1,
                body: item.$2,
                line: i != items.length - 1,
              ),
          ],
        ),
      ],
    );
  }
}
