import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_card_widgets.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

/// Payment screens D-3 (picture Aa): a saved card's sheet, opened only from
/// the "Your cards" rows of Add Payment Method (Fable f). The card, its
/// expiry, red "Remove card" and "Cancel". Answers true for Remove card.
class CardDetailSheet extends StatelessWidget {
  const CardDetailSheet({super.key, required this.card, this.clock});

  final SavedCard card;
  final DateTime Function()? clock;

  static Future<bool> show(
    BuildContext context, {
    required SavedCard card,
  }) async {
    final remove = await MoveraSheet.show<bool>(
      context: context,
      radius: RiderLook.sheetRadius,
      builder: (_) =>
          RiderSheetSky(handle: true, child: CardDetailSheet(card: card)),
    );
    return remove ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final expired = card.expiredAt((clock ?? DateTime.now)());
    return SafeArea(
      key: const ValueKey('card-detail-sheet'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                BrandMarkTile(card.brand),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.displayName,
                        style: paymentText(
                          19,
                          weight: FontWeight.w600,
                          color: addInk,
                        ),
                      ),
                      Text(
                        expired
                            ? l10n.cardExpiredUpdate
                            : l10n.cardExpires(card.expiryLabel),
                        style: paymentText(
                          15,
                          color: expired ? addRed : addGrey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Divider(height: 1, thickness: 1, color: addLine),
            _action(
              context,
              key: 'card-detail-remove',
              text: l10n.removeCard,
              color: addRed,
              answer: true,
            ),
            const Divider(height: 1, thickness: 1, color: addLine),
            _action(
              context,
              key: 'card-detail-cancel',
              text: l10n.cancel,
              color: addInk,
              answer: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _action(
    BuildContext context, {
    required String key,
    required String text,
    required Color color,
    required bool answer,
  }) => InkWell(
    key: ValueKey(key),
    onTap: () => Navigator.of(context).pop(answer),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(text, style: paymentText(17, color: color)),
    ),
  );
}

/// Payment screens D-3 (picture Ab): "Remove this card?" with the card's
/// name, Cancel and red Remove. Answers true for Remove.
class RemoveCardDialog extends StatelessWidget {
  const RemoveCardDialog({super.key, required this.card});

  final SavedCard card;

  static Future<bool> show(
    BuildContext context, {
    required SavedCard card,
  }) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (_) => RemoveCardDialog(card: card),
    );
    return remove ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Dialog(
      key: const ValueKey('remove-card-dialog'),
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RiderLook.sheetRadius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: Column(
              children: [
                Text(
                  l10n.removeThisCardQ,
                  textAlign: TextAlign.center,
                  style: paymentText(
                    18,
                    weight: FontWeight.w600,
                    color: addInk,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.cardWillBeRemoved(card.displayName),
                  textAlign: TextAlign.center,
                  style: paymentText(15, color: addGrey),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: addLine),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: TextButton(
                    key: const ValueKey('card-remove-cancel'),
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(l10n.cancel, style: paymentText(17)),
                  ),
                ),
                const VerticalDivider(width: 1, thickness: 1, color: addLine),
                Expanded(
                  child: TextButton(
                    key: const ValueKey('card-remove-confirm'),
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(
                      l10n.remove,
                      style: paymentText(
                        17,
                        weight: FontWeight.w600,
                        color: addRed,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
