import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

/// The calm rows of Pay in car, Payment and Wallet (owner 2027-01-02,
/// NEW-RIDER-DESIGN sections 6 and 7): on white without a box, 60 points
/// high, a light line between them that starts at the words.
abstract final class RiderCalmLook {
  static const ink = Color(0xFF17181B);

  /// The app's grey, a shade darker than the picture's: small words must
  /// stand out enough from the white (the contrast test).
  static const grey = RiderLook.muted;
  static const line = Color(0xFFECEDF0);
  static const blue = Color(0xFF1D63D1);
  static const switchOff = Color(0xFFE6E7EA);

  /// The rows stand this far from the screen's edges.
  static const side = 21.0;

  /// The room of the mark, before the words.
  static const lead = 57.0;
  static const rowHeight = 60.0;

  static final title = moveraFont(
    fontSize: 16.3,
    height: 20 / 16.3,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    color: ink,
  ).copyWith(leadingDistribution: TextLeadingDistribution.even);
  static final subtitle = moveraFont(
    fontSize: 13.8,
    height: 18 / 13.8,
    letterSpacing: 0,
    color: grey,
  ).copyWith(leadingDistribution: TextLeadingDistribution.even);

  /// The grey words over a group of rows.
  static final group = moveraFont(
    fontSize: 15,
    height: 19 / 15,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    color: const Color(0xFF5B6068),
  ).copyWith(leadingDistribution: TextLeadingDistribution.even);
}

/// Rows under each other with the line between them, not under the last.
class RiderCalmRows extends StatelessWidget {
  const RiderCalmRows({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: RiderCalmLook.side,
      vertical: 1,
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in children.indexed)
            if (i == children.length - 1)
              row
            else
              // In the row's own 60 points.
              Stack(
                children: [
                  row,
                  const PositionedDirectional(
                    start: RiderCalmLook.lead,
                    end: 0,
                    bottom: 0,
                    child: ColoredBox(
                      color: RiderCalmLook.line,
                      child: SizedBox(height: 1),
                    ),
                  ),
                ],
              ),
        ],
      ),
    ),
  );
}

/// One row: the mark in the middle of its room, the words, and what stands
/// at the end. It grows with large text.
class RiderCalmRow extends StatelessWidget {
  const RiderCalmRow({
    super.key,
    this.leading,
    required this.children,
    this.trailing,
    this.onTap,
    this.end = 15,
  });

  /// A row with one line of words and the arrow.
  RiderCalmRow.link({
    super.key,
    this.leading,
    required String title,
    required this.onTap,
  }) : children = [Text(title, style: RiderCalmLook.title)],
       trailing = const RiderCalmChevron(),
       end = 16;

  final Widget? leading;
  final List<Widget> children;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// The room after [trailing].
  final double end;

  @override
  Widget build(BuildContext context) {
    final lead = leading;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: RiderCalmLook.rowHeight),
      child: Padding(
        padding: EdgeInsetsDirectional.only(end: end, top: 6, bottom: 6),
        child: Row(
          children: [
            SizedBox(
              width: lead == null ? 0 : RiderCalmLook.lead,
              child: lead == null ? null : Center(child: lead),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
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

/// The arrow of a calm row.
class RiderCalmChevron extends StatelessWidget {
  const RiderCalmChevron({super.key});

  @override
  Widget build(BuildContext context) =>
      const RiderChevron(size: 16, color: RiderCalmLook.ink, width: 2.6);
}

/// The blue circle with the check of the chosen row, 22 points.
class RiderCalmCheck extends StatelessWidget {
  const RiderCalmCheck({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 22,
    child: OverflowBox(
      maxWidth: 24,
      maxHeight: 24,
      child: RiderBlueCheck(size: 24, color: Color(0xFF2F7BDD)),
    ),
  );
}

/// The grey words over a group of rows ("Payment methods").
class RiderCalmHeading extends StatelessWidget {
  const RiderCalmHeading(this.text, {super.key, this.top = 16});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, top, 20, 8),
    child: Text(text, style: RiderCalmLook.group),
  );
}
