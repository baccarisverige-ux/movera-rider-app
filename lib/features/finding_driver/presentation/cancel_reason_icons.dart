import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The drawings of the cancel sheet's reasons (owner 2026-12-24, in the room
/// of the thin icons before them: [size] x [size]).
class CancelReasonIcon extends StatelessWidget {
  const CancelReasonIcon(this.code, {super.key, this.inBox = false});

  /// The contract's reason code; an unknown one gets the speech bubble.
  final String code;

  /// In the box that offers the change: a bit larger.
  final bool inBox;

  static const double size = 27;
  static const ink = RiderLook.ink;

  static String _asset(String code) => switch (code) {
    'pickup_incorrect' => RiderSticker.pin.asset,
    'wait_too_long' => RiderSticker.clock.asset,
    'wrong_ride_option' => RiderSticker.car.asset,
    'requested_by_mistake' => RiderDrawing.hand.asset,
    'destination_change' => RiderDrawing.flag.asset,
    'plans_changed' => RiderDrawing.calendar.asset,
    'driver_not_suitable' => RiderDrawing.driverSad.asset,
    _ => RiderSticker.chat.asset,
  };

  @override
  Widget build(BuildContext context) =>
      RiderIconSpot(_asset(code), box: size, size: inBox ? 34 : 29);
}

/// The check of the chosen reason.
class CancelReasonCheck extends StatelessWidget {
  const CancelReasonCheck({super.key});

  static const width = 9.8;

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(width, 8.2), painter: _CheckPainter());
}

/// The flash of the upgrade offer.
class CancelBolt extends StatelessWidget {
  const CancelBolt({super.key});

  @override
  Widget build(BuildContext context) => RiderIconSpot(
    RiderDrawing.bolt.asset,
    box: CancelReasonIcon.size,
    size: 34,
  );
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0.9, 4.5)
      ..lineTo(3.6, 7.3)
      ..lineTo(8.9, 0.9),
    Paint()
      ..color = CancelReasonIcon.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  @override
  bool shouldRepaint(_CheckPainter old) => false;
}
