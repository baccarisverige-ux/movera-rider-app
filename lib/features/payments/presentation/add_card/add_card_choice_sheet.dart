import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_card_widgets.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

/// Payment screens D-3 (picture Cc): the "Add card" pop-up over Add Payment
/// Method: a title, an X and the one "International card" row. No Terms
/// line here. Answers true when the row is tapped.
class AddCardChoiceSheet extends StatelessWidget {
  const AddCardChoiceSheet({super.key});

  static Future<bool> show(BuildContext context) async {
    final picked = await MoveraSheet.show<bool>(
      context: context,
      flat: true,
      builder: (_) =>
          const MoveraSheet(showHandle: false, child: AddCardChoiceSheet()),
    );
    return picked ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Hugs its content (owner screenshot): no top safe-area gap, no handle,
    // 20 pt, the title row, the 56 pt row, bottom safe area only.
    return SafeArea(
      key: const ValueKey('add-card-choice-sheet'),
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.addCard,
                      style: paymentText(20, weight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('add-card-choice-close'),
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    icon: const Icon(Icons.close_rounded, color: addInk),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
            AddMethodRow(
              key: const ValueKey('add-card-international'),
              leading: const CardIconTile(),
              title: l10n.internationalCard,
              subtitle: l10n.internationalCardDetail,
              divider: false,
              minHeight: 56,
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
  }
}
