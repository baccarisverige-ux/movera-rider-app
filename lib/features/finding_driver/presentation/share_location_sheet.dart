import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// Owner 2026-11-23 (L3, window version B): the compact "Dela din plats"
/// sheet opened from the grey rider marker. Resolves true on "Dela plats".
Future<bool> showShareLocationSheet(BuildContext context) async =>
    await askShareLocation(context) ?? false;

/// The same sheet with the rider's own answer: true or false from a button,
/// null when it was closed without one. [always]: the once-only question of
/// the owner (2026-12-24), whose words say it is for every ride.
/// [mustAnswer]: only its buttons close it, so it always gets an answer. [onRoute]
/// gets the sheet's route, so the ride page can close exactly this sheet.
Future<bool?> askShareLocation(
  BuildContext context, {
  bool always = false,
  bool mustAnswer = false,
  ValueChanged<Route<Object?>>? onRoute,
}) => MoveraSheet.show<bool>(
  context: context,
  swipeDismissible: !mustAnswer,
  barrierDismissible: !mustAnswer,
  builder: (sheet) {
    final route = ModalRoute.of(sheet);
    if (route != null) onRoute?.call(route);
    return PopScope(
      canPop: !mustAnswer,
      child: RiderSheetGround(
        child: MoveraSheet(
          color: Colors.transparent,
          child: ShareLocationSheet(always: always),
        ),
      ),
    );
  },
);

class ShareLocationSheet extends StatelessWidget {
  const ShareLocationSheet({super.key, this.always = false});

  /// The words for every ride.
  final bool always;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      top: false,
      child: Padding(
        key: const ValueKey('share-location-sheet'),
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SharePinIllustration(),
            const SizedBox(height: 6),
            Text(
              l10n.fdShareTitle,
              textAlign: TextAlign.center,
              style: moveraFont(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: RiderLook.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              always ? l10n.liveShareAskBody : l10n.fdShareBody,
              textAlign: TextAlign.center,
              style: moveraFont(fontSize: 14, color: RiderPlain.words),
            ),
            const SizedBox(height: 18),
            ButtonMinHeight(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                key: const ValueKey('share-location-yes'),
                style: FilledButton.styleFrom(
                  backgroundColor: RiderLook.ink,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  textStyle: moveraFont(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.fdShareButton),
              ),
            ),
            TextButton(
              key: const ValueKey('share-location-no'),
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(
                foregroundColor: RiderPlain.words,
                minimumSize: const Size(120, 44),
              ),
              child: Text(l10n.notNow, style: moveraFont(fontSize: 15)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The approved red pin; it bobs 4 px every 1.6 s. Reduce motion: still.
class SharePinIllustration extends StatefulWidget {
  const SharePinIllustration({super.key});

  @override
  State<SharePinIllustration> createState() => _SharePinIllustrationState();
}

class _SharePinIllustrationState extends State<SharePinIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _bob
        ..stop()
        ..value = 0;
    } else if (!_bob.isAnimating) {
      _bob.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('share-location-pin'),
      width: 84,
      height: 72,
      child: AnimatedBuilder(
        animation: _bob,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_bob.value);
          return Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                top: 4 * t,
                child: const RiderStickerIcon(RiderSticker.pin, size: 68),
              ),
            ],
          );
        },
      ),
    );
  }
}
