import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Decision 96 (owner 2026-12-22, picture 1 "Text only"): the searching
/// sheet's heading when the search runs late. "Still looking" with two
/// plain words beside it, right: Cancel (grey) and Keep searching (black),
/// both 600 (decision 298). No box, no line, no fill. The sentence under it is the
/// step's own message (server / admin) or today's short one.
///
/// Each word is a button with a touch area at least 48 high. On the
/// heading's line the words take no height of their own (the sheet does
/// not jump): their text sits on the heading's line and the touch area
/// hangs down over the sentence's space. When the heading and the words do
/// not fit on one line (320 wide, sv, fr, large text), the words go on
/// their own line under the sentence, right side; if even the two do not
/// fit side by side, Keep searching goes under Cancel. A word is never cut
/// or broken.
class LateSearchHeading extends StatelessWidget {
  const LateSearchHeading({
    super.key,
    required this.sentence,
    required this.onCancel,
    required this.onKeep,
  });

  final String sentence;

  /// Null while an answer is on its way (the words wait, once).
  final VoidCallback? onCancel;
  final VoidCallback? onKeep;

  static const _gap = 4.0;
  static const _touch = 48.0;

  /// The sheet's normal heading look.
  static TextStyle get headingStyle => moveraFont(
    fontSize: 21.5,
    fontWeight: FontWeight.w700,
    letterSpacing: -.65,
    color: RiderLook.ink,
  );

  static TextStyle get _lineStyle => moveraFont(
    fontSize: 14,
    letterSpacing: -.12,
    color: RiderLook.sheetSubtitle,
  );

  static TextStyle _wordStyle(bool keep) => moveraFont(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -.25,
    color: keep ? RiderLook.ink : RiderLook.muted,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    // Measured as the drawn Text is: on the screen's default text style.
    final base = DefaultTextStyle.of(context);
    Size measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: base.style.merge(style)),
        textDirection: direction,
        textScaler: scaler,
        textHeightBehavior: base.textHeightBehavior,
        textWidthBasis: base.textWidthBasis,
        maxLines: 1,
      )..layout();
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final cancelText = measure(l10n.cancel, _wordStyle(false));
    final keepText = measure(l10n.lateSearchKeep, _wordStyle(true));
    final headingText = measure(l10n.lateSearchHeading, headingStyle);
    final wordsWidth =
        cancelText.width + keepText.width + _Word.padding * 4 + _gap;

    final heading = Text(
      l10n.lateSearchHeading,
      key: const ValueKey('late-search-heading'),
      style: headingStyle,
    );
    final line = Text(
      sentence,
      key: const ValueKey('late-search-sentence'),
      style: _lineStyle,
    );
    // The words side by side, or Keep searching under Cancel; the layout
    // follows this choice (no wrap that could decide otherwise).
    Widget words({
      double? textTop,
      bool bottom = false,
      bool stacked = false,
      bool flush = false,
    }) {
      final cancel = _Word(
        key: const ValueKey('late-search-cancel'),
        label: l10n.cancel,
        style: _wordStyle(false),
        textTop: textTop == null
            ? null
            : textTop + (keepText.height - cancelText.height) / 2,
        bottom: bottom,
        flush: flush,
        onTap: onCancel,
      );
      final keep = _Word(
        key: const ValueKey('late-search-keep'),
        label: l10n.lateSearchKeep,
        style: _wordStyle(true),
        textTop: textTop,
        bottom: bottom,
        flush: flush,
        onTap: onKeep,
      );
      return stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [cancel, keep],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                cancel,
                const SizedBox(width: _gap),
                keep,
              ],
            );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final oneLine = headingText.width + 12 + 8 + wordsWidth <= box.maxWidth;
        if (oneLine) {
          // The words' text centred on the heading's line.
          final textTop = ((headingText.height - keepText.height) / 2)
              .clamp(0.0, _touch)
              .toDouble();
          // Full width, so the words stand on the content's end even when
          // the sentence is short.
          return Stack(
            clipBehavior: Clip.none,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: _touch,
                  minWidth: box.maxWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [heading, const SizedBox(height: 2), line],
                ),
              ),
              PositionedDirectional(
                top: 0,
                end: -_Word.padding,
                child: words(textTop: textTop),
              ),
            ],
          );
        }
        // Not on one line. ANSWERS-G 21:12 (a): at the right end of the
        // sentence's last line when it has room, else on their own line
        // under the sentence, right side. That line is only as high as the
        // words' text (the add money box stays whole on the first look);
        // their 48-high touch area reaches up over the sentence's space. If
        // even the two do not fit side by side, Keep searching goes under
        // Cancel.
        // 8 points kept free: the measure ahead of layout may be a little
        // short of the drawn text.
        final sideBySide = wordsWidth + 8 <= box.maxWidth + _Word.padding;
        final textHeight = keepText.height;
        final sentencePainter = TextPainter(
          text: TextSpan(text: sentence, style: base.style.merge(_lineStyle)),
          textDirection: direction,
          textScaler: scaler,
          textHeightBehavior: base.textHeightBehavior,
          textWidthBasis: base.textWidthBasis,
        )..layout(maxWidth: box.maxWidth);
        final lastLine = sentencePainter.computeLineMetrics().lastOrNull;
        sentencePainter.dispose();
        final onLast =
            sideBySide &&
            lastLine != null &&
            lastLine.left +
                    lastLine.width +
                    12 +
                    8 +
                    wordsWidth -
                    _Word.padding <=
                box.maxWidth;
        final rows = sideBySide ? 1 : 2;
        final reserved = onLast
            // The words' text starts at the last line's top; what it is
            // taller than the line stands under the sentence.
            ? math.max(0.0, textHeight - lastLine.height) + 1
            : textHeight + 6 + (rows - 1) * _touch;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading,
                  const SizedBox(height: 2),
                  line,
                  SizedBox(height: reserved),
                ],
              ),
            ),
            PositionedDirectional(
              bottom: 0,
              end: -_Word.padding,
              child: words(bottom: true, stacked: !sideBySide, flush: onLast),
            ),
          ],
        );
      },
    );
  }
}

/// A plain word that is a button: no box, no line, no fill; 48 high.
class _Word extends StatelessWidget {
  const _Word({
    super.key,
    required this.label,
    required this.style,
    required this.onTap,
    this.textTop,
    this.bottom = false,
    this.flush = false,
  });

  static const padding = 8.0;

  final String label;
  final TextStyle style;
  final VoidCallback? onTap;

  /// Where the text stands in the 48-high area; null = centred.
  final double? textTop;

  /// The text at the area's foot (the words' own line under the sentence;
  /// the touch area reaches up).
  final bool bottom;

  /// At the foot with no gap under the text (on the sentence's last line).
  final bool flush;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, style: style, maxLines: 1, softWrap: false);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: LateSearchHeading._touch,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              padding,
              textTop ?? 0,
              padding,
              bottom && !flush ? 2 : 0,
            ),
            child: bottom
                ? Align(
                    alignment: Alignment.bottomCenter,
                    widthFactor: 1,
                    heightFactor: 1,
                    child: text,
                  )
                : textTop == null
                ? Center(widthFactor: 1, child: text)
                : Align(
                    alignment: Alignment.topCenter,
                    widthFactor: 1,
                    heightFactor: 1,
                    child: text,
                  ),
          ),
        ),
      ),
    );
  }
}
