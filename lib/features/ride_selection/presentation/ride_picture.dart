import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// What stands next to the car in a ride row (owner round 2).
enum RideExtra { none, priority, charger, paw, babySeat, icon }

/// The picture of a ride row, like the other ride apps: the same white car
/// for every type, the white van for the big ones, a slightly longer car for
/// Premium, and a small thing beside it that tells the type apart (a speed
/// gauge for Priority, a charger for Electric, a paw for Pet, a baby seat
/// for the child seat). Economy, Comfort and XL have nothing beside them.
class RidePicture extends StatelessWidget {
  const RidePicture({
    super.key,
    required this.rideId,
    this.glyph,
    this.glyphIcon,
    this.imageKey,
    this.centred = false,
  });

  /// The catalog's image key (v38: a second way to the picture).
  final String? imageKey;

  final String rideId;

  /// The catalog's glyph key, for types the app has no rule for.
  final String? glyph;

  /// The icon a glyph key draws ([glyph] other than the known extras).
  final IconData? glyphIcon;

  static const car = 'assets/images/rides/car_white.webp';
  static const van = 'assets/images/rides/van_white.webp';
  static const charger = 'assets/images/rides/charger.svg';
  static const babySeat = 'assets/images/rides/baby_seat.svg';

  /// RIDER-CHOOSE-RIDE-V38: the owner's car pictures, by category id, then
  /// by the catalog's image key; anything else gets the neutral car.
  static const v38Dir = 'assets/images/rides/v38';
  static const v38Neutral = '$v38Dir/car_economy.webp';
  static const v38ById = <String, String>{
    'economy': v38Neutral,
    'movera': v38Neutral,
    'priority': v38Neutral,
    'pet': v38Neutral,
    'kids': v38Neutral,
    'child_seat': v38Neutral,
    'comfort': '$v38Dir/car_comfort.webp',
    'premium': '$v38Dir/car_premium.webp',
    'business': '$v38Dir/car_premium.webp',
    'premium_electric': '$v38Dir/car_premium.webp',
    'electric': '$v38Dir/car_electric.webp',
    'xl': '$v38Dir/car_xl.webp',
    'van': '$v38Dir/car_xl.webp',
    'women_for_women': '$v38Dir/car_women.webp',
    'women': '$v38Dir/car_women.webp',
    'wheelchair': '$v38Dir/car_wheelchair.webp',
    'courier': '$v38Dir/car_courier.webp',
    'delivery': '$v38Dir/car_courier.webp',
    'transport': '$v38Dir/car_transport.webp',
  };

  static String v38AssetFor(String rideId, [String? imageKey]) =>
      v38ById[rideId] ?? v38ById[imageKey] ?? v38Neutral;

  /// v38: the car (and its badge) drawn at 0.84.
  /// Exact-v2 mockup: the car 59 pt wide (68 x 0.868), centred in a 65 pt
  /// box (x 30..89 in the row).
  static const double v38Scale = 59 / 68;

  /// New rider design (owner 2027-01-02, Choose a ride): the car 64 pt wide,
  /// every car's middle on the box's middle.
  final bool centred;
  static const double _centredScale = 64 / 68;

  /// Owner 2026-12-10: the signs on the car pictures are off.
  static const bool v38SignsOnCar = false;

  /// Height / width of the pictures drawn taller than 68 x 34 (owner
  /// 2026-12-10, the full-width vans).
  static const _v38Tall = {
    '$v38Dir/car_xl.webp': 456 / 720,
    '$v38Dir/car_wheelchair.webp': 459 / 720,
  };

  static const double width = 65;
  static const double height = 46;

  /// Types drawn as the van.
  static const _vanIds = {'xl', 'van', 'wheelchair'};

  /// Types with nothing beside the car.
  static const _plainIds = {'economy', 'comfort', 'xl', 'premium', 'van'};

  static bool isVan(String rideId, String? glyph) =>
      _vanIds.contains(rideId) || glyph == 'van' || glyph == 'wheelchair';

