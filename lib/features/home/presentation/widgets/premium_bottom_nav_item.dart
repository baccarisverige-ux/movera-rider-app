import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';

/// One item in Home's bottom nav bar (Home / Wallet / Reservations / Account).
class PremiumBottomNavItem extends StatelessWidget {
  const PremiumBottomNavItem({
    super.key,
    required this.iconAsset,
    required this.label,
    required this.onTap,
    this.active = false,
    this.floatingFraction = 0,
    this.hitSlop = 0,
    this.drawActiveBackground = true,
    this.tintIcon = true,
    this.selectedIconAsset,
    this.activeInk,
    this.inactiveInk,
    this.compact = false,
    this.iconScale = 1,
  });

  /// TAB-BAR-ICONS: drawn in its own colours instead of [iconAsset] while
  /// [active].
  final String? selectedIconAsset;

  /// TAB-BAR-ICONS: the selected / other tabs' ink. Null: today's.
  final Color? activeInk;
  final Color? inactiveInk;

  static const Color _premiumInk = MoveraTokens.ink;

  final String iconAsset;

  /// TF120 (lens bar): Apple's tighter icon-to-label stack (icon box as
  /// tall as the icon, no extra gap: ~105 px@3x instead of ~126).
  final bool compact;

  /// Icon size factor (the Activity clock 0.95 on the lens bar).
  final double iconScale;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final double floatingFraction;

  /// UI-4: transparent space above and below the item that still takes the
  /// tap (the floating bar's own padding), so the target is taller than the
  /// drawn item.
  final double hitSlop;

  /// False when a sliding selection (the liquid glass capsule) is drawn
  /// behind the items instead of each active item's own grey pill.
  final bool drawActiveBackground;

  /// False for an icon drawn in its own colours (the blue Account icon).
  final bool tintIcon;

  @override
  Widget build(BuildContext context) {
    // Owner 2026-11-02: "Keep all black" - the selected tab stays ink on the
    // docked bar too (was teal 0xFF2A7A84 there).
    final activeColor = kNavInkAlways
        ? _premiumInk
        : Color.lerp(const Color(0xFF2A7A84), _premiumInk, floatingFraction)!;
    // UI-6: the inactive grey was 0xFF899197 (3.20:1 on white).
    final color = active
        ? (activeInk ?? activeColor)
        : (inactiveInk ?? MoveraTokens.subtle);
    final coloured = active && selectedIconAsset != null;

    return MoveraHitArea(
      label: label,
      selected: active,
      onTap: onTap,
      minWidth: 0,
      minHeight: 0,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: hitSlop),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            excludeFromSemantics: true,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              height: ResSize.h * 52,
              margin: EdgeInsets.symmetric(
                horizontal: ResSize.w * 2.5 * floatingFraction,
              ),
              decoration: BoxDecoration(
                color: active && drawActiveBackground
                    ? Color.lerp(
                        Colors.transparent,
                        const Color(0xFFF2F2F2),
                        floatingFraction,
                      )
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(
                  24 * floatingFraction + 14 * (1 - floatingFraction),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // UI-9: on short landscape or large text the icon box gives
                  // way instead of pushing the label out of the fixed height.
                  Flexible(
                    child: SizedBox(
                      height: compact ? ResSize.w * 22 : ResSize.h * 30,
                      width: ResSize.w * 30,
                      child: Center(
                        child: coloured
                            ? AppIconAsset(
                                selectedIconAsset!,
                                size: ResSize.w * 22 * iconScale,
                              )
                            : AppIconAsset(
                                iconAsset,
                                size: ResSize.w * 22 * iconScale,
                                color: tintIcon ? color : null,
                              ),
                      ),
                    ),
                  ),
                  if (!compact) 2.height,
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: ResSize.w * 2),
                    child: tabLabelFit(
                      context,
                      label,
                      // UI-8: no text-scale clamp; the icon box gives way.
                      TextStyle(
                        color: color,
                        fontSize: ResSize.setSp(9.5),
                        fontWeight: active ? fwSemiBold : fwMedium,
                        // TF120: tight line box (Apple's stack).
                        height: compact ? 1.0 : null,
                      ),
                      (scaler, style) => Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        textScaler: scaler,
                        style: style,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Owner 2026-11-02: the selected tab's icon and label stay black with the
/// sheet open. Set to false to return to the teal docked colour.
const bool kNavInkAlways = true;

/// Large text (job C7, session A 18:08): from text 1.6 a tab's name is
/// whole. It grows only as far as it fits its tab, never below 1.0; the bar
/// keeps its height. Below 1.6 [build] gets no scaler of its own (null) and
/// the label is exactly as before.
Widget tabLabelFit(
  BuildContext context,
  String label,
  TextStyle style,
  Widget Function(TextScaler? scaler, TextStyle style) build,
) {
  final scaler = MediaQuery.textScalerOf(context);
  if (scaler.scale(1) < tabLabelFitFrom) return build(null, style);
  return LayoutBuilder(
    builder: (context, box) => build(
      tabLabelScaler(
        DefaultTextStyle.of(context).style.merge(style),
        label,
        scaler,
        box.maxWidth,
        Directionality.of(context),
      ),
      style,
    ),
  );
}

/// The text scale from which a tab's name grows only as far as it fits.
const double tabLabelFitFrom = 1.6;

/// The largest text scale, between 1.0 and [scaler]'s, at which [label]
/// stays on one line in [maxWidth].
TextScaler tabLabelScaler(
  TextStyle style,
  String label,
  TextScaler scaler,
  double maxWidth,
  TextDirection direction,
) {
  if (!maxWidth.isFinite) return scaler;
  bool fits(double scale) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: direction,
      textScaler: TextScaler.linear(scale),
      maxLines: 1,
    )..layout(maxWidth: maxWidth);
    final whole = !painter.didExceedMaxLines;
    painter.dispose();
    return whole;
  }

  final full = scaler.scale(1);
  if (fits(full)) return scaler;
  var low = 1.0;
  var high = full;
  if (!fits(low)) return const TextScaler.linear(1);
  for (var i = 0; i < 12; i++) {
    final middle = (low + high) / 2;
    if (fits(middle)) {
      low = middle;
    } else {
      high = middle;
    }
  }
  return TextScaler.linear(low);
}
