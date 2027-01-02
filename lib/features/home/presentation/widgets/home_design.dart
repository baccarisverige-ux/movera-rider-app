import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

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

/// The design's own drawings, one colour each.
enum HomeGlyph {
  house(
    '<path fill="#000" fill-rule="evenodd" d="M10.05 2.75a3 3 0 013.9 0l6 5.15a3 3 0 011.05 2.28v7.82a3.2 3.2 0 01-3.2 3.2H15.2v-5.4a1.6 1.6 0 00-1.6-1.6h-3.2a1.6 1.6 0 00-1.6 1.6v5.4H6.2A3.2 3.2 0 013 18v-7.82A3 3 0 014.05 7.9z"/>',
  ),
  bag(
    '<path fill="#000" fill-rule="evenodd" d="M7.4 6.2V5.7A2.9 2.9 0 0110.3 2.8h3.4a2.9 2.9 0 012.9 2.9v.5h1.7a3.2 3.2 0 013.2 3.2v1.95a24 24 0 01-7.9 1.93v-.58a1 1 0 00-1-1h-1.2a1 1 0 00-1 1v.58A24 24 0 012.5 11.35V9.4a3.2 3.2 0 013.2-3.2zm1.7 0h5.8v-.5a1.2 1.2 0 00-1.2-1.2h-3.4a1.2 1.2 0 00-1.2 1.2z"/><path fill="#000" d="M2.5 13.15a25.6 25.6 0 007.9 1.8v.55a1 1 0 001 1h1.2a1 1 0 001-1v-.55a25.6 25.6 0 007.9-1.8V17.4a3.2 3.2 0 01-3.2 3.2H5.7a3.2 3.2 0 01-3.2-3.2z"/>',
  ),
  plus('<path d="M12 4.5v15M4.5 12h15"/>', 1.55),
  houseLine(
    '<path d="M3.3 10.4a2.6 2.6 0 01.95-2L10.35 3.3a2.6 2.6 0 013.3 0l6.1 5.1a2.6 2.6 0 01.95 2v7.9a2.7 2.7 0 01-2.7 2.7H6a2.7 2.7 0 01-2.7-2.7z"/><path d="M9.3 21v-5.6a1.3 1.3 0 011.3-1.3h2.8a1.3 1.3 0 011.3 1.3V21"/>',
    1.55,
  ),
  bagLine(
    '<rect x="3" y="7.5" width="18" height="12.5" rx="3"/><path d="M8.5 7.5V6a2 2 0 012-2h3a2 2 0 012 2v1.5M3 12.5c5.5 2.6 12.5 2.6 18 0M12 13.6v1.6"/>',
    1.55,
  ),
  placeLine(
    '<path d="M12 21.2s-7-6-7-11.4a7 7 0 0114 0c0 5.400-7 11.400-7 11.400z"/><circle cx="12" cy="9.800" r="2.500"/>',
    1.55,
  ),
  clockLine('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.2 1.9"/>', 1.55),
  chevron('<path d="M9 5.5l6.5 6.5L9 18.5"/>', 2.1),
  arrowDown('<path d="M7 10l5 5 5-5"/>', 2.4),
  menu('<path d="M4 7h16M4 12h16M4 17h16"/>', 2),
  tabHouse(
    '<path fill="#000" fill-rule="evenodd" d="M10.1 2.7a2.95 2.95 0 013.8 0l6.4 5.45a2.95 2.95 0 011.05 2.25v8.65A2.95 2.95 0 0118.4 22H15v-6.5a1.5 1.5 0 00-1.5-1.5h-3A1.5 1.5 0 009 15.5V22H5.6a2.95 2.95 0 01-2.95-2.95V10.4A2.95 2.95 0 013.7 8.15z"/>',
  ),
  tabCard(
    '<rect x="2.3" y="4.5" width="19.4" height="15" rx="3.2"/><path d="M2.3 9.6h19.4"/>',
    1.55,
  ),
  tabClock(
    '<circle cx="12" cy="12" r="9.2"/><path d="M12 7v5l3.3 1.9"/>',
    1.55,
  ),
  tabPerson(
    '<circle cx="12" cy="7.2" r="4.4"/><path d="M20.3 21.2c-.5-3.7-4-6.1-8.3-6.100s-7.800 2.400-8.300 6.100"/>',
    1.55,
  );

  const HomeGlyph(this.body, [this.stroke]);

  final String body;
  final double? stroke;

  String get svg =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="none"'
      '${stroke == null ? '' : ' stroke="#000" stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round"'}'
      '>$body</g></svg>';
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