  /// Premium's car is drawn about 12 % longer, never taller.
  static bool isLong(String rideId) => rideId == 'premium';

  static RideExtra extraFor(String rideId, String? glyph) {
    switch (rideId) {
      case 'priority':
      case 'premium_electric':
        return RideExtra.priority;
      case 'electric':
        // v38: the electric car picture has its charger.
        return RideExtra.none;
      case 'pet':
        return RideExtra.paw;
      case 'kids':
      case 'child_seat':
        return RideExtra.babySeat;
    }
    if (_plainIds.contains(rideId)) return RideExtra.none;
    switch (glyph) {
      case null:
      case 'car':
      case 'van':
        return RideExtra.none;
      case 'bolt':
        return RideExtra.charger;
      case 'pets':
        return RideExtra.paw;
      case 'child':
        return RideExtra.babySeat;
      default:
        return RideExtra.icon;
    }
  }

  @override
  Widget build(BuildContext context) {
    final asset = v38AssetFor(rideId, imageKey);
    const carWidth = 68.0;
    // Owner 2026-12-10 ("XL car looks small", "Wheelchair bigger too"):
    // the XL and Wheelchair vans fill the full width like the sedans, so
    // their box is as tall as the picture at that width; every other car
    // keeps 68 x 34.
    final carHeight = carWidth * (_v38Tall[asset] ?? 34 / carWidth);
    final foot = centred ? (height - carHeight) / 2 : 5.0;
    final extra = extraFor(rideId, glyph);
    // v38: decoded at the drawn size only.
    final cacheWidth = (carWidth * MediaQuery.devicePixelRatioOf(context))
        .round();
    return SizedBox(
      width: width,
      height: height,
      child: Transform.scale(
        scale: centred ? _centredScale : v38Scale,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // A soft shadow on the ground under the car.
            Positioned(
              right: carWidth * 0.08,
              bottom: foot - 2,
              child: IgnorePointer(
                child: CustomPaint(
                  size: Size(carWidth * 0.84, 6),
                  painter: _GroundShadow(),
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: foot,
              width: carWidth,
              height: carHeight,
              child: Image.asset(
                asset,
                key: ValueKey('ride-picture-$asset'),
                cacheWidth: cacheWidth,
                excludeFromSemantics: true,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.directions_car_filled_rounded,
                  color: Color(0xFF9AA4AA),
                  size: 30,
                ),
              ),
            ),
            // Owner 2026-12-10 (mockup): every sign sits at the car box's
            // top-right corner, slightly over the car's edge, all in the
            // same 22 pt box (the Priority lightning's size).
            // Owner 2026-12-10 (new rule, mockup): no sign on or beside any
            // car; Priority, Business, Pet and Wheelchair show a small icon
            // on the name line instead (select_ride_tiles.dart). The car
            // signs are kept behind [v38SignsOnCar] (Rule 21).
            if (v38SignsOnCar && extra != RideExtra.none)
              Positioned(
                right: -4,
                bottom: 5 + carHeight - 14,
                width: 22,
                height: 22,
                child: KeyedSubtree(
                  key: ValueKey('ride-extra-${extra.name}'),
                  child: FittedBox(child: _extra(extra)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _extra(RideExtra extra) {
    const ink = Color(0xFF1D252C);
    switch (extra) {
      case RideExtra.priority:
        // v38: a lightning badge.
        return const Icon(Icons.bolt_rounded, size: 22, color: ink);
      case RideExtra.paw:
        return const Icon(
          Icons.pets_rounded,
          size: 17,
          color: Color(0xFF111111),
        );
      case RideExtra.charger:
        return SvgPicture.asset(charger, width: 16, height: 23);
      case RideExtra.babySeat:
        return SvgPicture.asset(babySeat, width: 24, height: 19);
      case RideExtra.icon:
        return Icon(
          glyphIcon ?? Icons.directions_car_rounded,
          size: 17,
          color: ink,
        );
      case RideExtra.none:
        return const SizedBox.shrink();
    }
  }
}

class _GroundShadow extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x22000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    canvas.drawOval(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
