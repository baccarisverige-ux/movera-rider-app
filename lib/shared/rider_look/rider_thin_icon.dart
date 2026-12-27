import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A thin line icon of the app (owner 2026-12-27, APPROVED-plan-your-ride):
/// [size] pt in a [room] pt square, painted over the free space around it
/// like [RiderStickerInRoom], so the words beside it stay in place. One
/// ink: the dark of the Home cards' house.
class RiderThinIcon extends StatelessWidget {
  const RiderThinIcon(
    this.asset, {
    super.key,
    this.room = 16,
    this.size = 19.2,
    this.color = ink,
  });

  /// The ink of the line icons (the house of the Home cards).
  static const Color ink = Color(0xFF15161A);

  final String asset;
  final double room;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: room,
    child: OverflowBox(
      maxWidth: size,
      maxHeight: size,
      child: SvgPicture.asset(
        asset,
        width: size,
        height: size,
        excludeFromSemantics: true,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      ),
    ),
  );
}
