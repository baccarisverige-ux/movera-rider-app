import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The frame of a page in the rider look: the blue behind the status bar,
/// the page's own back (or close) button and [child] under it. The blue
/// stands still while [child] scrolls.
class RiderPageFrame extends StatelessWidget {
  const RiderPageFrame({
    super.key,
    required this.child,
    required this.backLabel,
    required this.onBack,
    this.backKey,
    this.close = false,
    this.showBack = true,
    this.topTrailing,
    this.footer,
    this.sky = RiderSky.page,
  });

  final Widget child;
  final String backLabel;
  final VoidCallback onBack;
  final Key? backKey;

  /// An X in place of the arrow.
  final bool close;
  final bool showBack;

  /// At the right of the back button (Messages, the info mark).
  final Widget? topTrailing;

  /// The Scaffold's bottomNavigationBar, for a page that has one today.
  final Widget? footer;
  final RiderSky sky;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    bottomNavigationBar: footer,
    body: RiderBlueTop(
      sky: sky,
      // [child] is cut off under the back button, never at the clock.
      coverStatusBar: false,
      child: SafeArea(
        // A list runs on behind the home bar: see [end].
        bottom: false,
        child: Stack(
          children: [
            // The first line of [child] may stand a little higher than the
            // back button ends: a sticker beside the title.
            Padding(
              padding: const EdgeInsets.only(top: _under),
              child: child,
            ),
            SizedBox(
              height: _bar,
              child: Row(
                children: [
                  const SizedBox(width: 1),
                  if (showBack)
                    Tooltip(
                      message: backLabel,
                      excludeFromSemantics: true,
                      child: IconButton(
                        key: backKey,
                        onPressed: onBack,
                        icon: Semantics(
                          label: backLabel,
                          child: close
                              ? const RiderCloseMark()
                              : const RiderBackMark(),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      // Large words get smaller before the bar cuts them.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: topTrailing,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  static const _bar = 48.0;
  static const _under = 36.0;

  /// The room [RiderPageHead] leaves over its title.
  static const over = _bar - _under;

  /// The room under the last card, with the phone's home bar.
  static double end(BuildContext context, [double room = 36]) =>
      room + MediaQuery.paddingOf(context).bottom;
}

/// The big title of a page, the grey line under it and the sticker at the
/// right, which may stand a little higher than the title (the pictures).
///
/// A word is never broken in two: a word wider than the page makes the
/// title a little smaller. With large text the sticker leaves its room to
/// the words.
class RiderPageHead extends StatelessWidget {
  const RiderPageHead({
    super.key,
    required this.title,
    this.titleKey,
    this.subtitle,
    this.sticker,
    this.minHeight = 54,
    double? below,
    this.smallSubtitle = false,
  }) : below = below ?? (smallSubtitle ? 6 : 19);

  final String title;
  final Key? titleKey;

  /// The Account and Payment tabs: a slightly smaller grey line.
  final bool smallSubtitle;
  final String? subtitle;
  final RiderSticker? sticker;
  final double minHeight;

  /// The room between the head and the first card's own room.
  final double below;

  static const _stickerSize = 190 / 3;

  /// From this text size the sticker is not drawn (the app's large text).
  static const _largeFrom = 1.6;

  static final subtitleStyle = moveraFont(
    fontSize: 14,
    height: 58 / 42,
    letterSpacing: 0,
    color: RiderLook.pageSubtitle,
  );

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeFrom;
    final mark = large ? null : sticker;
    final line = subtitle;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, RiderPageFrame.over, 18, below),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: minHeight,
              minWidth: double.infinity,
            ),
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                end: mark == null ? 0 : _stickerSize + 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    // Its width is the screen's: no LayoutBuilder, so a page
                    // that measures its height can hold it.
                    child: Text(
                      title,
                      key: titleKey,
                      style: RiderWholeWords.fitting(
                        context,
                        title,
                        RiderPageTitle.titleStyle,
                        MediaQuery.sizeOf(context).width -
                            36 -
                            (mark == null ? 0 : _stickerSize + 12),
                      ),
                    ),
                  ),
                  if (line != null && line.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      line,
                      style: smallSubtitle
                          ? subtitleStyle.copyWith(fontSize: 38 / 3)
                          : subtitleStyle,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (mark != null)
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: RiderStickerIcon(mark, size: _stickerSize),
            ),
        ],
      ),
    );
  }
}

/// Text that wraps between words only: if its longest word is wider than the
/// line, the whole text is drawn smaller until it fits.
class RiderWholeWords extends StatelessWidget {
  const RiderWholeWords(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  /// [style], smaller when a word of [text] is wider than [width].
  static TextStyle fitting(
    BuildContext context,
    String text,
    TextStyle style,
    double width,
  ) {
    var widest = 0.0;
    final base = DefaultTextStyle.of(context).style.merge(style);
    for (final word in text.split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: base),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    if (widest <= width) return style;
    final share = math.max(.1, (width - 1) / widest);
    return style.copyWith(
      fontSize: style.fontSize! * share,
      letterSpacing: (style.letterSpacing ?? 0) * share,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        return Text(
          text,
          style: box.hasBoundedWidth
              ? fitting(context, text, style, box.maxWidth)
              : style,
        );
      },
    );
  }
}

/// The grey words over a group of cards ("How we reach you").
class RiderGroupHeading extends StatelessWidget {
  const RiderGroupHeading(
    this.text, {
    super.key,
    this.trailing,
    this.top = 44 / 3,
    this.strong = false,
  });

  final String text;
  final Widget? trailing;
  final double top;

  /// Black and a little heavier ("Select a ride").
  final bool strong;

  static final style = moveraFont(
    fontSize: 43 / 3,
    fontWeight: FontWeight.w500,
    letterSpacing: -.1,
    color: RiderLook.heading,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, top, 20, 8),
    // The words and the link share the line; at the largest text the link
    // goes under them.
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(
            text,
            style: strong
                ? style.copyWith(
                    fontSize: 46 / 3,
                    fontWeight: FontWeight.w600,
                    color: RiderLook.ink,
                  )
                : style,
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

/// A small blue text button ("Try again").
class RiderTextLink extends StatelessWidget {
  const RiderTextLink(this.label, {super.key, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: RiderLook.blueText,
      textStyle: moveraFont(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    ),
    child: Text(label),
  );
}

/// A grey card with running text, and a bold line over it when [title] is
/// given (Terms, About).
class RiderTextCard extends StatelessWidget {
  const RiderTextCard(this.text, {super.key, this.title});

  final String text;
  final String? title;

  static final bodyStyle = moveraFont(
    fontSize: 41 / 3,
    height: 61 / 41,
    letterSpacing: 0,
    color: const Color(0xFF4F5560),
  );

  @override
  Widget build(BuildContext context) {
    final head = title;
    return RiderGreyCard(
      padding: const EdgeInsets.symmetric(horizontal: 44 / 3, vertical: 12),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (head != null) ...[
              Semantics(
                header: true,
                child: Text(
                  head,
                  style: moveraFont(
                    fontSize: 46 / 3,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.2,
                    height: 62 / 46,
                    color: RiderLook.ink,
                  ),
                ),
              ),
              const SizedBox(height: 8 / 3),
            ],
            Text(text, style: bodyStyle),
          ],
        ),
      ),
    );
  }
}

/// The X of a page or a sheet that closes.
class RiderCloseMark extends StatelessWidget {
  const RiderCloseMark({super.key, this.size = 22, this.width = 2.2});

  final double size;
  final double width;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _ClosePainter(width));
}

class _ClosePainter extends CustomPainter {
  const _ClosePainter(this.width);

  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    final pen = Paint()
      ..color = RiderLook.ink
      ..strokeWidth = width * unit
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(5, 5) * unit, Offset(19, 19) * unit, pen)
      ..drawLine(Offset(19, 5) * unit, Offset(5, 19) * unit, pen);
  }

