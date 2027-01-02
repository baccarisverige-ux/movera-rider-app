import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_glyphs.dart';

export 'package:movera_rider/features/home/presentation/widgets/home_glyphs.dart';

/// Rider Home's new design (owner, "New rider design"): its measures are
/// points on a 402 x 874 phone. [s] brings one to this phone, the same factor
/// for widths and heights, so every drawing keeps its shape.
abstract final class HomeDesign {
  static double get _factor => ResSize.w * 375 / 402;

  static double s(double pt) => pt * _factor;

  /// Text never gets smaller than 88 % of the design on a small phone.
  static double t(double pt) => pt * math.max(_factor, .88);

  /// The sheet content's side margin.
  static double get side => s(20);

  static const Color title = Color(0xFF17181B);
  static const Color icon = Color(0xFF3D3F44);
  static const Color blue = Color(0xFF3B82F6);

  /// The word in blue is a little darker than the icon and the line, to be
  /// read easily (owner 2027-01-02).
  static const Color blueWord = Color(0xFF1D5BDA);
  static const Color tabGrey = Color(0xFF5B5F66);
  static const Color rowGrey = Color(0xFF6B7078);
  static const Color line = Color(0xFFF1F2F4);

  /// The line under the top row once the page is scrolled.
  static const Color lineScrolled = Color(0xFFC6CAD1);

  /// The design's own letters for titles, rows and the top row; the small
  /// words under pictures and in the bar stay in Inter ([text]).
  static TextStyle display(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = title,
    double spacing = 0,
    double? height = 1.15,
  }) =>
      text(
        size,
        weight: weight,
        color: color,
        spacing: spacing,
        height: height,
      ).copyWith(
        fontFamily: 'Inter Display',
        fontFamilyFallback: const [moveraFontFamily],
      );

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = title,
    double spacing = 0,
    double? height = 1.15,
  }) => moveraFont(
    fontSize: t(size),
    fontWeight: weight,
    color: color,
    letterSpacing: spacing,
    height: height,
  );

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

  static double smooth(double x) {
    final v = clamp01(x);
    return v * v * (3 - 2 * v);
  }

  /// A critically damped spring from 0 to 1, [t] in seconds.
  static double spring(double t, double w) =>
      t <= 0 ? 0 : 1 - (1 + w * t) * math.exp(-w * t);

  /// How long a chosen icon shakes, in seconds.
  static const double shakeTime = .34;

  /// The chosen icon's small shake: -1 to 1, 0 from [shakeTime].
  static double shake(double t) => t <= 0 || t >= shakeTime
      ? 0
      : math.sin(t * 2 * math.pi * 13) * math.pow(1 - t / shakeTime, 1.4);
}

/// The silver edge of the white boxes: a one point line whose grey turns
/// with the angle, as light falls on metal.
class SilverEdge extends CustomPainter {
  const SilverEdge({
    required this.radius,
    this.stops = card,
    this.width = 1,
    this.opacity = 1,
  });

  final double radius;
  final List<(double, int)> stops;
  final double width;
  final double opacity;

  /// Angle (degrees, clockwise from the top) and colour.
  static const List<(double, int)> box = [
    (0, 0xFFEFF1F3), (25, 0xFFEEF0F2), (52, 0xFFE8EAEE), (70, 0xFFCDD1D8), //
    (79, 0xFFF1F3F5), (85, 0xFFC1C6CE), (90, 0xFFD7DAE0), (95, 0xFFEFF1F3), //
    (102, 0xFFFFFFFF), (205, 0xFFFFFFFF), (225, 0xFFF8F8F9), //
    (245, 0xFFE4E7EB), (256, 0xFFC7CCD4), (262, 0xFFF3F4F6), //
    (267, 0xFFBDC3CC), (272, 0xFFD8DBE1), (277, 0xFFECEEF1), //
    (284, 0xFFEEF0F3), (360, 0xFFEFF1F3), //
  ];
  static const List<(double, int)> places = [
    (0, 0xFFFFFFFF), (14, 0xFFFCFCFD), (34, 0xFFE8EAEE), (50, 0xFFCDD1D8), //
    (60, 0xFFF1F3F5), (72, 0xFFC1C6CE), (84, 0xFFD7DAE0), (96, 0xFFEFF1F3), //
    (110, 0xFFFFFFFF), (190, 0xFFFFFFFF), (204, 0xFFF8F8F9), //
    (222, 0xFFE4E7EB), (236, 0xFFC7CCD4), (246, 0xFFF3F4F6), //
    (256, 0xFFBDC3CC), (268, 0xFFD8DBE1), (280, 0xFFF5F6F8), //
    (292, 0xFFFFFFFF), (360, 0xFFFFFFFF), //
  ];
  static const List<(double, int)> card = [
    (0, 0xFFFFFFFF), (25, 0xFFFDFDFE), (52, 0xFFF1F2F5), (70, 0xFFE1E3E8), //
    (79, 0xFFF7F8F9), (85, 0xFFDADDE2), (90, 0xFFE7E9EC), (95, 0xFFF5F7F8), //
    (102, 0xFFFFFFFF), (205, 0xFFFFFFFF), (225, 0xFFFBFBFB), //
    (245, 0xFFEFF1F3), (256, 0xFFDDE0E5), (262, 0xFFF8F8FA), //
    (267, 0xFFD7DBE0), (272, 0xFFE8E9ED), (277, 0xFFF9FAFB), //
    (284, 0xFFFFFFFF), (360, 0xFFFFFFFF), //
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || opacity <= 0) return;
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)).deflate(width / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = SweepGradient(
          // A sweep starts at the right; the edge is given from the top.
          transform: const GradientRotation(-math.pi / 2),
          stops: [for (final (at, _) in stops) at / 360],
          colors: [
            for (final (_, c) in stops) Color(c).withValues(alpha: opacity),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(SilverEdge old) =>
      old.radius != radius ||
      old.stops != stops ||
      old.width != width ||
      old.opacity != opacity;
}

/// A white box with the silver edge.
class SilverBox extends StatelessWidget {
  const SilverBox({
    super.key,
    required this.radius,
    required this.child,
    this.stops = SilverEdge.card,
    this.shadows = cardShadows,
  });

  final double radius;
  final List<(double, int)> stops;
  final List<BoxShadow> shadows;
  final Widget child;

  static const List<BoxShadow> cardShadows = [
    BoxShadow(
      color: Color(0x171E222C),
      offset: Offset(0, 10),
      blurRadius: 28,
      spreadRadius: -6,
    ),
    BoxShadow(color: Color(0x0A1E222C), offset: Offset(0, 1), blurRadius: 3),
  ];

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: shadows,
    ),
    child: CustomPaint(
      foregroundPainter: SilverEdge(radius: radius, stops: stops),
      child: child,
    ),
  );
}

