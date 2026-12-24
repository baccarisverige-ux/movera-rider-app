import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';

/// "Learn how it works" on the Rides page (approved picture ov-last.png).
/// True when the rider chose "Schedule a ride".
Future<bool?> showScheduledRidesSheet(BuildContext context) =>
    MoveraSheet.show<bool>(
      context: context,
      builder: (context) => RiderSheetBody(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: RiderLook.handle,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                context.l10n.scheduledRides,
                style: RiderTripLook.text(20, weight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                context.l10n.historyHowBody,
                style: RiderTripLook.text(
                  14,
                  color: RiderTripLook.muted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              ButtonMinHeight(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: RiderLook.ink,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    context.l10n.scheduleARide,
                    style: RiderTripLook.text(
                      16,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
