import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';
import 'package:movera_rider/features/payments/presentation/add_card/add_card_widgets.dart';
import 'package:movera_rider/app/theme/app_font.dart';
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
      radius: RiderLook.sheetRadius,
      builder: (_) => const RiderSheetSky(child: AddCardChoiceSheet()),
    );
    return picked ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Hugs its content (owner screenshot), as tall as before: 14 + the 48 pt
    // title row + 6 + the 56 pt row, bottom safe area only.
    return SafeArea(
      key: const ValueKey('add-card-choice-sheet'),
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.addCard,
                      style: moveraFont(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.4,
                        color: RiderLook.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('add-card-choice-close'),
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    icon: Container(
                      width: 100 / 3,
                      height: 100 / 3,
                      decoration: const BoxDecoration(
                        color: RiderLook.softButton,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const RiderCloseMark(size: 18),
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: RiderLook.side),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(RiderLook.cardRadius),
                  boxShadow: const [
                    BoxShadow(
                      color: RiderLook.cardShadow,
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(RiderLook.cardRadius),
                    side: const BorderSide(color: RiderLook.cardFrame),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: AddMethodRow(
                    key: const ValueKey('add-card-international'),
                    leading: const CardIconTile(),
                    title: l10n.internationalCard,
                    subtitle: l10n.internationalCardDetail,
                    minHeight: 56,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
