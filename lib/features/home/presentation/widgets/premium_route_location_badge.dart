import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// The location pin used on the "Plan your ride" route picker.
class PremiumRouteLocationBadge extends StatelessWidget {
  const PremiumRouteLocationBadge({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.25),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, RiderLook.menuSkyEnd],
        ),
        border: Border.all(color: const Color(0xFFDCE6F2), width: 0.7),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A0D1A20),
            blurRadius: 7,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: RiderStickerIcon(RiderSticker.pin, size: size * .74),
      ),
    ),
  );
}

/// Result of the map-based pickup/destination picker opened from Home.
class PickupMapResult {
  const PickupMapResult({
    required this.address,
    required this.position,
    this.isFallback = false,
  });
  final String address;
  final LatLng position;

  /// True when [position] is a default map point, not the rider's location
  /// or a place they chose: Set location must not confirm it as is.
  final bool isFallback;
}