/// A [HomeGlyph] in [color], [size] points.
class HomeGlyphIcon extends StatelessWidget {
  const HomeGlyphIcon(
    this.glyph, {
    super.key,
    required this.size,
    this.color = HomeDesign.icon,
  });

  final HomeGlyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    glyph.svg,
    width: size,
    height: size,
    excludeFromSemantics: true,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// The red calendar with its word ("Later") or a day's number on it.
class HomeCalendar extends StatelessWidget {
  const HomeCalendar({
    super.key,
    required this.size,
    required this.word,
    this.number = false,
  });

  final double size;
  final String word;

  /// A day's number, drawn large.
  final bool number;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _CalendarPainter(
        word,
        number: number,
        direction: Directionality.of(context),
      ),
    ),
  );
}

class _CalendarPainter extends CustomPainter {
  const _CalendarPainter(
    this.word, {
    required this.number,
    required this.direction,
  });

  final String word;
  final bool number;
  final TextDirection direction;

  static Paint _down(Rect rect, Color from, Color to) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [from, to],
    ).createShader(rect);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 74)
      ..translate(37, 40)
      ..rotate(-6 * math.pi / 180)
      ..translate(-37, -40);
    const round = Radius.circular(15);
    final drop = number ? 12.0 : 9.9;
    final under = RRect.fromLTRBR(5, drop, 69, drop + 62, round);
    final page = RRect.fromLTRBR(5, 9, 69, 71, round);
    canvas
      ..drawRRect(
        under.shift(Offset(0, number ? 9 : 3.5)),
        Paint()
          ..color = number ? const Color(0x385A3E22) : const Color(0x2128303C)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, number ? 8 : 4),
      )
      ..drawRRect(
        under,
        Paint()
          ..color = number ? const Color(0xFFD5D9E0) : const Color(0xFFDFE2E7),
      )
      ..save()
      ..clipRRect(page)
      ..drawRect(
        page.outerRect,
        _down(
          page.outerRect,
          Colors.white,
          number ? const Color(0xFFF1F2F5) : const Color(0xFFFBFBFC),
        ),
      );
    const head = Rect.fromLTWH(5, 9, 64, 19);
    canvas
      ..drawRect(
        head,
        number
            ? _down(head, const Color(0xFFFF8A5C), const Color(0xFFE2552B))
            : _down(head, const Color(0xFFF4704A), const Color(0xFFEC5C37)),
      )
      ..drawRect(
        const Rect.fromLTWH(5, 9, 64, 1.4),
        Paint()..color = const Color(0x8CFFFFFF),
      )
      ..restore();
    // "Later" has no rings (owner 2027-01-02: "red without the lines").
    const metal = [Color(0xFF8E959F), Color(0xFFF7F8FA), Color(0xFF9AA1AB)];
    for (final x in number ? const [20.0, 49.0] : const <double>[]) {
      final ring = Rect.fromLTWH(x, 3, 5, 13);
      canvas.drawRRect(
        RRect.fromRectAndRadius(ring, const Radius.circular(2.5)),
        Paint()
          ..shader = LinearGradient(
            colors: metal,
            stops: const [0, .45, 1],
          ).createShader(ring),
      );
    }
    final text = TextPainter(
      text: TextSpan(
        text: word,
        style: moveraFont(
          fontSize: number ? 29 : 17.5,
          fontWeight: number ? FontWeight.w600 : FontWeight.w700,
          letterSpacing: number ? -1 : -.5,
          color: const Color(0xFF1B1C20),
        ).copyWith(fontFamily: number ? 'Inter Display' : null),
      ),
      textDirection: direction,
      maxLines: 1,
    )..layout();
    // A longer word ("Plus tard") gets smaller, never outside the page.
    final fit = math.min(1.0, 58 / text.width);
    canvas
      ..translate(37, number ? 59 : 55)
      ..scale(fit);
    text
      ..paint(
        canvas,
        Offset(
          -text.width / 2,
          -text.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      )
      ..dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CalendarPainter old) =>
      old.word != word || old.number != number || old.direction != direction;
}
