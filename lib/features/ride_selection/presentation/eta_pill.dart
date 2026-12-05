import 'package:flutter/material.dart';
import 'package:movera_rider/shared/widgets/rolling_digits.dart';

/// Rider job 7 idea 3 (owner 2026-12-05, mockup 3-eta-after-1-live-pills):
/// the pickup time on a Choose-your-ride row as a light-green pill,
/// "• 5 min". The ETA is the quote's (`pickupEtaSeconds`), so the dot is
/// still; it pulses only once the server sends a live ETA. When the minutes
/// change on a re-quote only the changed digits roll (a crossfade with
/// reduce motion). Screen readers read the row's label, not the pill.
class EtaPill extends StatelessWidget {
  const EtaPill({
    super.key,
    required this.text,
    required this.style,
    this.live = false,
    this.pulse,
  });

  /// v0.18.204 (Fable live ETA step 4): the screen's one pulse animation; the
  /// dot fades with it only while [live] (a FadeTransition repaints the dot,
  /// the tile never rebuilds). Null or not live: a still dot.
  final Animation<double>? pulse;

  /// "5 min", already localized.
  final String text;

  /// A live ETA from the server, younger than its staleAfterSeconds (the dot
  /// pulses with [pulse]). The quote's pickupEtaSeconds is never live.
  final bool live;

  /// The time line's style; the pill takes its size, in dark green w600.
  final TextStyle style;

  static const Color tint = Color(0xFFE8F6EE);
  static const Color dotColor = Color(0xFF1E9E5A);
  static const Color ink = Color(0xFF13703F);
  static const double dot = 6;
  static const double _padding = 7;
  static const double _gap = 5;

  /// The pill's width for [text] in [style] (the row's room check), plus
  /// the 6 pt gap before it.
  static double widthOf(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style
            .merge(style)
            .copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return 6 + _padding * 2 + dot + _gap + width;
  }

  static const Widget _dot = SizedBox(
    key: ValueKey('eta-pill-dot'),
    width: dot,
    height: dot,
    child: DecoratedBox(
      decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _padding),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (live && pulse != null)
              FadeTransition(
                key: const ValueKey('eta-pill-pulse'),
                opacity: pulse!.drive(Tween<double>(begin: 0.25, end: 1)),
                child: _dot,
              )
            else
              _dot,
            const SizedBox(width: _gap),
            RollingDigits(
              rollIn: false,
              text: text,
              style: style.copyWith(color: ink, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
