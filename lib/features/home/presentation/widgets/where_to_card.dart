import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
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

  /// Owner 2026-12-27 (APPROVED-home-3, "Ok"): a grey rounded box without
  /// a line, the small soft shadow under it; "Later" a clean white rounded
  /// square with our calendar. (Before, APPROVED-home-2: a white bar with a
  /// thin line, "Later" on the grey of the boxes.)
  static const Color fill = Color(0xFFEFEEF1);
  static const Color laterFill = AppColor.white;

  /// The corners of the box and of the "Later" square (measured on
  /// APPROVED-home-3: 27 and 20 px at 3 px per point).
  static const double corner = 9;
  static const double laterCorner = 6.5;

  /// The tap ripples keep the rounded corners.
  static const double _round = corner;

  static const Color _ink = RiderLook.ink;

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
    // The same corners at every text size, also when the box grows.
    final radius = BorderRadius.circular(ResSize.h * corner);
    return Container(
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
        // Layout only (transparent): no line.
        border: Border.all(color: Colors.transparent, width: 0.8),
        boxShadow: RiderLook.barShadow,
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
    );
  }

  Widget _words(BuildContext context, {required bool large}) {
    final text = TextWidget(
      text: destinationAddress == null
          ? context.l10n.whereTo
          : shortAddress(destinationAddress, maxLength: 28),
      color: _ink,
      fontSize: destinationAddress == null ? 16.5 : 12.5,
      fontWeight: fwSemiBold,
    );
    final row = Row(
      mainAxisSize: large ? MainAxisSize.min : MainAxisSize.max,
      children: [
        SizedBox.square(
          dimension: ResSize.h * 26,
          child: const Center(child: RiderSearchMark()),
        ),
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
    // APPROVED-home-3: 34 pt high in the 58 pt box, 70 pt wide.
    final pill = Container(
      key: const ValueKey('home-schedule-later-square'),
      height: large ? null : ResSize.h * 34,
      constraints: large ? BoxConstraints(minHeight: ResSize.h * 28.4) : null,
      padding: EdgeInsets.symmetric(
        horizontal: ResSize.w * 10.5,
        vertical: large ? 4 : 0,
      ),
      decoration: BoxDecoration(
        color: laterFill,
        borderRadius: BorderRadius.circular(ResSize.h * laterCorner),
        // Layout only, no line.
        border: Border.all(color: Colors.transparent, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LaterCalendarIcon(size: 14.5),
          const SizedBox(width: 6),
          TextWidget(
            text: context.l10n.later,
            color: _ink,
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
