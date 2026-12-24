import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/accessibility/a11y.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';

/// Job 22, second screen: "Only top-rated drivers", as in the owner's
/// approved picture (2026-12-22).
///
/// Opened by `TopRatedRow` under the last car of Choose a ride. The texts are
/// the owner's (2026-12-23: "You just keep the text, the image"); there is no
/// rating rule behind them (his decision 152). The look is the rider look's
/// (approved 2026-12-24, ov-airport.png).
class TopRatedDriversPage extends StatelessWidget {
  const TopRatedDriversPage({super.key});

  static const _ink = RiderLook.ink;

  /// Wider screens (tablet, web) keep the phone's column.
  static const _maxWidth = 480.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    void close() => Navigator.of(context).maybePop();
    return Scaffold(
      backgroundColor: Colors.white,
      body: RiderBlueTop(
        sky: const RiderSky(330),
        coverStatusBar: false,
        child: SafeArea(
          minimum: const EdgeInsets.only(bottom: 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: IconButton(
                        key: const ValueKey('top-rated-back'),
                        onPressed: close,
                        tooltip: l.back,
                        constraints: const BoxConstraints.tightFor(
                          width: A11y.minTap,
                          height: A11y.minTap,
                        ),
                        icon: const CustomPaint(
                          size: Size(10.4, 18.3),
                          painter: _BackArrowPainter(_ink),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _Picture(),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 30, 16, 0),
                            child: Semantics(
                              header: true,
                              child: Text(
                                l.topRatedTitle,
                                style: moveraFont(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 9, 16, 25),
                            child: Text(
                              l.topRatedIntro,
                              style: moveraFont(
                                fontSize: 14.75,
                                letterSpacing: 0,
                                height: 21 / 14.75,
                                color: RiderTripLook.muted,
                              ),
                            ),
                          ),
                          _box([
                            _row(
                              RiderSticker.shield.asset,
                              l.topRatedVerifiedTitle,
                              l.topRatedVerifiedBody,
                            ),
                            _row(
                              RiderSticker.phone.asset,
                              l.topRatedRatedTitle,
                              l.topRatedStarsBody,
                            ),
                            _row(
                              RiderTripDrawing.trophy.asset,
                              l.topRatedBestStayTitle,
                              l.topRatedBestStayBody,
                            ),
                            _row(
                              RiderTripDrawing.headset.asset,
                              l.topRatedSupportTitle,
                              l.topRatedSupportBody,
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                    child: FilledButton(
                      key: const ValueKey('top-rated-got-it'),
                      onPressed: close,
                      style: FilledButton.styleFrom(
                        backgroundColor: RiderLook.ink,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(51),
                        shape: const StadiumBorder(),
                        textStyle: moveraFont(
                          fontSize: 16.5,
                          letterSpacing: 0,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(l.gotIt, textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _box(List<Widget> rows) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16),
    padding: const EdgeInsets.all(1),
    decoration: BoxDecoration(
      color: RiderLook.card,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0)
            const Divider(
              height: 1,
              thickness: 1,
              indent: 16,
              endIndent: 16,
              color: RiderLook.cardLine,
            ),
          row,
        ],
      ],
    ),
  );

  Widget _row(String drawing, String title, String body) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14.5, 8, 14.5),
    child: Row(
      children: [
        RiderDrawingSpot(drawing, box: const Size.square(50), size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: moveraFont(
                    fontSize: 15,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: moveraFont(
                    fontSize: 12,
                    letterSpacing: 0,
                    height: 1.4,
                    color: RiderTripLook.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// The blue Movera car with a star, in the place (and the height) of the
/// photo of before.
class _Picture extends StatelessWidget {
  const _Picture();

  static const _size = Size(390, 205);
  static const _car = Rect.fromLTWH(90, 11, 210, 180);
  static const _star = Rect.fromLTWH(271, 0, 78, 78);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = math.min(box.maxWidth / _size.width, 1.0);
      final left = (box.maxWidth - _size.width * scale) / 2;
      Widget drawing(Rect at, RiderSticker sticker) => Positioned(
        left: left + at.left * scale,
        top: at.top * scale,
        width: at.width * scale,
        height: at.height * scale,
        child: SvgPicture.asset(sticker.asset, excludeFromSemantics: true),
      );
      return SizedBox(
        height: _size.height * scale,
        child: Stack(
          children: [
            drawing(_car, RiderSticker.car),
            drawing(_star, RiderSticker.star),
          ],
        ),
      );
    },
  );
}

class _BackArrowPainter extends CustomPainter {
  const _BackArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 2.1;
    const inset = stroke / 2;
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset, inset)
        ..lineTo(inset, size.height / 2)
        ..lineTo(size.width - inset, size.height - inset),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BackArrowPainter old) => old.color != color;
}
