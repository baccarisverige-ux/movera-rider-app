import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';

class ReferAndEarn extends StatelessWidget {
  const ReferAndEarn({super.key});

  @override
  Widget build(BuildContext context) {
    return RiderBlueTop(
      sky: RiderTripLook.sky,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SingleChildScrollView(
          child: Column(
            children: [
              55.height,
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: context.l10n.back,
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      size: ResSize.h * 20,
                      color: RiderLook.ink,
                    ),
                  ),
                  Expanded(
                    child: TextWidget(
                      text: context.l10n.referEarn,
                      textAlign: TextAlign.center,
                      color: RiderLook.ink,
                      fontSize: 18,
                      fontWeight: fwSemiBold,
                    ),
                  ),
                  const SizedBox(width: 48, height: 48),
                ],
              ),
              40.height,
              Padding(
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
            ],
          ),
        ),
      ),
    );
  }
}
