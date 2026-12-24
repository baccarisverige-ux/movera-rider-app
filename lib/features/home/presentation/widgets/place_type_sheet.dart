import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Home's "What place do you want to save?" sheet (Add place): one chip
/// per place type; a tap answers the type ([onPick]).
class PlaceTypeSheet extends StatelessWidget {
  const PlaceTypeSheet({
    super.key,
    required this.types,
    required this.label,
    required this.icon,
    required this.onPick,
  });

  final List<String> types;
  final String Function(String type) label;
  final IconData Function(String type) icon;
  final ValueChanged<String> onPick;

  static const Color _ink = Color(0xFF1D252C);
  static const Color _accent = Color(0xFF2D5878);

  @override
  Widget build(BuildContext context) {
    return PointerInterceptor(
      child: Container(
        padding: EdgeInsets.fromLTRB(
          ResSize.w * 18,
          ResSize.h * 12,
          ResSize.w * 18,
          ResSize.h * 24,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(30),
            topRight: Radius.circular(30),
          ),
        ),
        // L-RIDER-LARGE-TEXT-20: at large text the chips are taller than
        // the screen; they scroll (at 1.0 nothing changes).
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: ResSize.w * 42,
                height: ResSize.h * 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCED4D8),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              18.height,
              Align(
                alignment: Alignment.centerLeft,
                child: TextWidget(
                  text: context.l10n.homeWhatPlaceToSave,
                  color: _ink,
                  fontSize: 17,
                  fontWeight: fwBold,
                ),
              ),
              16.height,
              Wrap(
                spacing: ResSize.w * 9,
                runSpacing: ResSize.h * 9,
                children: types.map((placeType) {
                  return Material(
                    color: const Color(0xFFF5F7F7),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      onTap: () => onPick(placeType),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: ResSize.w * 13,
                          vertical: ResSize.h * 11,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon(placeType),
                              size: ResSize.h * 18,
                              color: _accent,
                            ),
                            7.width,
                            // A label wider than the sheet wraps inside its
                            // chip (same size when it fits).
                            Flexible(
                              child: TextWidget(
                                text: label(placeType),
                                color: _ink,
                                fontSize: 11,
                                fontWeight: fwSemiBold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
