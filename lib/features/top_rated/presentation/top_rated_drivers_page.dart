import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/accessibility/a11y.dart';

/// Job 22, second screen: "Only top-rated drivers", as in the owner's
/// approved picture (2026-12-22).
///
/// NOT LINKED, on purpose. No other file in lib may name this page (checked
/// in test/architecture/guard_test.dart) and it has no route, because these
/// sentences are parked, not to be shown before the owner decides:
///  * `topRatedParkedIntro` ("Every Movera driver is checked, rated and held
///    to a high standard."): the same "checked" claim as the next one.
///  * `topRatedParkedVerifiedBody` ("ID, licence, background and car
///    checked."): there is no background check today.
///  * `topRatedParkedBestStayBody` ("Drivers below our standard are
///    removed."): no such rule exists today.
///  * `topRatedParkedStarsBody` ("Your 1-5 stars decide who drives with
///    Movera."): only true once that rule exists.
class TopRatedDriversPage extends StatelessWidget {
  const TopRatedDriversPage({super.key});

  static const _ink = Color(0xFF000000);
  static const _intro = Color(0xFF3A3A3A);
  static const _grey = Color(0xFF5A5A5A);
  static const _line = Color(0xFFEBEBEB);
  static const _button = Color(0xFF111111);
  static const _images = 'assets/images/top_rated';

  /// Wider screens (tablet, web) keep the phone's column.
  static const _maxWidth = 480.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    void close() => Navigator.of(context).maybePop();
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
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
                          // Parked, not to be shown before the owner decides.
                          child: Text(
                            l.topRatedParkedIntro,
                            style: moveraFont(
                              fontSize: 14.75,
                              letterSpacing: 0,
                              height: 21 / 14.75,
                              color: _intro,
                            ),
                          ),
                        ),
                        _box([
                          // Parked, not to be shown before the owner decides.
                          _row(
                            'verified',
                            l.topRatedVerifiedTitle,
                            l.topRatedParkedVerifiedBody,
                          ),
                          // Parked, not to be shown before the owner decides.
                          _row(
                            'rated',
                            l.topRatedRatedTitle,
                            l.topRatedParkedStarsBody,
                          ),
                          // Parked, not to be shown before the owner decides.
                          _row(
                            'best',
                            l.topRatedBestStayTitle,
                            l.topRatedParkedBestStayBody,
                          ),
                          _row(
                            'support',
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
                      backgroundColor: _button,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(51),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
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
    );
  }

  Widget _box(List<Widget> rows) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(12),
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
              color: _line,
            ),
          row,
        ],
      ],
    ),
  );

  Widget _row(String icon, String title, String body) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14.5, 8, 14.5),
    child: Row(
      children: [
        Image.asset(
          '${_images}_$icon.webp',
          width: 50,
          height: 50,
          excludeFromSemantics: true,
        ),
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
                    color: _grey,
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

/// The car with the owner's cartoon driver, cut out of the approved picture.
///
/// Two layers: the whole picture (small file), and on top the car alone,
/// lossless, so the car's pixels are exactly the approved ones. It is 390 pt
/// wide at most: one picture pixel on one screen pixel on a 3x phone, on
/// whole screen pixels, so nothing is resampled. Only narrower screens
/// make it smaller.
class _Picture extends StatelessWidget {
  const _Picture();

  // Picture pixels (3 per point).
  static const _size = Size(1170, 615);
  static const _car = Rect.fromLTWH(90, 162, 882, 438);

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, _size.width / 3);
        final scale = width / _size.width;
        // The column itself may start between two screen pixels only on
        // screens wider than a phone.
        final left = ((box.maxWidth - width) / 2 * dpr).round() / dpr;
        return SizedBox(
          height: _size.height * scale,
          child: Stack(
            children: [
              Positioned(
                left: left,
                top: 0,
                width: width,
                height: _size.height * scale,
                child: _image('hero'),
              ),
              Positioned(
                left: left + _car.left * scale,
                top: _car.top * scale,
                width: _car.width * scale,
                height: _car.height * scale,
                child: _image('car'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _image(String name) => Image.asset(
    '${TopRatedDriversPage._images}_$name.webp',
    fit: BoxFit.fill,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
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
