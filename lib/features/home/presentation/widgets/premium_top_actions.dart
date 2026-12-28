import 'package:flutter/material.dart';
import 'package:movera_rider/shared/accessibility/a11y.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Home's top-right capsule (saved-places design step 1, owner 2026-11-18:
/// B11 "clear glass" at 85 %, menu left, places button P3 = a blue round
/// push-pin and a small down arrow in a grey chip; mock/B11-bluepin.png).
/// Step 8: the profile button is gone; the profile is under "Konto".
/// Owner 2026-12-24 (home-top-button.png): the same button, white, the places
/// chip with the drawn red pin, on light grey (2026-12-27).
/// While the places pop-up is open ([placesOpen]) the chip turns black and
/// the arrow points up (step 2, mock/step2-popup.png P2-3).
class PremiumTopActions extends StatelessWidget {
  const PremiumTopActions({
    super.key,
    required this.onMenuTap,
    required this.onPlacesTap,
    this.placesOpen = false,
  });

  /// The capsule is drawn at this scale (approved footprint on Home).
  static const double _scale = 0.82;

  /// Where Home places the capsule's top, in design px (ResSize.h).
  static const double topDesign = 50;

  /// The capsule's drawn height (56 laid out, scaled).
  static const double visibleHeight = 56 * _scale;
  static const Color ink = Color(0xFF111614);
  static const Color pinBlue = Color(0xFF1A73E8);

  /// The places chip's ground: the light grey of Home's boxes, no light blue
  /// (owner 2026-12-27); a little darker while the pop-up is open.
  static const Color chip = RiderLook.clearGround;
  static const Color chipOpen = Color(0xFFF0F1F3);

  final VoidCallback onMenuTap;
  final VoidCallback onPlacesTap;
  final bool placesOpen;

  @override
  Widget build(BuildContext context) {
    final capsule = Transform.scale(
      scale: _scale,
      alignment: Alignment.topRight,
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              // The same clean light as the bar, softer (owner 2026-12-27).
              const BoxShadow(
                color: Color(0x213C465F),
                blurRadius: 10.5 / _scale,
                offset: Offset(0, 6 / _scale),
              ),
              const BoxShadow(
                color: Color(0x143C465F),
                blurRadius: .5 / _scale,
                offset: Offset(0, 1 / _scale),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            // No BackdropFilter: the map under it is a platform view that a
            // blur cannot sample, and Home bans BackdropFilter over the map
            // (audit_fix_home_sheet_wash_test).
            child: Container(
              key: const ValueKey('home-top-capsule'),
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Tap(
                    key: const ValueKey('home-menu'),
                    onTap: onMenuTap,
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(
                        Icons.menu_rounded,
                        size: 24,
                        color: RiderLook.ink,
                      ),
                    ),
                  ),
                  _Tap(
                    key: const ValueKey('home-places'),
                    onTap: onPlacesTap,
                    // 48 x 48 or more to tap; the chip drawn is 44 high.
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 48),
                        child: _PlacesChip(open: placesOpen),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: 0,
          right: 0,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _target(context.l10n.menu, onMenuTap),
              _target(context.l10n.menuSavedPlaces, onPlacesTap),
            ],
          ),
        ),
        capsule,
      ],
    );
  }

  Widget _target(String label, VoidCallback onTap) {
    return MoveraHitArea(
      label: label,
      onTap: onTap,
      minWidth: A11y.minTap,
      minHeight: A11y.minTap,
      child: const SizedBox.shrink(),
    );
  }
}

class _Tap extends StatelessWidget {
  const _Tap({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(22),
        child: child,
      ),
    );
  }
}

/// Light grey chip, red pin, small arrow; a little darker with the arrow
/// up while the pop-up is open.
class _PlacesChip extends StatelessWidget {
  const _PlacesChip({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 44,
      padding: const EdgeInsets.fromLTRB(10, 0, 3.5, 0),
      decoration: BoxDecoration(
        color: open ? PremiumTopActions.chipOpen : PremiumTopActions.chip,
        borderRadius: BorderRadius.circular(22),
        // Layout only: the chip has no line, its size is as before.
        border: Border.all(color: Colors.transparent),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 20,
            child: RiderStickerInRoom(RiderSticker.pin, room: 20, size: 31),
          ),
          const SizedBox(width: 3.5),
          Icon(
            open
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            key: ValueKey(open ? 'home-places-up' : 'home-places-down'),
            size: 17,
            color: RiderLook.ink,
          ),
        ],
      ),
    );
  }
}

/// The round blue push-pin (#1A73E8, lit from the top left) with its needle.
class PushPinPainter extends CustomPainter {
  const PushPinPainter({this.color = PremiumTopActions.pinBlue, this.needle});

  final Color color;
  final Color? needle;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / 24;
    final cx = size.width / 2;
    canvas.drawLine(
      Offset(cx, 13 * s),
      Offset(cx, 23 * s),
      Paint()
        ..color = needle ?? const Color(0xFF5A6B75)
        ..strokeWidth = 1.7 * s
        ..strokeCap = StrokeCap.round,
    );
    final head = Offset(cx, 7.2 * s);
    final r = 6.6 * s;
    canvas.drawCircle(
      head,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.28, -0.40),
          radius: 0.75,
          colors: [
            Color.lerp(color, Colors.white, 0.5)!,
            color,
            Color.lerp(color, Colors.black, 0.3)!,
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: head, radius: r)),
    );
    canvas.save();
    canvas.translate(head.dx - 2.2 * s, head.dy - 2.4 * s);
    canvas.rotate(-0.61);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 3.8 * s, height: 2.6 * s),
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(PushPinPainter old) =>
      old.color != color || old.needle != needle;
}
