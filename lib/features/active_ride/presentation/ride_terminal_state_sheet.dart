import 'package:flutter/material.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/booking/presentation/search_again_debt.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';

/// A backend-owned terminal ride state rendered as an explicit Rider surface.
///
/// This sheet does not create or infer a terminal outcome. It only explains a
/// [RideStatus] that has already arrived from the ride controller/transport.
Future<void> showRideTerminalStateSheet(
  BuildContext context, {
  required RideStatus status,
}) async {
  final spec = RideTerminalStateSpec.fromStatus(status);
  await MoveraSheet.show<void>(
    context: context,
    swipeDismissible: false,
    barrierDismissible: false,
    builder: (sheetContext) => RideTerminalStateSheet(
      status: status,
      spec: spec,
      onAcknowledge: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// Whether [status] ends a trip the rider can simply ask for again: the
/// driver marked a no-show, or ended the trip (owner, 2026-10-26: "only add
/// Search again" to these end sheets).
bool canSearchAgainAfter(RideStatus status) =>
    status == RideStatus.noShow || status == RideStatus.endedByDriver;

/// The end sheet of [status] with "Search again" first and "Back to Home"
/// second. True when the rider chose to search again. A blocked rider only
/// gets "Back to Home", also when the block comes while the sheet is open:
/// the server refuses the booking (L-BLOCKED-SEARCH-AGAIN).
Future<bool> showRideEndedSearchAgainSheet(
  BuildContext context, {
  required RideStatus status,
  String? feeLine,
  SearchAgainDebt? debt,
}) async {
  final base = RideTerminalStateSpec.fromStatus(status);
  final again = await MoveraSheet.show<bool>(
    context: context,
    swipeDismissible: false,
    barrierDismissible: false,
    builder: (sheetContext) => ValueListenableBuilder<RiderModeration>(
      valueListenable: RiderModeration.current,
      builder: (context, _, _) {
        final blocked = RiderModeration.noRideChanges;
        return RideTerminalStateSheet(
          status: status,
          spec: RideTerminalStateSpec(
            eyebrow: base.eyebrow,
            title: base.title,
            // v0.18.7 (Q6): the fee amount and kind from the projection
            // ("No-show fee 65 kr" / "No fee"), never "a fee may apply".
            message: feeLine == null
                ? base.message
                : '${base.message} $feeLine',
            reassurance: base.reassurance,
            primaryLabel: blocked
                ? base.primaryLabel
                : context.l10n.searchAgain,
            drawing: base.drawing,
          ),
          onAcknowledge: () => Navigator.of(sheetContext).pop(!blocked),
          secondaryLabel: blocked ? null : context.l10n.backToHome,
          onSecondary: () => Navigator.of(sheetContext).pop(false),
          debt: blocked ? null : debt,
        );
      },
    ),
  );
  return again ?? false;
}

/// What the rider chose on the "No driver found" sheet (RIDE-19).
enum NoDriverChoice { tryAgain, changeRoute }

/// "No driver found" after the server ended the search: request the same
/// ride again, or go back to "Where to?" for another route. [message]
/// replaces the body, e.g. to say the last try could not be confirmed.
/// A blocked rider only gets "Back to Home" (L-BLOCKED-SEARCH-AGAIN).
Future<NoDriverChoice> showNoDriverFoundSheet(
  BuildContext context, {
  String? message,
  SearchAgainDebt? debt,
}) async {
  final retry = RideTerminalStateSpec.noDriverRetry;
  var chosen = false;
  void choose(BuildContext sheetContext, NoDriverChoice choice) {
    if (chosen) return;
    chosen = true;
    Navigator.of(sheetContext).pop(choice);
  }

  final choice = await MoveraSheet.show<NoDriverChoice>(
    context: context,
    swipeDismissible: false,
    barrierDismissible: false,
    builder: (sheetContext) => ValueListenableBuilder<RiderModeration>(
      valueListenable: RiderModeration.current,
      builder: (context, _, _) {
        final blocked = RiderModeration.noRideChanges;
        // The words of the sheet without a retry never say "Search again".
        final words = blocked
            ? RideTerminalStateSpec.fromStatus(RideStatus.noDriverFound)
            : retry;
        return RideTerminalStateSheet(
          status: RideStatus.noDriverFound,
          spec: RideTerminalStateSpec(
            eyebrow: retry.eyebrow,
            title: retry.title,
            message: message ?? words.message,
            reassurance: words.reassurance,
            primaryLabel: words.primaryLabel,
            drawing: retry.drawing,
          ),
          // One choice per sheet: a double tap never pops the screen under it.
          onAcknowledge: () => choose(
            sheetContext,
            blocked ? NoDriverChoice.changeRoute : NoDriverChoice.tryAgain,
          ),
          secondaryLabel: blocked ? null : context.l10n.backToHome,
          onSecondary: () => choose(sheetContext, NoDriverChoice.changeRoute),
          debt: blocked ? null : debt,
        );
      },
    ),
  );
  return choice ?? NoDriverChoice.changeRoute;
}

class RideTerminalStateSheet extends StatelessWidget {
  const RideTerminalStateSheet({
    super.key,
    required this.status,
    required this.spec,
    required this.onAcknowledge,
    this.secondaryLabel,
    this.onSecondary,
    this.debt,
  });

  final RideStatus status;
  final RideTerminalStateSpec spec;
  final VoidCallback onAcknowledge;

  /// Optional second action under the primary button.
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// "Search again": what the new ride takes of what the rider owes, above
  /// the button.
  final SearchAgainDebt? debt;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return RiderSheetBody(
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + bottomInset),
          child: Column(
            key: ValueKey<String>('ride-terminal-state-${status.name}'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: RiderLook.card,
                      shape: BoxShape.circle,
                    ),
                    child: RiderDrawingSpot(
                      spec.drawing,
                      box: const Size.square(48),
                      size: 36,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.eyebrow,
                            style: RiderTripLook.text(
                              12,
                              weight: FontWeight.w600,
                              color: RiderTripLook.muted,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            spec.title,
                            style: RiderTripLook.text(
                              21,
                              height: 1.2,
                              weight: FontWeight.w700,
                              color: RiderLook.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                spec.message,
                style: RiderTripLook.text(
                  14,
                  height: 1.55,
                  weight: FontWeight.w400,
                  color: RiderTripLook.muted,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: RiderLook.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    RiderDrawingSpot(
                      RiderSticker.shield.asset,
                      box: const Size.square(18),
                      size: 28,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        spec.reassurance,
                        style: RiderTripLook.text(
                          12.5,
                          height: 1.4,
                          weight: FontWeight.w500,
                          color: RiderTripLook.cardWords,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (debt case final debt?) SearchAgainDebtLines(debt),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey<String>('ride-terminal-acknowledge'),
                  onPressed: onAcknowledge,
                  style: FilledButton.styleFrom(
                    elevation: 0,
                    backgroundColor: RiderLook.ink,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(54),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    spec.primaryLabel,
                    style: RiderTripLook.text(
                      15,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (secondaryLabel != null && onSecondary != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    key: const ValueKey<String>('ride-terminal-secondary'),
                    onPressed: onSecondary,
                    style: TextButton.styleFrom(
                      foregroundColor: RiderLook.blueText,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: Text(
                      secondaryLabel!,
                      style: RiderTripLook.text(
                        15,
                        weight: FontWeight.w600,
                        color: RiderLook.blueText,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class RideTerminalStateSpec {
  const RideTerminalStateSpec({
    required this.eyebrow,
    required this.title,
    required this.message,
    required this.reassurance,
    required this.primaryLabel,
    required this.drawing,
  });

  final String eyebrow;
  final String title;
  final String message;
  final String reassurance;
  final String primaryLabel;

  /// The drawing in the light blue round.
  final String drawing;

  /// RIDE-19: "No driver found" when the same request can be sent again.
  static RideTerminalStateSpec get noDriverRetry => RideTerminalStateSpec(
    eyebrow: L10n.current.termRequestEnded,
    title: L10n.current.termNoDriverFound,
    message: L10n.current.termNoDriverFoundBody,
    reassurance: L10n.current.termNoDriverFoundNote,
    // D4 (owner, 2026-10-27): an expired search is never raised; the same
    // request is sent again instead.
    primaryLabel: L10n.current.searchAgain,
    drawing: RiderSticker.car.asset,
  );

  factory RideTerminalStateSpec.fromStatus(RideStatus status) {
    return switch (status) {
      RideStatus.noDriverFound => RideTerminalStateSpec(
        eyebrow: L10n.current.termRequestEnded,
        title: L10n.current.termNoDriverAvailable,
        message: L10n.current.termNoDriverAvailableBody,
        reassurance: L10n.current.termNoDriverAvailableNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderSticker.car.asset,
      ),
      RideStatus.bookingExpired => RideTerminalStateSpec(
        eyebrow: L10n.current.termRequestExpired,
        title: L10n.current.termBookingExpired,
        message: L10n.current.termBookingExpiredBody,
        reassurance: L10n.current.termBookingExpiredNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderSticker.clock.asset,
      ),
      RideStatus.paymentFailed => RideTerminalStateSpec(
        eyebrow: L10n.current.termPaymentEyebrow,
        title: L10n.current.termPaymentTitle,
        message: L10n.current.termPaymentBody,
        reassurance: L10n.current.termPaymentNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderTripDrawing.paymentFailed.asset,
      ),
      RideStatus.cancelledByDriver => RideTerminalStateSpec(
        eyebrow: L10n.current.termDriverUpdate,
        title: L10n.current.driverCancelled,
        message: L10n.current.termDriverCancelledBody,
        reassurance: L10n.current.termDriverCancelledNote,
        primaryLabel: L10n.current.continueLabel,
        drawing: RiderTripDrawing.driverCancelled.asset,
      ),
      // Contract v0.3.0: each terminal cause has its own copy.
      RideStatus.cancelledByAdmin => RideTerminalStateSpec(
        eyebrow: L10n.current.termRideCancelled,
        title: L10n.current.cancelledByMovera,
        message: L10n.current.termAdminBody,
        reassurance: L10n.current.termAdminNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderTripDrawing.headset.asset,
      ),
      RideStatus.noShow => RideTerminalStateSpec(
        eyebrow: L10n.current.termRideEnded,
        title: L10n.current.termNoShowTitle,
        message: L10n.current.termNoShowBody,
        reassurance: L10n.current.termNoShowNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderSticker.person.asset,
      ),
      RideStatus.tripFailed => RideTerminalStateSpec(
        eyebrow: L10n.current.termFailedEyebrow,
        title: L10n.current.termFailedTitle,
        message: L10n.current.termFailedBody,
        reassurance: L10n.current.termFailedNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderTripDrawing.warning.asset,
      ),
      RideStatus.endedByDriver => RideTerminalStateSpec(
        eyebrow: L10n.current.termRideEnded,
        title: L10n.current.termEndedByDriverTitle,
        message: L10n.current.termEndedByDriverBody,
        reassurance: L10n.current.termEndedByDriverNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderTripDrawing.driverCancelled.asset,
      ),
      // cancelledBySystem. The rider's own cancel and a finished trip never
      // come here (decision 245); each has its own end.
      _ => RideTerminalStateSpec(
        eyebrow: L10n.current.termRideEnded,
        title: L10n.current.termSystemTitle,
        message: L10n.current.termSystemBody,
        reassurance: L10n.current.termSystemNote,
        primaryLabel: L10n.current.backToHome,
        drawing: RiderSticker.info.asset,
      ),
    };
  }
}
