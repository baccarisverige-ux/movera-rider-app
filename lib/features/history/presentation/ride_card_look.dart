import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The words on a ride's card.
TextStyle rideCardText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = RiderLook.ink,
  double? height,
}) => moveraFont(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: 0,
);

/// The design's own letters for a ride's words and price (14-aktivitet.png);
/// the pills, the tabs and the buttons stay in Inter ([rideCardText]).
TextStyle rideCardDisplay(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = RiderLook.ink,
  double? height,
  double spacing = 0,
}) => rideCardText(size, weight: weight, color: color, height: height).copyWith(
  fontFamily: 'Inter Display',
  fontFamilyFallback: const [moveraFontFamily],
  letterSpacing: spacing,
);

/// The app's large text.
bool rideCardLarge(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) >= 1.6;

/// A ride's white card with the silver edge and its soft shadow (owner
/// 2027-01-02, NEW-RIDER-DESIGN section 9).
class RideSilverCard extends StatelessWidget {
  const RideSilverCard({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  static const radius = 20.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(radius)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0F1E222C),
            blurRadius: 24,
            spreadRadius: -4,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: Color(0x081E222C),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: const _SilverEdge(radius),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(radius - 1),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: child),
          ),
        ),
      ),
    ),
  );
}

/// The silver edge: almost white, with two darker glints at its sides.
class _SilverEdge extends CustomPainter {
  const _SilverEdge(this.radius);

  final double radius;

  /// Degrees round the card from its top, and the colour there.
  static const _steps = [
    (0, 0xFFFFFFFF),
    (25, 0xFFFDFDFE),
    (52, 0xFFF1F2F5),
    (70, 0xFFE1E3E8),
    (79, 0xFFF7F8F9),
    (85, 0xFFDADDE2),
    (90, 0xFFE7E9EC),
    (95, 0xFFF5F7F8),
    (102, 0xFFFFFFFF),
    (205, 0xFFFFFFFF),
    (225, 0xFFFBFBFB),
    (245, 0xFFEFF1F3),
    (256, 0xFFDDE0E5),
    (262, 0xFFF8F8FA),
    (267, 0xFFD7DBE0),
    (272, 0xFFE8E9ED),
    (277, 0xFFF9FAFB),
    (284, 0xFFFFFFFF),
    (360, 0xFFFFFFFF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(.5), Radius.circular(radius - .5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..shader = SweepGradient(
          transform: const GradientRotation(-math.pi / 2),
          colors: [for (final (_, color) in _steps) Color(color)],
          stops: [for (final (at, _) in _steps) at / 360],
        ).createShader(box),
    );
  }

  @override
  bool shouldRepaint(_SilverEdge old) => old.radius != radius;
}

/// What happened to the ride ("Completed", "Ended early", "Cancelled ·
/// fee 50 kr"), or whether a booked ride has its driver.
class RideStatusPill extends StatelessWidget {
  const RideStatusPill({super.key, required this.ride});

  final Reservation ride;

  static const _green = (Color(0xFFE6F6EC), Color(0xFF1E7F4C));
  static const _red = (Color(0xFFFCE4E1), Color(0xFFA32A1E));
  static const _blue = (RiderLook.blueFill, Color(0xFF1B65C5));
  static const _plain = (RiderLook.card, RiderLook.heading);

  @override
  Widget build(BuildContext context) {
    final status = ReservationFormat.historyStatus(ride);
    final (fill, words) = status == null
        ? (ride.driverAssigned ? _blue : _plain)
        : ride.paymentFailed
        ? _red
        : ride.status == ReservationStatus.completed && !ride.endedEarly
        ? _green
        : _plain;
    return Container(
      key: status == null ? null : const ValueKey('history-status-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status ?? ReservationFormat.driverBadge(ride),
        style: rideCardText(
          12,
          weight: FontWeight.w600,
          color: words,
          height: 15 / 12,
        ),
      ),
    );
  }
}

/// The car, the ride's name with its day under it, and the price.
class RideCardHead extends StatelessWidget {
  const RideCardHead({super.key, required this.ride, this.pictureKey});

