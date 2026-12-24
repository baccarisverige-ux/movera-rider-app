import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_fixed_top.dart';
import 'package:movera_rider/shared/widgets/height_share.dart';

/// A page inside Account, Safety or Help in the Account style (owner,
/// 2026-12-24): the fixed top, and a white list that slides under it.
class RiderInsidePage extends StatelessWidget {
  const RiderInsidePage({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.trailing,
    this.close = false,
    this.showBack = true,
    this.onBack,
    this.room = 23,
  });

  final String title;
  final List<Widget> children;

  /// Stays under the list. At the largest text it keeps at most 45 % of a
  /// small phone and scrolls inside it (3B job 3).
  final Widget? footer;
  final Widget? trailing;
  final bool close;
  final bool showBack;

  /// Leaves the page when null.
  final VoidCallback? onBack;

  /// Between the top and the first thing on the page.
  final double room;

  @override
  Widget build(BuildContext context) {
    final below = footer;
    final home = MediaQuery.paddingOf(context).bottom;
    final list = ListView(
      padding: EdgeInsets.only(
        top: RiderFixedTopPage.over(context) + room,
        bottom: below == null ? home + 28 : 12,
      ),
      children: children,
    );
    return RiderFixedTopPage(
      title: title,
      backLabel: close ? context.l10n.close : context.l10n.back,
      close: close,
      showBack: showBack,
      onBack: onBack ?? () => Navigator.pop(context),
      trailing: trailing,
      child: below == null
          ? list
          : Column(
              children: [
                Expanded(child: list),
                HeightShare(
                  share: 0.45,
                  child: SafeArea(top: false, child: below),
                ),
              ],
            ),
    );
  }
}

/// The one grey card at the top of a page: the drawing the page has, and
/// what the page is about.
class RiderLeadCard extends StatelessWidget {
  const RiderLeadCard({
    super.key,
    this.picture,
    this.title,
    required this.text,
    this.inset = 24,
  });

  final Widget? picture;

  /// A line in black over [text], which is then grey.
  final String? title;
  final String text;

  /// At the left and right.
  final double inset;

  /// From this text size the drawing stands over the words: beside them it
  /// would leave too little room.
  static const _largeFrom = 1.6;
  static const _picture = 50.0;

  /// A longer text is a little smaller, as in the approved pictures.
  static final _long = moveraFont(
    fontSize: 41 / 3,
    height: 61 / 41,
    letterSpacing: 0,
    color: RiderLook.ink,
  );
  static final _short = moveraFont(
    fontSize: 15,
    height: 62 / 45,
    fontWeight: FontWeight.w500,
    letterSpacing: -.5 / 3,
    color: RiderLook.ink,
  );

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= _largeFrom;
    final head = title;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (head != null) Text(head, style: _short),
        Text(
          text,
          style: head != null
              ? RiderRow.subtitleStyle
              : text.length > 60
              ? _long
              : _short,
        ),
      ],
    );
    final drawing = picture == null
        ? null
        : SizedBox.square(
            dimension: _picture,
            child: FittedBox(child: picture),
          );
    return RiderGreyCard(
      margin: EdgeInsets.symmetric(horizontal: inset),
      padding: const EdgeInsets.symmetric(horizontal: 44 / 3, vertical: 28 / 3),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: 164 / 3,
          minWidth: double.infinity,
        ),
        child: drawing == null
            ? Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: words,
              )
            : large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [drawing, const SizedBox(height: 8), words],
              )
            : Row(
                children: [
                  drawing,
                  const SizedBox(width: 16),
                  Expanded(child: words),
                ],
              ),
      ),
    );
  }
}

/// The words over a group of rows.
class RiderInsideHeading extends StatelessWidget {
  const RiderInsideHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 56 / 3, 20, 2),
    child: Text(
      text,
      style: moveraFont(
        fontSize: 46 / 3,
        fontWeight: FontWeight.w600,
        letterSpacing: -.2,
        color: RiderLook.ink,
      ),
    ),
  );
}

/// The thin line under a white row.
class RiderInsideLine extends StatelessWidget {
  const RiderInsideLine({super.key});

  @override
  Widget build(BuildContext context) => const Divider(
    height: 1,
    indent: RiderLook.side,
    endIndent: RiderLook.side,
    color: RiderLineRow.line,
  );
}

/// A white row with a thin line under it. It grows with large text; nothing
/// is cut. [below] stands under the title, [end] at the right.
class RiderInsideRow extends StatelessWidget {
  const RiderInsideRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.end,
    this.onTap,
    this.color = RiderLook.ink,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;

  /// The arrow when null and the row can be tapped.
  final Widget? end;
  final VoidCallback? onTap;
  final Color color;

  static TextStyle titleStyle([Color color = RiderLook.ink]) =>
      moveraFont(fontSize: 16, letterSpacing: -.2, color: color);

  @override
  Widget build(BuildContext context) {
    final below = subtitle, lead = leading;
    final right = end ?? (onTap == null ? null : RiderChevron(color: color));
    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: RiderLook.side,
        vertical: 8,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 118 / 3),
        child: Row(
          children: [
            if (lead != null) ...[lead, const SizedBox(width: 46 / 3)],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: titleStyle(color)),
                  if (below != null) ...[
                    const SizedBox(height: 1),
                    Text(below, style: RiderRow.subtitleStyle),
                  ],
                ],
              ),
            ),
            if (right != null) ...[const SizedBox(width: 12), right],
          ],
        ),
      ),
    );
    return Column(
      children: [
        if (onTap == null)
          row
        else
          Semantics(
            button: true,
            child: InkWell(onTap: onTap, child: row),
          ),
        const RiderInsideLine(),
      ],
    );
  }
}

/// A part of a text page: a black heading and grey words, on white.
class RiderTextPart extends StatelessWidget {
  const RiderTextPart({
    super.key,
    required this.title,
    required this.body,
    this.number,
    this.line = true,
  });

  final String title;
  final String body;

  /// In blue at the left ("01").
  final String? number;
  final bool line;

  static final bodyStyle = moveraFont(
    fontSize: 41 / 3,
    height: 61 / 41,
    letterSpacing: 0,
    color: const Color(0xFF4F5560),
  );
  static final titleStyle = moveraFont(
    fontSize: 47 / 3,
    height: 62 / 47,
    fontWeight: FontWeight.w600,
    letterSpacing: -.2,
    color: RiderLook.ink,
  );

  @override
  Widget build(BuildContext context) {
    final count = number;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: titleStyle),
        const SizedBox(height: 8 / 3),
        Text(body, style: bodyStyle),
      ],
    );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(vertical: 38 / 3),
      decoration: line
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: RiderLineRow.line)),
            )
          : null,
      child: count == null
          ? SizedBox(width: double.infinity, child: words)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  count,
                  style:
                      moveraFont(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: RiderLook.blueText,
                      ).copyWith(
                        // Every number as wide: the words stand in one line.
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                const SizedBox(width: 12),
                Expanded(child: words),
              ],
            ),
    );
  }
}
