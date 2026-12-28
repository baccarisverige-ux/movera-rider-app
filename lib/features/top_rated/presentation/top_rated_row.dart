import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/top_rated/presentation/top_rated_drivers_page.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Job 22 (owner 2026-12-22, job-22-approved-white-line.png; the small arrow
/// 2026-12-23, job-22-small-arrow.png): the white row under the last car of
/// Choose a ride. One very thin line, only over it, from side to side
/// ([bleed] is the list's own side space). The whole row opens the page.
class TopRatedRow extends StatelessWidget {
  const TopRatedRow({super.key, required this.bleed});

  final double bleed;

  static const _line = RiderLook.line;
  static const _grey = RiderLook.muted;
  static const _arrow = Color(0xFF96969A);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Semantics(
          button: true,
          child: Material(
            color: Colors.white,
            child: InkWell(
              key: const ValueKey('top-rated-row'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TopRatedDriversPage(),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(1, 14, 3.7, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.topRatedRowTitle,
                            key: const ValueKey('top-rated-row-title'),
                            style: moveraFont(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0,
                              height: 22 / 16.5,
                              color: RiderLook.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l.topRatedRowBody,
                            key: const ValueKey('top-rated-row-body'),
                            style: moveraFont(
                              fontSize: 14,
                              letterSpacing: 0,
                              height: 20 / 14,
                              color: _grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    const CustomPaint(
                      key: ValueKey('top-rated-row-arrow'),
                      size: Size(5, 9),
                      painter: _SmallArrow(_arrow),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          key: const ValueKey('top-rated-row-line'),
          left: -bleed,
          right: -bleed,
          top: 0,
          height: 1 / MediaQuery.devicePixelRatioOf(context),
          child: const ColoredBox(color: _line),
        ),
      ],
    );
  }
}

class _SmallArrow extends CustomPainter {
  const _SmallArrow(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 0.6;
    canvas.drawPath(
      Path()
        ..moveTo(inset, inset)
        ..lineTo(size.width - inset, size.height / 2)
        ..lineTo(inset, size.height - inset),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SmallArrow old) => old.color != color;
}
