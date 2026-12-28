import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';
import 'rider_marks.dart';
import 'rider_sky.dart';
import 'rider_sticker.dart';

/// The look of the pages about one trip (approved picture ov-trip.png):
/// details, receipt, help, the ride details sheet and the voucher sheet.
abstract final class RiderTripLook {
  /// Grey words on white and on the grey cards.
  static const muted = Color(0xFF5C656C);

  /// The words inside a grey card.
  static const cardWords = Color(0xFF3A414A);

  static const cardRadius = 20.0;

  /// The chosen one of several (a chip, a terminal): white with
  /// its blue line.
  static const chosen = Colors.white;

  /// A button that is still closed, on white and on a grey card.
  static const closed = Color(0xFFE9ECF2);
  static const closedOnCard = Color(0xFFE0E4EB);
  static const closedWords = Color(0xFF9AA1AD);

  static const red = Color(0xFFD93A2F);

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = RiderLook.ink,
    double? height,
    double? letterSpacing,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

/// The drawings of these pages that the kit's list does not have.
enum RiderTripDrawing {
  help('trip_help'),
  lostItems('lost_items'),
  trophy('trophy'),
  headset('headset'),
  driverCancelled('driver_cancelled'),
  paymentFailed('payment_failed'),
  warning('warning'),
  gift('gift_box'),
  telephone('telephone');

  const RiderTripDrawing(this._file);

  final String _file;

  String get asset => riderLookAsset(_file);
}

/// A drawing where an icon of [box] points stood: [size] big over its
/// middle, so nothing beside it moves.
class RiderDrawingSpot extends StatelessWidget {
  const RiderDrawingSpot(
    this.asset, {
    super.key,
    required this.box,
    required this.size,
  });

  final String asset;
  final Size box;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: box,
    child: OverflowBox(
      minWidth: 0,
      minHeight: 0,
      maxWidth: size,
      maxHeight: size,
      child: SvgPicture.asset(
        asset,
        width: size,
        height: size,
        excludeFromSemantics: true,
      ),
    ),
  );
}

/// The inside of a sheet from the bottom, on the kit's ground
/// ([riderSheetGround]) with the round corners of the app's own sheets.
class RiderSheetBody extends StatelessWidget {
  const RiderSheetBody({super.key, required this.child});

  static const radius = 28.0;

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: riderSheetGround(radius: radius),
    // Its own Material: a tap's ink shows on the ground, not under it.
    child: Material(type: MaterialType.transparency, child: child),
  );
}

enum RiderRoutePoint { pickup, stop, dropoff }

/// The green dot (pickup), the white one (a stop) and the red square
/// (drop-off), each with the black outline.
class RiderRouteMark extends StatelessWidget {
  const RiderRouteMark(this.point, {super.key});

  static const size = 12.0;

  final RiderRoutePoint point;

  @override
  Widget build(BuildContext context) {
    final square = point == RiderRoutePoint.dropoff;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: switch (point) {
          RiderRoutePoint.pickup => const Color(0xFF2F9E5B),
          RiderRoutePoint.stop => Colors.white,
          RiderRoutePoint.dropoff => const Color(0xFFF2705F),
        },
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(3) : null,
        border: Border.all(color: RiderLook.ink, width: square ? 2.5 : 3),
      ),
    );
  }
}

/// A rating star with the black outline: yellow when given, else white.
class RiderRatingStar extends StatelessWidget {
  const RiderRatingStar({super.key, required this.on, this.size = 26});

  final bool on;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Star(on));
}

class _Star extends CustomPainter {
  const _Star(this.on);

  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final star = Path()
      ..moveTo(12, 2.8)
      ..lineTo(14.85, 8.7)
      ..lineTo(21.3, 9.6)
      ..lineTo(16.6, 14.1)
      ..lineTo(17.75, 20.5)
      ..lineTo(12, 17.4)
      ..lineTo(6.25, 20.5)
      ..lineTo(7.4, 14.1)
      ..lineTo(2.7, 9.6)
      ..lineTo(9.15, 8.7)
      ..close();
    canvas
      ..drawPath(
        star,
        Paint()..color = on ? const Color(0xFFFFE27A) : Colors.white,
      )
      ..drawPath(
        star,
        Paint()
          ..color = RiderLook.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_Star old) => old.on != on;
}

/// The grey arrow at the end of a row on white, in the old icon's place.
class RiderRowArrow extends StatelessWidget {
  const RiderRowArrow({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 24,
    child: Center(child: RiderChevron(color: Color(0xFF8A909B))),
  );
}
