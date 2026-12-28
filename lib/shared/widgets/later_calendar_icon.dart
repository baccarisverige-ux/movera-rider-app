import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/core/constants/appassets.dart';

/// The "book later" calendar (owner 2026-12-22, plan job 12), [size] pt in
/// the middle of a [box] pt square, so the texts beside it stay in place.
class LaterCalendarIcon extends StatelessWidget {
  const LaterCalendarIcon({
    super.key,
    required this.size,
    double? box,
    this.tint = color,
  }) : box = box ?? size;

  static const Color color = Color(0xFF0B0B0B);

  final double size;
  final double box;

  /// White on a black chip.
  final Color tint;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: box,
    child: Center(
      child: SvgPicture.asset(
        AppAssets.calendarOwner,
        width: size,
        height: size,
        excludeFromSemantics: true,
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      ),
    ),
  );
}
