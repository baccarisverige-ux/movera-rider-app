import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Upcoming, Completed, Cancelled: the light grey round track with the
/// chosen one white. With large text they stand one under the other.
class RidesTabs extends StatelessWidget {
  const RidesTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  static const _stackedFrom = 1.6;

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= _stackedFrom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final (i, l) in labels.indexed) _tab(i, l)],
            )
          : Row(
              children: [
                for (final (i, l) in labels.indexed)
                  Expanded(child: _tab(i, l)),
              ],
            ),
    );
  }

  Widget _tab(int index, String label) {
    final on = index == selected;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelected(index),
          child: ConstrainedBox(
            // The whole track takes the tap; the white part is a little
            // smaller.
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(10 / 3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: on ? Colors.white : null,
                  borderRadius: BorderRadius.circular(21),
                  boxShadow: on
                      ? const [
                          BoxShadow(
                            color: RiderLook.cardShadow,
                            blurRadius: 16 / 3,
                            offset: Offset(0, 4 / 3),
                          ),
                        ]
                      : null,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  // Whole at 320 wide too: a long word gets a little smaller.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: moveraFont(
                        fontSize: 15,
                        letterSpacing: 0,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                        color: on ? RiderLook.ink : RiderLook.heading,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
