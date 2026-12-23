import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// What the rider chose on the declined sheet.
enum DeclinedChoice { changeMethod, close }

/// Payment screens D-4a (picture D15-e1, owner video D15 v2): the card the
/// rider chose was declined (or its bank check failed). Title on the left,
/// the red card-with-✕ on the right, the grey line naming the card, black
/// "Change payment method" and plain "Close". Shown over the dimmed map.
class DeclinedSheet extends StatelessWidget {
  const DeclinedSheet({super.key, required this.card, required this.onChoice});

  /// "Visa •••• 9890" (the method's own name for Apple / Google Pay).
  final String card;
  final ValueChanged<DeclinedChoice> onChoice;

  static const Color _red = Color(0xFFE5484D);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Material(
      key: const ValueKey('declined-sheet'),
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E5EA),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.declinedTitle,
                          style: paymentText(22, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n.declinedBody(card),
                          key: const ValueKey('declined-body'),
                          style: paymentText(
                            15,
                            color: const Color(0xFF555555),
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
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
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
                  style: paymentText(15, weight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The red card with a ✕ of D15-e1 (drawn shapes, no brand).
class _DeclinedCardIcon extends StatelessWidget {
  const _DeclinedCardIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 46,
      height: 36,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 2,
            child: Container(
              width: 38,
              height: 26,
              decoration: BoxDecoration(
                color: const Color(0xFFFDE2E1),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: DeclinedSheet._red, width: 2),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 5),
                  Container(height: 5, color: DeclinedSheet._red),
                ],
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 18,
              height: 18,
              decoration: const BoxDecoration(
                color: DeclinedSheet._red,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 13,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
