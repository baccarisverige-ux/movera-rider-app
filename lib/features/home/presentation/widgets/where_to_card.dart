import 'package:flutter/material.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/features/home/presentation/widgets/short_address.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The "Where to? / Later" card on Home's collapsed sheet.
class WhereToCard extends StatelessWidget {
  const WhereToCard({
    super.key,
    required this.destinationAddress,
    required this.onDestinationTap,
    required this.onOpenSchedule,
  });

  static const Color _premiumInk = Color(0xFF1D252C);

  /// The grey behind the selected tab, measured on the iPhone.
  static const Color fill = Color(0xFFEAEAEB);

  /// The thin white line of the tab bar, and a light grey line inside it.
  static const Color outline = AppColor.white;
  static const Color inline = Color(0xFFE3E3E3);

  /// More than half of any height: always fully round ends.
  static const double _round = 999;

  /// Owner 2026-12-10 (option 3): "Where to?" and its icon in pure black.
  static const Color _whereToInk = Color(0xFF000000);

  final String? destinationAddress;
  final VoidCallback onDestinationTap;
  final VoidCallback onOpenSchedule;

  /// Row L-WHERE-TO-LARGE-TEXT: from this text size (the app's large
  /// text) the box grows with its words and "Later" goes under them when it
  /// does not fit beside them. Below it the box is exactly as before.
  static const double largeTextFrom = 1.6;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) >= largeTextFrom;
    // Owner 2026-12-22 (decision 97): the flat grey of the selected Home
    // button in the tab bar and round ends. Decisions 103 to 108: the tab
    // bar's thin white line outside, a light grey line inside it and a very
    // soft shadow. The lines are painted over the bar, so the layout stays
    // exactly as before.
    // A grown box keeps the ends of the 58 pt box (radius 29): a box made
    // round over its whole height would cut "Later" under the words.
    final radius = large
        ? BorderRadius.circular(ResSize.h * 29)
        : BorderRadius.circular(_round);
    return CustomPaint(
      foregroundPainter: _WhereToEdge(large ? ResSize.h * 29 : null),
      child: Container(
        height: large ? null : ResSize.h * 58,
        constraints: large ? BoxConstraints(minHeight: ResSize.h * 58) : null,
        width: double.infinity,
        padding: large
            ? EdgeInsets.fromLTRB(
                ResSize.w * 4,
                ResSize.h * 4,
                ResSize.w * 12,
                ResSize.h * 4,
              )
            : EdgeInsets.fromLTRB(ResSize.w * 4, 0, ResSize.w * 12, 0),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: radius,
          // Was a 0.8 #E8EDEF border: kept as layout only (transparent), the
          // outline is painted by [_WhereToEdge].
          border: Border.all(color: Colors.transparent, width: 0.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0B000000),
              blurRadius: 8.4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: large
            // Large text: the words take the room they need; "Later" stays
            // beside them when both fit on the line, else it goes under.
            ? Align(
                alignment: Alignment.centerLeft,
                heightFactor: 1,
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: ResSize.h * 4,
                    children: [
                      _words(context, large: true),
                      // Under the words it starts where the search icon
                      // does, inside the round corner.
                      Padding(
                        padding: EdgeInsets.only(left: ResSize.w * 13),
                        child: _later(context, large: true),
                      ),
                    ],
                  ),
                ),
              )
            : Row(
                // UI-3: stretch both tap targets to the card's full height.
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _words(context, large: false)),
                  _later(context, large: false),
                ],
              ),
      ),
    );
  }

  Widget _words(BuildContext context, {required bool large}) {
    final text = TextWidget(
      text: destinationAddress == null
          ? context.l10n.whereTo
          : shortAddress(destinationAddress, maxLength: 28),
      color: _whereToInk,
      fontSize: destinationAddress == null ? 16.5 : 12.5,
      fontWeight: fwSemiBold,
    );
    final row = Row(
      mainAxisSize: large ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Icon(Icons.search_rounded, size: ResSize.h * 26, color: _whereToInk),
        12.width,
        if (large) Flexible(child: text) else Expanded(child: text),
      ],
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('home-where-to'),
        onTap: onDestinationTap,
        borderRadius: BorderRadius.circular(_round),
        child: Semantics(
          button: true,
          excludeSemantics: true,
          label: destinationAddress == null
              ? context.l10n.whereTo
              : context.l10n.destinationLabel(
                  shortAddress(destinationAddress, maxLength: 28),
                ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: ResSize.w * 13),
            child: large
                ? ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: row,
                  )
                : row,
          ),
        ),
      ),
    );
  }

  Widget _later(BuildContext context, {required bool large}) {
    final pill = Container(
      height: large ? null : ResSize.h * 28.4,
      constraints: large ? BoxConstraints(minHeight: ResSize.h * 28.4) : null,
      padding: EdgeInsets.symmetric(
        horizontal: ResSize.w * 8,
        vertical: large ? 4 : 0,
      ),
      decoration: BoxDecoration(
        color: AppColor.white,
        borderRadius: BorderRadius.circular(_round),
        // Layout only, no line on the grey.
        border: Border.all(color: Colors.transparent, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LaterCalendarIcon(size: 14.5),
          const SizedBox(width: 6),
          TextWidget(
            text: context.l10n.later,
            color: _premiumInk,
            fontSize: 9.2,
            fontWeight: fwSemiBold,
          ),
        ],
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('home-schedule-later'),
        onTap: onOpenSchedule,
        borderRadius: BorderRadius.circular(_round),
        child: Semantics(
          button: true,
          excludeSemantics: true,
          label: context.l10n.scheduleForLater,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: large
                ? Center(widthFactor: 1, heightFactor: 1, child: pill)
                : Center(child: pill),
          ),
        ),
      ),
    );
  }
}

/// The bar's two thin lines: white outside, light grey just inside it.
class _WhereToEdge extends CustomPainter {
  const _WhereToEdge(this.radius);

  /// Null: fully round ends (half the height), as always below large text.
  final double? radius;

  static const double _white = 1;
  static const double _grey = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final bar = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius ?? size.shortestSide / 2),
    );
    final pen = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawRRect(
        bar.deflate(_white + _grey / 2),
        Paint.from(pen)
          ..strokeWidth = _grey
          ..color = WhereToCard.inline,
      )
      ..drawRRect(
        bar.deflate(_white / 2),
        pen
          ..strokeWidth = _white
          ..color = WhereToCard.outline,
      );
  }

  @override
  bool shouldRepaint(_WhereToEdge oldDelegate) => oldDelegate.radius != radius;
}
