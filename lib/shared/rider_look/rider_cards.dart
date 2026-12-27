import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';
import 'rider_marks.dart';
import 'rider_sticker.dart';

/// The ground of the grey cards under it, where a page has its own (owner
/// 2026-12-27: Wallet & Payments is lighter). Without one: [RiderLook.card].
class RiderCardGround extends InheritedWidget {
  const RiderCardGround({super.key, required this.color, required super.child});

  final Color color;

  static Color? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RiderCardGround>()?.color;

  static Color of(BuildContext context) => maybeOf(context) ?? RiderLook.card;

  /// The thin line drawn over a box on such a page (owner 2026-12-27); on
  /// other pages the grey cards have none.
  static BoxDecoration? lineOf(BuildContext context, double radius) =>
      maybeOf(context) == null
      ? null
      : BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: RiderLook.clearLine,
        );

  @override
  bool updateShouldNotify(RiderCardGround old) => old.color != color;
}

/// The grey card: no shadow; a line only under a [RiderCardGround].
class RiderGreyCard extends StatelessWidget {
  const RiderGreyCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = const EdgeInsets.symmetric(horizontal: RiderLook.side),
    this.onTap,
    this.radius = RiderLook.cardRadius,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final double radius;

  /// A page's own grey; null: the page's ([RiderCardGround]).
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    margin: margin,
    foregroundDecoration: RiderCardGround.lineOf(context, radius),
    child: Material(
      color: color ?? RiderCardGround.of(context),
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    ),
  );
}

/// How a card that can be chosen looks: white with a blue line and a soft
/// blue shadow when [chosen], else the grey card. The line is drawn over the
/// child, so choosing never moves anything.
BoxDecoration riderChoiceGround({required bool chosen}) => BoxDecoration(
  color: chosen ? Colors.white : RiderLook.card,
  borderRadius: BorderRadius.circular(RiderLook.chosenRadius),
  boxShadow: chosen
      ? const [
          BoxShadow(
            color: RiderLook.cardShadow,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ]
      : null,
);

BoxDecoration riderChoiceLine({required bool chosen}) => BoxDecoration(
  borderRadius: BorderRadius.circular(RiderLook.chosenRadius),
  border: Border.all(
    color: chosen ? RiderLook.blue : const Color(0x00000000),
    width: 2,
  ),
);

/// Rows in one grey card, a thin line between them (not under the last).
class RiderRowCard extends StatelessWidget {
  const RiderRowCard({
    super.key,
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: RiderLook.side),
    this.lineStart = 160 / 3,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  /// Where the line begins: under the words, after the sticker.
  final double lineStart;

  @override
  Widget build(BuildContext context) => RiderGreyCard(
    margin: margin,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in children.indexed) ...[
          if (i > 0)
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: lineStart,
                end: 40 / 3,
              ),
              child: const ColoredBox(
                color: RiderLook.cardLine,
                child: SizedBox(height: 1),
              ),
            ),
          row,
        ],
      ],
    ),
  );
}

/// One row of a [RiderRowCard]: sticker, words, a value and the arrow. It
/// grows with large text; a long value goes under the title, never cut.
class RiderRow extends StatelessWidget {
  const RiderRow({
    super.key,
    required this.title,
    this.sticker,
    this.leading,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.chevron = true,
  });

  final String title;
  final RiderSticker? sticker;

  /// In place of [sticker]: an own picture, about 31 points wide.
  final Widget? leading;
  final String? subtitle;

  /// Grey words before the arrow ("English").
  final String? value;

  /// In place of the arrow: a switch, a mark.
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;

  static final titleStyle = moveraFont(
    fontSize: 47 / 3,
    fontWeight: FontWeight.w500,
    letterSpacing: -.2,
    height: 62 / 47,
    color: RiderLook.ink,
  );
  static final subtitleStyle = moveraFont(
    fontSize: 40 / 3,
    height: 54 / 40,
    letterSpacing: 0,
    color: RiderLook.muted,
  );
  static final valueStyle = moveraFont(
    fontSize: 14,
    letterSpacing: 0,
    color: const Color(0xFF666B75),
  );

  @override
  Widget build(BuildContext context) {
    final lead =
        leading ?? (sticker == null ? null : RiderStickerIcon(sticker!));
    final below = subtitle, side = value;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 148 / 3),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          34 / 3,
          20 / 3,
          40 / 3,
          20 / 3,
        ),
        child: Row(
          children: [
            if (lead != null) ...[lead, const SizedBox(width: 34 / 3)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (side == null)
                    Text(title, style: titleStyle)
                  else
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Text(title, style: titleStyle),
                          Text(side, style: valueStyle),
                        ],
                      ),
                    ),
                  if (below != null) Text(below, style: subtitleStyle),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              trailing!,
            ] else if (chevron && onTap != null) ...[
              const SizedBox(width: 12),
              const RiderChevron(),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

/// The thin row on white (menu page): a line icon, words, the arrow and a
/// line under it.
class RiderThinRow extends StatelessWidget {
  const RiderThinRow({
    super.key,
    required this.icon,
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
    this.last = false,
  });

  /// About 25 points wide, in 0xFF35383F.
  final Widget icon;
  final String title;
  final String? value;

  /// In place of the arrow: a switch.
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool last;

  static final titleStyle = moveraFont(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    letterSpacing: -.2,
    color: RiderLook.ink,
  );

  @override
  Widget build(BuildContext context) {
    final side = value;
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: RiderLook.side),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: last
                  ? null
                  : const Border(bottom: BorderSide(color: RiderLook.line)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 176 / 3),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  // A switch keeps its 48 points inside the row's height.
                  vertical: trailing == null ? 10 : 4,
                ),
                child: Row(
                  children: [
                    icon,
                    const SizedBox(width: 46 / 3),
                    Expanded(
                      child: side == null
                          ? Text(title, style: titleStyle)
                          : Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              children: [
                                Text(title, style: titleStyle),
                                Text(side, style: RiderRow.valueStyle),
                              ],
                            ),
                    ),
                    const SizedBox(width: 12),
                    trailing ?? const RiderChevron(),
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

/// A tile of the menu page: a drawing over one or two lines.
class RiderTile extends StatelessWidget {
  const RiderTile({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
  });

  final Widget icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: RiderGreyCard(
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 226 / 3),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 10),
              Text(
                label,
                style: moveraFont(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -.2,
                  color: RiderLook.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
