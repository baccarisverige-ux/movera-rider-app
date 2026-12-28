import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_look.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// v0.18.186 (contract.json#cancelScreens, mockup e): after a free cancel
/// while searching, "Resan är avbokad · Ingen avgift" ([fee]) with the route,
/// "Beställ igen" (true: book the same route again) and "Till startsidan".
Future<bool> showRideCancelledSheet(
  BuildContext context, {
  required String route,
  required String? fee,
}) async {
  final again = await MoveraSheet.show<bool>(
    context: context,
    builder: (_) => RideCancelledSheet(route: route, fee: fee),
  );
  return again == true;
}

class RideCancelledSheet extends StatelessWidget {
  const RideCancelledSheet({super.key, required this.route, required this.fee});

  final String route;

  /// What the cancel costs; null: not known, nothing is said.
  final String? fee;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final inset = MediaQuery.paddingOf(context).bottom;
    return RiderSheetGround(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                RiderSmallDrawing(
                  RiderPlainDrawing.done.asset,
                  size: 48,
                  room: 44,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.scCancelledTitle,
                        style: CancelLook.title().copyWith(
                          fontSize: 19,
                          color: RiderLook.ink,
                        ),
                      ),
                      if (fee case final fee?)
                        Text(
                          fee,
                          style: CancelLook.sub().copyWith(
                            color: RiderPlain.words,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(15.5),
              decoration: BoxDecoration(
                color: RiderLook.card,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                route,
                style: moveraFont(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: RiderPlain.strong,
                ),
              ),
            ),
            const SizedBox(height: 16),
            // L-BLOCKED-SEARCH-AGAIN: the server refuses a blocked rider.
            ValueListenableBuilder<RiderModeration>(
              valueListenable: RiderModeration.current,
              builder: (context, _, _) => RiderModeration.noRideChanges
                  ? const SizedBox.shrink()
                  : CancelMainButton(
                      key: const ValueKey('cancelled-book-again'),
                      label: l10n.scBookAgain,
                      icon: Icons.refresh_rounded,
                      onPressed: () => Navigator.pop(context, true),
                    ),
            ),
            const SizedBox(height: 4),
            CancelTextButton(
              key: const ValueKey('cancelled-home'),
              label: l10n.scToHome,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }
}
