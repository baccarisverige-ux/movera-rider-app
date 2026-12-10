import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// What stands next to the car in a ride row (owner round 2).
///
/// NEW-CATEGORIES: [bolt] is Premium Electric's black lightning sign; [paw],
/// [babySeat] and [bolt] draw the v39 black signs top right of the car.
enum RideExtra {
  none,
  priority,
  charger,
  paw,
  babySeat,
  icon,
  bolt,
  wheelchair,
  box,
  van,
}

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
    // COMBINED-TEST (owner after the combined shots, mockup v36): every
    // new row is the Movera car at the same size and place; the type is
    // told by a small black sign (or the pink panel for Women for women).
    'women_for_women': '$v38Dir/car_women_movera.webp',
    'women': '$v38Dir/car_women_movera.webp',
    'wheelchair': v38Neutral,
    'courier': v38Neutral,
    'delivery': v38Neutral,
    'transport': v38Neutral,
  };

  static String v38AssetFor(String rideId, [String? imageKey]) =>
      v38ById[rideId] ?? v38ById[imageKey] ?? v38Neutral;

  /// v38: the car (and its badge) drawn at 0.84.
  /// Exact-v2 mockup: the car 59 pt wide (68 x 0.868), centred in a 65 pt
  /// box (x 30..89 in the row).
  static const double v38Scale = 59 / 68;

  static const double width = 65;
  static const double height = 46;

  /// Types drawn as the van.
  static const _vanIds = {'xl', 'van'};

  /// NEW-CATEGORIES (plan/NEWCAT-STEPS-S1.md G): types with nothing beside
  /// the car: every type with its own v38 photo (the photo tells the type:
  /// wheelchair, women, courier, transport...), so a new row the server
  /// sends with any glyph never gets a stray icon. Types with a sign are
  /// matched first in [extraFor].
  static final Set<String> _plainIds = v38ById.keys.toSet();

  /// NEW-CATEGORIES ASSETS-1: the small black signs (mockup v36), 3x PNGs.
  static const v39Dir = 'assets/images/rides/v39';
  static const signSeat = '$v39Dir/sign_seat.png';
  static const signPaw = '$v39Dir/sign_paw.png';
  static const signBolt = '$v39Dir/sign_bolt.png';
  static const signWheelchair = '$v39Dir/sign_wheelchair.png';
  static const signBox = '$v39Dir/sign_box.png';
  static const signVan = '$v39Dir/sign_van.png';

  /// The v39 sign of [extra] and its spoken label, or null.
  static (String, String)? signFor(RideExtra extra) => switch (extra) {
    RideExtra.babySeat => (signSeat, L10n.current.rideSignSeatLabel),
    RideExtra.paw => (signPaw, L10n.current.rideSignPawLabel),
    RideExtra.bolt => (signBolt, L10n.current.rideSignBoltLabel),
    RideExtra.wheelchair => (
      signWheelchair,
      L10n.current.rideSignWheelchairLabel,
    ),
    RideExtra.box => (signBox, L10n.current.rideSignBoxLabel),
    RideExtra.van => (signVan, L10n.current.rideSignVanLabel),
    _ => null,
  };

  /// The sign's size: about 14 pt as drawn (mockup v36), at [v38Scale].
  static const double signSize = 20;

  static bool isVan(String rideId, String? glyph) =>
      _vanIds.contains(rideId) || glyph == 'van' || glyph == 'wheelchair';

  /// Premium's car is drawn about 12 % longer, never taller.
  static bool isLong(String rideId) => rideId == 'premium';

  static RideExtra extraFor(String rideId, String? glyph) {
    switch (rideId) {
      case 'priority':
        return RideExtra.priority;
      case 'premium_electric':
        // NEW-CATEGORIES: the black lightning sign (v36).
        return RideExtra.bolt;
      case 'electric':
        // v38: the electric car picture has its charger.
        return RideExtra.none;
      case 'pet':
        return RideExtra.paw;
      case 'kids':
      case 'child_seat':
        return RideExtra.babySeat;
      case 'wheelchair':
        return RideExtra.wheelchair;
      case 'courier':
      case 'delivery':
        return RideExtra.box;
      case 'transport':
        return RideExtra.van;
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
    const carHeight = 34.0;
    final extra = extraFor(rideId, glyph);
    final sign = signFor(extra);
    // v38: decoded at the drawn size only.
    final cacheWidth = (carWidth * MediaQuery.devicePixelRatioOf(context))
        .round();
    return SizedBox(
      width: width,
      height: height,
      child: Transform.scale(
        scale: v38Scale,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // A soft shadow on the ground under the car.
            Positioned(
              right: carWidth * 0.08,
              bottom: 3,
              child: IgnorePointer(
                child: CustomPaint(
                  size: Size(carWidth * 0.84, 6),
                  painter: _GroundShadow(),
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 5,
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
            if (sign != null)
              // NEW-CATEGORIES (v36): the black sign top right of the car,
              // read aloud by the screen reader.
              // COMBINED-TEST (mockup v36): past the roof's end, its top
              // a little above the roof, never on the car.
              Positioned(
                right: -9,
                top: (height - 5 - carHeight) - 19,
                width: signSize,
                height: signSize,
                child: KeyedSubtree(
                  key: ValueKey('ride-extra-${extra.name}'),
                  child: Semantics(
                    label: sign.$2,
                    image: true,
                    child: Image.asset(
                      sign.$1,
                      key: ValueKey('ride-sign-${sign.$1}'),
                      excludeFromSemantics: true,
                      width: signSize,
                      height: signSize,
                      filterQuality: FilterQuality.high,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              )
            else if (extra != RideExtra.none)
              Positioned(
                left: 0,
                bottom: 4,
                child: KeyedSubtree(
                  key: ValueKey('ride-extra-${extra.name}'),
                  child: _extra(extra),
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
      case RideExtra.bolt:
      case RideExtra.wheelchair:
      case RideExtra.box:
      case RideExtra.van:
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
