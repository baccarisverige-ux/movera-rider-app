import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Upcoming, Completed, Cancelled: the light grey round track with the
/// chosen one white in it (owner 2027-01-02, NEW-RIDER-DESIGN picture 14). The
/// track is 40 high and takes the tap 4 over and under it too. With large
/// text they stand one under the other.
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
  static const _over = 4.0;
  static const ground = Color(0xFFF4F5F7);
  static const _pillShadow = [
    BoxShadow(color: Color(0x171E222C), blurRadius: 7, offset: Offset(0, 2)),
  ];

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= _stackedFrom;
    return CustomPaint(
      painter: const _Track(),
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
              padding: const EdgeInsets.symmetric(
                horizontal: 3,
                vertical: _over + 3,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: on ? Colors.white : null,
                  borderRadius: BorderRadius.circular(17),
                  boxShadow: on ? _pillShadow : null,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 7, 6, 9),
                  // Whole at 320 wide too: a long word gets a little smaller.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: moveraFont(
                        fontSize: 14.5,
                        height: 18 / 14.5,
                        letterSpacing: 0,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                        color: on ? RiderLook.ink : RiderLook.muted,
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

class _Track extends CustomPainter {
  const _Track();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromLTRBR(
      0,
      RidesTabs._over,
      size.width,
      size.height - RidesTabs._over,
      const Radius.circular(20),
    ),
    Paint()..color = RidesTabs.ground,
  );

  @override
  bool shouldRepaint(_Track old) => false;
}
