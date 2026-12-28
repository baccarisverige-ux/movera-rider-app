import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/saved_places_row.dart'
    show placeLabelFor;
import 'package:movera_rider/features/saved_places/presentation/saved_places_style.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// One kind of place with its drawing: on the New place page and in Home's
/// "What place do you want to save?" (approved 2026-12-24).
class PlaceTypeChip extends StatelessWidget {
  const PlaceTypeChip({
    super.key,
    required this.type,
    required this.onTap,
    this.chosen = false,
  });

  /// The seven kinds, in the order both places show them.
  static const types = <String>[
    'gym',
    'mall',
    'school',
    'airport',
    'family',
    'restaurant',
    'other',
  ];

  final String type;
  final VoidCallback onTap;
  final bool chosen;

  static String _drawingOf(String type) => switch (type) {
    'gym' => RiderDrawing.gym.asset,
    'mall' => RiderDrawing.mall.asset,
    'school' => RiderDrawing.school.asset,
    'airport' => RiderDrawing.airport.asset,
    'family' => RiderSticker.people.asset,
    'restaurant' => RiderDrawing.fork.asset,
    _ => RiderSticker.pin.asset,
  };

  @override
  Widget build(BuildContext context) => Semantics(
    selected: chosen,
    button: true,
    child: Material(
      color: Colors.white,
      shape: StadiumBorder(
        side: chosen
            ? const BorderSide(color: RiderLook.blue, width: 2)
            : const BorderSide(color: RiderLook.fieldFrame),
      ),
      child: InkWell(
        key: ValueKey('place-type-$type'),
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RiderIconSpot(_drawingOf(type), box: 20, size: 27),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  placeLabelFor(type),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SpStyle.text(
                    size: 14,
                    weight: FontWeight.w500,
                    color: RiderLook.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
