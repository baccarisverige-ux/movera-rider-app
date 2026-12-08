part of 'route_picker_page.dart';

/// CHOOSE-MAP-KEYBOARD-DOWN-ONLY (owner 2026-12-08, mockup
/// choose-on-map-keyboard-down-only-white.png): keyboard up, there is no
/// "Choose on map" bar at all. Keyboard down, a white square bar sits at the
/// bottom (white through the safe area) with a thin light line on top. It
/// opens the same Choose on map as the pin, for the field that has focus.
/// (Replaces #759/#764: the grey bar that rode on the keyboard.)
extension _RoutePickerMapBar on _RoutePickerPageState {
  static const Color _barInk = Color(0xFF000000);
  static const Color _barLine = Color(0xFFECEEF1);
  static const double _barHeight = 52;

  /// Shown only while the keyboard is fully down (any frame of its
  /// animation hides it).
  bool _mapBarShown() => MediaQuery.viewInsetsOf(context).bottom == 0;

  /// Home indicator area the white runs through (read from the view: the
  /// Scaffold drops it).
  double _mapBarSafe() {
    final view = MediaQueryData.fromView(View.of(context));
    return math.max(view.viewPadding.bottom, view.padding.bottom);
  }

  /// Room the bar takes from the bottom of the body; none while hidden.
  double _mapBarSpace() => _mapBarShown() ? _barHeight + _mapBarSafe() : 0;

  Widget? _mapBar() {
    if (!_mapBarShown()) {
      _mapBarArmed = false;
      return null;
    }
    if (!_mapBarArmed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _mapBarShown() && !_mapBarArmed) {
          // ignore: invalid_use_of_protected_member
          setState(() => _mapBarArmed = true);
        }
      });
    }
    final safe = _mapBarSafe();
    // As built in this frame: a frame drawn before the arm takes no tap.
    final armed = _mapBarArmed;
    final label = context.l10n.chooseOnMapBar;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: armed ? _pickOnMap : null,
        child: GestureDetector(
          key: const ValueKey('route-picker-map-bar'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (armed) _pickOnMap();
          },
          child: Container(
            height: _barHeight + safe,
            alignment: Alignment.center,
            padding: EdgeInsets.only(bottom: safe),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _barLine, width: 1)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.location_on, size: 22, color: _barInk),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: _barInk,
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
}
