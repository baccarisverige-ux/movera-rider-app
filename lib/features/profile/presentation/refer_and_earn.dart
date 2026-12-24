import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';

class ReferAndEarn extends StatelessWidget {
  const ReferAndEarn({super.key});

  @override
  Widget build(BuildContext context) {
    return RiderFixedTopPage(
      title: context.l10n.referEarn,
      backLabel: context.l10n.back,
      onBack: () => Navigator.pop(context),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          top: RiderFixedTopPage.over(context) + 24,
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: screenHorizPadding),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: ResSize.w * 24,
              vertical: ResSize.h * 32,
            ),
            decoration: BoxDecoration(
              color: RiderLook.card,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                Container(
                  width: ResSize.w * 64,
                  height: ResSize.w * 64,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: RiderDrawingSpot(
                    RiderTripDrawing.gift.asset,
                    box: Size.square(ResSize.w * 64),
                    size: ResSize.w * 42,
                  ),
                ),
                20.height,
                TextWidget(
                  textAlign: TextAlign.center,
                  text: context.l10n.referNotYet,
                  color: RiderLook.ink,
                  fontSize: 18,
                  fontWeight: fwSemiBold,
                ),
                8.height,
                TextWidget(
                  textAlign: TextAlign.center,
                  text: context.l10n.referNotYetBody,
                  color: RiderTripLook.muted,
                  fontSize: 13,
                  fontWeight: fwNormal,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
