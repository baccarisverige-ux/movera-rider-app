import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The info sheet of the Rides page (owner 2026-12-27,
/// APPROVED-rides-info.png): a straight top edge and only its words. True
/// when the rider chose "Contact support".
Future<bool?> showScheduledRidesSheet(BuildContext context) =>
    MoveraSheet.show<bool>(
      context: context,
      flat: true,
      flatRaised: false,
      barrierColor: const Color(0x6114161C),
      builder: (context) => const _RidesInfo(),
    );

class _RidesInfo extends StatelessWidget {
  const _RidesInfo();

  /// Between the lines of the words, taken by the link's tap area too.
  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final help = moveraFont(
      fontSize: 15,
      height: 22 / 15,
      letterSpacing: 0,
      color: RiderLook.heading,
    );
    return SizedBox(
      width: double.infinity,
      // The largest text on a small phone: the words scroll.
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          34 / 3,
          18,
          10 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: RiderLook.handle,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              l10n.ridesInfoText,
              style: moveraFont(
                fontSize: 16.6,
                height: 24.5 / 16.6,
                letterSpacing: -.1,
                fontWeight: FontWeight.w500,
                color: RiderLook.ink,
              ),
            ),
            Wrap(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: _gap),
                  child: Text('${l10n.ridesInfoHelp} ', style: help),
                ),
                Semantics(
                  button: true,
                  child: GestureDetector(
                    key: const ValueKey('rides-info-support'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.pop(context, true),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.only(top: _gap),
                        child: Text(
                          l10n.startContactSupport,
                          style: help.copyWith(
                            fontWeight: FontWeight.w500,
                            color: RiderLook.blueText,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
