import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// CHOOSE-RIDE-REDESIGN point 5 (choose-ride-C-personal-seat-icon.png,
/// choose-ride-C-business-selected.png, pay-switch-like-uber.mp4): the
/// Personal | Business switch at the left of the Choose a ride pay row.
///
/// Rule D (launch): only Personal shows: one white tile with the blue
/// person icon, the Business slot is NOT drawn ([showBusiness] false; it
/// follows `FeatureFlags.enableBusinessProfile`, false). With
/// [showBusiness] the grey pill holds both slots and the white tile glides
/// to the chosen one (250 ms ease-out; reduce motion: at once).
class RideProfileSwitch extends StatelessWidget {
  const RideProfileSwitch({
    super.key,
    required this.business,
    required this.showBusiness,
    this.onChanged,
  });

  /// Business is the chosen profile (only drawn with [showBusiness]).
  final bool business;
  final bool showBusiness;
  final ValueChanged<bool>? onChanged;

  static const double slot = 36;
  static const double tile = 32;
  static const Color blue = Color(0xFF1A4FD6);
  static const Color pill = Color(0xFFF1F2F4);
  static const Color muted = Color(0xFF8E8E93);
  static const Duration glide = Duration(milliseconds: 250);

  @override
  Widget build(BuildContext context) {
    final chosenBusiness = showBusiness && business;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final width = showBusiness ? slot * 2 + 4 : slot + 4;
    // Accessibility: one control for screen readers (named by the chosen
    // profile; a tap switches), at least 44 pt tall within the pay row; the
    // icons stay tappable for touch.
    return Semantics(
      container: true,
      button: showBusiness,
      toggled: showBusiness ? chosenBusiness : null,
      label: chosenBusiness
          ? context.l10n.rideProfileBusiness
          : context.l10n.profilePersonal,
      onTap: showBusiness ? () => onChanged?.call(!chosenBusiness) : null,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 44,
          child: Center(child: _pill(context, chosenBusiness, still, width)),
        ),
      ),
    );
  }

  Widget _pill(
    BuildContext context,
    bool chosenBusiness,
    bool still,
    double width,
  ) {
    return Container(
      key: const ValueKey('ride-profile-switch'),
      width: width,
      height: slot + 4,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: pill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: still ? Duration.zero : glide,
            curve: Curves.easeOut,
            // final-set-v2.png (Business): the chosen profile's icon is
            // always first (left), on the tile.
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: slot,
              height: slot,
              child: Center(
                child: Container(
                  key: const ValueKey('ride-profile-switch-thumb'),
                  width: tile,
                  height: tile,
                  decoration: BoxDecoration(
                    color: chosenBusiness ? blue : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chosenBusiness)
                _slot(
                  key: const ValueKey('ride-profile-business'),
                  icon: Icons.business_center_rounded,
                  color: Colors.white,
                  onTap: () => onChanged?.call(true),
                ),
              _slot(
                key: const ValueKey('ride-profile-personal'),
                icon: Icons.person_rounded,
                color: chosenBusiness ? muted : blue,
                onTap: showBusiness ? () => onChanged?.call(false) : null,
              ),
              if (showBusiness && !chosenBusiness)
                _slot(
                  key: const ValueKey('ride-profile-business'),
                  icon: Icons.business_center_rounded,
                  color: muted,
                  onTap: () => onChanged?.call(true),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _slot({
    required Key key,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    final drawn = SizedBox(
      key: key,
      width: slot,
      height: slot,
      child: Icon(icon, size: 20, color: color),
    );
    if (onTap == null) return ExcludeSemantics(child: drawn);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: drawn,
    );
  }
}