  @override
  bool shouldRepaint(_ClosePainter old) => old.width != width;
}

/// The blue round mark on the chosen payment method.
class RiderBlueCheck extends StatelessWidget {
  const RiderBlueCheck({super.key, this.size = 64 / 3});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _CheckPainter());
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    canvas
      ..drawCircle(
        Offset(12, 12) * unit,
        11 * unit,
        Paint()..color = const Color(0xFF2F7FD6),
      )
      ..drawPath(
        Path()
          ..moveTo(7 * unit, 12.3 * unit)
          ..lineTo(10.4 * unit, 15.7 * unit)
          ..lineTo(17 * unit, 9 * unit),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * unit
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => false;
}

/// A row of a [RiderRowCard] whose words the page builds itself: coloured
/// words, a small line over the title, two marks at the end.
class RiderFreeRow extends StatelessWidget {
  const RiderFreeRow({
    super.key,
    required this.children,
    this.leading,
    this.trailing,
    this.onTap,
    this.top = false,
    this.minHeight = 148 / 3,
    this.tools = false,
  });

  /// [trailing] is a pair of buttons with their own room.
  final bool tools;
  final double minHeight;
  final Widget? leading;
  final List<Widget> children;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// [trailing] stands beside the first line, not in the middle.
  final bool top;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        // 34 / 3 and 34 / 3, in eighths: every row's words start on exactly
        // the same point, whatever stands around the row.
        padding: EdgeInsetsDirectional.fromSTEB(
          11.375,
          20 / 3,
          tools ? 2 : 40 / 3,
          20 / 3,
        ),
        child: Row(
          crossAxisAlignment: top
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 11.25)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            ),
            if (trailing != null) ...[
              SizedBox(width: tools ? 4 : 12),
              trailing!,
            ],
          ],
        ),
      ),
    );
    return onTap == null
        ? row
        : Semantics(
            button: true,
            child: InkWell(onTap: onTap, child: row),
          );
  }
}

