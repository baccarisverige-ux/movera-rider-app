import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_layout.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The "Plan ahead. Ride on time." schedule-a-ride promo card.
class AdvanceBookingCard extends StatelessWidget {
  const AdvanceBookingCard({super.key, required this.onOpenSchedule});

  final VoidCallback onOpenSchedule;

  /// The dark blue of the car in the picture above it, only on this button
  /// (owner 2026-12-27).
  static const Color buttonFill = Color(0xFF324758);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpenSchedule,
      borderRadius: BorderRadius.circular(RiderLook.cardRadius),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          ResSize.w * 12,
          ResSize.h * 12,
          ResSize.w * 12,
          ResSize.h * 12,
        ),
        decoration: BoxDecoration(
          color: RiderLook.clearCard,
          borderRadius: BorderRadius.circular(RiderLook.cardRadius),
          // Layout only (transparent): the line is drawn on top.
          border: Border.all(color: Colors.transparent, width: 0.8),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(RiderLook.cardRadius),
          border: RiderLook.clearLine,
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(RiderLook.cardRadius),
              child: SizedBox(
                width: double.infinity,
                // v3e step 4: fitted to the full page (66 down to 58).
                height: HomeSheetFit.pictureOf(context),
                child: Image.asset(
                  excludeFromSemantics: true,
                  'assets/images/advance_booking_driver.webp',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.2),
                  filterQuality: FilterQuality.high,
                  // The picture's white ground takes the card's grey.
                  color: RiderLook.clearCard,
                  colorBlendMode: BlendMode.multiply,
                  cacheWidth: 800,
                ),
              ),
            ),
            8.height,
            TextWidget(
              text: context.l10n.advancePlanAhead,
              color: RiderLook.ink,
              fontSize: 15.5,
              fontWeight: fwBold,
            ),
            4.height,
            Padding(
              padding: EdgeInsets.symmetric(horizontal: ResSize.w * 8),
              child: TextWidget(
                text: context.l10n.advanceBody,
                color: RiderLook.muted,
                fontSize: 11,
                fontWeight: fwNormal,
                textAlign: TextAlign.center,
              ),
            ),
            8.height,
            Container(
              height: ResSize.h * 38,
              width: double.infinity,
              decoration: BoxDecoration(
                color: buttonFill,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: TextWidget(
                text: context.l10n.scheduleARide,
                color: AppColor.white,
                fontSize: 12.5,
                fontWeight: fwSemiBold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
