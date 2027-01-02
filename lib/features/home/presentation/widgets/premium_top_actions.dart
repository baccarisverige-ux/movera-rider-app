import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/shared/accessibility/a11y.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Home's top-right capsule: the menu at the left, the places button with the
/// red pin and a small down arrow in a light grey chip at the right.
/// Owner, "New rider design": 46 points high, the pin in the red of "Later".
/// While the places pop-up is open ([placesOpen]) the arrow points up.
class PremiumTopActions extends StatelessWidget {
  const PremiumTopActions({
    super.key,
    required this.onMenuTap,
    required this.onPlacesTap,
    this.placesOpen = false,
  });

  /// Where Home places the capsule's top, in design px (ResSize.h).
  static const double topDesign = 50;

  /// The capsule's height.
  static const double visibleHeight = 46;

  /// How far the taps reach over and under the drawn capsule.
  static const double tapEdge = 1;

  /// Its width, for what stands beside it at the top.
  static const double visibleWidth = 99;
  static const Color ink = Color(0xFF111614);
  static const Color pinBlue = Color(0xFF1A73E8);

  /// The places chip's ground; a little darker while the pop-up is open.
  static const Color chip = Color(0xFFF3F4F6);
  static const Color chipOpen = Color(0xFFE9EBEE);

  final VoidCallback onMenuTap;
  final VoidCallback onPlacesTap;
  final bool placesOpen;

  @override
  Widget build(BuildContext context) {
    final capsule = ExcludeSemantics(
      child: Container(
        key: const ValueKey('home-top-capsule'),
        height: visibleHeight,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(visibleHeight / 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A1E2432),
              blurRadius: 14,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 42,
              height: visibleHeight,
              child: Center(
                child: HomeGlyphIcon(HomeGlyph.menu, size: 24 * .84),
              ),
            ),
            SizedBox(
              height: visibleHeight,
              child: Center(child: _PlacesChip(open: placesOpen)),
            ),
          ],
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
        Padding(
          padding: const EdgeInsets.symmetric(vertical: tapEdge),
          child: capsule,
        ),
        // The taps: 48 or more each way, a little past the drawing.
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: A11y.minTap,
                child: _Tap(key: const ValueKey('home-menu'), onTap: onMenuTap),
              ),
              Expanded(
                child: _Tap(
                  key: const ValueKey('home-places'),
                  onTap: onPlacesTap,
                ),
              ),
            ],
          ),
        ),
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
  const _Tap({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        borderRadius: BorderRadius.circular(22),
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
      height: 38,
      padding: const EdgeInsets.fromLTRB(11, 0, 9, 0),
      decoration: BoxDecoration(
        color: open ? PremiumTopActions.chipOpen : PremiumTopActions.chip,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 21 * 16 / 26,
            height: 21,
            child: CustomPaint(painter: RedPinPainter()),
          ),
          const SizedBox(width: 3),
          RotatedBox(
            quarterTurns: open ? 2 : 0,
            child: HomeGlyphIcon(
              HomeGlyph.arrowDown,
              key: ValueKey(open ? 'home-places-up' : 'home-places-down'),
              size: 14,
            ),
          ),
        ],
      ),
    );
  }
}

/// The round pin in the red of "Later", with its needle (a drawing of
/// 14.77 x 24).
class RedPinPainter extends CustomPainter {
  const RedPinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.height / 24;
    canvas
      ..translate((size.width - 14.77 * k) / 2, 0)
      ..scale(k)
      ..drawLine(
        const Offset(7.385, 13),
        const Offset(7.385, 23),
        Paint()
          ..color = const Color(0xFF5A6B75)
          ..strokeWidth = 1.7
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(
        const Offset(7.385, 7.2),
        6.6,
        Paint()
          ..shader = ui.Gradient.radial(
            const Offset(5.54, 4.56),
            9.9,
            const [Color(0xFFF4704A), Color(0xFFF06640), Color(0xFFEC5C37)],
            const [0, .45, 1],
          ),
      )
      ..translate(5.185, 4.8)
      ..rotate(-35 * math.pi / 180)
      ..drawOval(
        const Rect.fromLTRB(-1.9, -1.3, 1.9, 1.3),
        Paint()..color = const Color(0x8CFFFFFF),
      );
  }

  @override
  bool shouldRepaint(RedPinPainter oldDelegate) => false;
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