/// The head of a small sheet: the handle, the title and its sticker.
class RiderSheetHead extends StatelessWidget {
  const RiderSheetHead({super.key, required this.title, this.sticker});

  final String title;
  final RiderSticker? sticker;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Center(child: RiderSheetHandle()),
      const SizedBox(height: 6),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: RiderWholeWords(
                  title,
                  style: moveraFont(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.4,
                    color: RiderLook.ink,
                  ),
                ),
              ),
            ),
            if (sticker != null) RiderStickerIcon(sticker!, size: 44),
          ],
        ),
      ),
    ],
  );
}

/// One choice of a sheet: a round with a short mark, the words, the ring.
class RiderChoiceRow extends StatelessWidget {
  const RiderChoiceRow({
    super.key,
    required this.label,
    required this.chosen,
    required this.onTap,
    this.mark,
  });

  final String label;
  final String? mark;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final short = mark;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        button: true,
        selected: chosen,
        // Heard as before: "SV · Svenska".
        label: short == null ? null : '$short · $label',
        excludeSemantics: short != null,
        onTap: short == null ? null : onTap,
        child: Material(
          color: chosen ? RiderLook.blueFill : RiderLook.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RiderLook.cardRadius),
            side: chosen
                ? const BorderSide(color: RiderLook.blue, width: 5 / 3)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 44 / 3,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    if (short != null) ...[
                      Container(
                        width: 88 / 3,
                        height: 88 / 3,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          short,
                          textScaler: TextScaler.noScaling,
                          style: moveraFont(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0,
                            color: RiderLook.slate,
                          ),
                        ),
                      ),
                      const SizedBox(width: 32 / 3),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        style: moveraFont(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -.1,
                          color: RiderLook.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _Ring(chosen: chosen),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.chosen});

  final bool chosen;

  @override
  Widget build(BuildContext context) => Container(
    width: 58 / 3,
    height: 58 / 3,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: chosen ? Colors.white : null,
      border: Border.all(
        // The empty ring is a little darker than in the picture: 3:1.
        color: chosen ? const Color(0xFF2F7FD6) : const Color(0xFF868C98),
        width: chosen ? 6 : 5 / 3,
      ),
    ),
  );
}

/// A [RiderRow] with more room and a bigger sticker, as the inner pages
/// draw it. Goes in a [RiderRowCard] with [lineStart].
class RiderRoomyRow extends StatelessWidget {
  const RiderRoomyRow({
    super.key,
    required this.sticker,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.chevron = true,
  });

  final RiderSticker sticker;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;

  static const minHeight = 172 / 3;
  static const stickerSize = 104 / 3;

  /// Where the line between two rows starts.
  static const lineStart = 170 / 3;

  /// Every sticker as wide as the others, so all words start on one line.
  static Widget stickerOf(RiderSticker sticker, {Key? key}) => SizedBox.square(
    key: key,
    dimension: stickerSize,
    child: FittedBox(child: RiderStickerIcon(sticker, size: stickerSize)),
  );

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: minHeight),
    child: RiderRow(
      leading: stickerOf(sticker),
      title: title,
      subtitle: subtitle,
      value: value,
      trailing: trailing,
      onTap: onTap,
      chevron: chevron,
    ),
  );
}

/// A pop-up sheet in the look: the blue at its top, and the grab line when
/// today's sheet has one.
class RiderSheetSky extends StatelessWidget {
  const RiderSheetSky({super.key, required this.child, this.handle = false});

  final Widget child;
  final bool handle;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [RiderLook.sky, Colors.white],
      ),
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(RiderLook.sheetRadius),
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: handle
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: RiderLook.handle,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                child,
              ],
            )
          : child,
    ),
  );
}

/// A small drawing in the place of a small icon: [box] wide and high for the
/// line it stands in, drawn [size] large around the same middle.
class RiderSmallMark extends StatelessWidget {
  const RiderSmallMark.sticker(
    RiderSticker this.sticker, {
    super.key,
    required this.box,
    required this.size,
  });

  const RiderSmallMark.gift({super.key, required this.box, required this.size})
    : sticker = null;

  final RiderSticker? sticker;
  final double box;
  final double size;

  static final giftAsset = riderLookAsset('gift');

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: box,
    child: OverflowBox(
      maxWidth: size,
      maxHeight: size,
      child: switch (sticker) {
        final sticker? => RiderStickerIcon(sticker, size: size),
        null => SvgPicture.asset(
          giftAsset,
          width: size,
          height: size,
          excludeFromSemantics: true,
        ),
      },
    ),
  );
}