  final Reservation ride;
  final Key? pictureKey;

  static final _nameStyle = rideCardDisplay(
    16,
    weight: FontWeight.w600,
    height: 19 / 16,
    spacing: -.2,
  );

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The car stands a little higher than the name.
        Transform.translate(
          offset: const Offset(-3, -4),
          child: SizedBox(
            width: 58,
            height: 36,
            child: Image.asset(
              RidePicture.v38AssetFor(ride.categoryId),
              key: pictureKey,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(
                Icons.directions_car_filled_rounded,
                color: RiderLook.muted,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The price stands under the name when both do not fit.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  Text(rideNameFor(ride.categoryName), style: _nameStyle),
                  Text(ReservationFormat.price(ride), style: _nameStyle),
                ],
              ),
              Text(
                ReservationFormat.historyWhen(ride),
                style: rideCardDisplay(
                  13,
                  color: RiderLook.muted,
                  height: 16 / 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The ride's pickup (a ring) and drop-off (a square) with the line between
/// them. Heard as one line, as before.
class RideCardWay extends StatelessWidget {
  const RideCardWay({super.key, required this.ride, this.more = false});

  final Reservation ride;

  /// The open card: long addresses get more room.
  final bool more;

  static final style = rideCardDisplay(
    14.5,
    weight: FontWeight.w500,
    color: const Color(0xFF2A2C31),
    height: 18 / 14.5,
    spacing: -.1,
  );

  @override
  Widget build(BuildContext context) {
    final from = ride.pickup.label, to = ride.destination.label;
    final lines = rideCardLarge(context)
        ? 8
        : more
        ? 4
        : 2;
    Widget place(String label) => Text(
      label,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final line = MediaQuery.textScalerOf(context).scale(14.5) * 18 / 14.5;
    return Semantics(
      label: '$from → $to',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomPaint(
            painter: _WayMark(line, start: true),
            child: Padding(
              padding: const EdgeInsets.only(left: 26, bottom: 10),
              child: place(from),
            ),
          ),
          CustomPaint(
            painter: _WayMark(line, start: false),
            child: Padding(
              padding: const EdgeInsets.only(left: 26),
              child: place(to),
            ),
          ),
        ],
      ),
    );
  }
}

/// The ring beside the pickup's first line, with the line on to the
/// drop-off; or the drop-off's square.
class _WayMark extends CustomPainter {
  const _WayMark(this.line, {required this.start});

  /// The height of one line of text.
  final double line;
  final bool start;

  static const _ink = Color(0xFF3D3F44);

  @override
  void paint(Canvas canvas, Size size) {
    final middle = line / 2;
    if (!start) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(4, middle - 1, 8, 8),
          const Radius.circular(2.2),
        ),
        Paint()..color = _ink,
      );
      return;
    }
    canvas.drawCircle(
      Offset(8, middle),
      4,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(8, middle + 6.5),
      Offset(8, size.height + middle - 4.5),
      Paint()
        ..color = const Color(0xFFC9CDD3)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_WayMark old) => old.line != line || old.start != start;
}

/// The lines of every ride's card: the head, a thin line, the way, [under]
/// it, and what happened with [trailing] at the right.
class RideCardLines extends StatelessWidget {
  const RideCardLines({
    super.key,
    required this.ride,
    this.more = false,
    this.pictureKey,
    this.under,
    this.trailing,
  });

  final Reservation ride;
  final bool more;
  final Key? pictureKey;
  final Widget? under;
  final Widget? trailing;

  /// From the card's edge (1 of it is the edge's own line).
  static const side = 17.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(side, 18, side, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RideCardHead(ride: ride, pictureKey: pictureKey),
            const Padding(
              padding: EdgeInsets.only(top: 11, bottom: 13),
              child: ColoredBox(
                color: Color(0xFFF1F2F4),
                child: SizedBox(height: 1),
              ),
            ),
            RideCardWay(ride: ride, more: more),
            ?under,
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(side, 4, 1.5, 5),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  heightFactor: 1,
                  child: RideStatusPill(ride: ride),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    ],
  );
}
