import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// What the rider chose on the declined sheet.
enum DeclinedChoice { changeMethod, close }

/// Payment screens D-4a (picture D15-e1, owner video D15 v2): the card the
/// rider chose was declined (or its bank check failed). Title on the left,
/// the card-with-✕ on the right, the grey line naming the card, black
/// "Change payment method" and plain "Close". Shown over the dimmed map.
class DeclinedSheet extends StatelessWidget {
  const DeclinedSheet({super.key, required this.card, required this.onChoice});

  /// "Visa •••• 9890" (the method's own name for Apple / Google Pay).
  final String card;
  final ValueChanged<DeclinedChoice> onChoice;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Material(
      key: const ValueKey('declined-sheet'),
      color: Colors.white,
      borderRadius: RiderPlain.top,
      child: RiderSheetGround(
        radius: 26,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const RiderSheetLine(below: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.declinedTitle,
                            style: paymentText(
                              22,
                              weight: FontWeight.w600,
                              color: RiderLook.ink,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            l10n.declinedBody(card),
                            key: const ValueKey('declined-body'),
                            style: paymentText(
                              15,
                              color: RiderPlain.words,
                            ).copyWith(height: 1.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    const _DeclinedCardIcon(),
                  ],
                ),
                const SizedBox(height: 24),
                ButtonMinHeight(
                  height: 52,
                  child: FilledButton(
                    key: const ValueKey('declined-change'),
                    onPressed: () => onChoice(DeclinedChoice.changeMethod),
                    style: riderRoundButtonStyle(height: 52, fontSize: 16),
                    child: Text(
                      l10n.declinedChange,
                      style: paymentText(
                        16,
                        weight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  key: const ValueKey('declined-close'),
                  onPressed: () => onChoice(DeclinedChoice.close),
                  child: Text(
                    l10n.close,
                    style: paymentText(
                      15,
                      weight: FontWeight.w500,
                      color: RiderLook.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The blue card with a red ✕. It keeps the room of the old drawing, so the
/// words beside it break where they did.
class _DeclinedCardIcon extends StatelessWidget {
  const _DeclinedCardIcon();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 46,
    height: 36,
    child: OverflowBox(
      maxWidth: 52,
      maxHeight: 52,
      child: RiderPlainDrawing.cardDeclined.picture(52),
    ),
  );
}
