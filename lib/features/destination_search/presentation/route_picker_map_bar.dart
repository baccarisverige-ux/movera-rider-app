part of 'route_picker_page.dart';

/// CHOOSE-MAP-KEYBOARD-DOWN-ONLY (owner 2026-12-08, mockup
/// choose-on-map-keyboard-down-only-white.png): keyboard up, there is no
/// "Choose on map" bar at all. Keyboard down, a white square bar sits at the
/// bottom (white through the safe area) with a thin light line on top. It
/// opens the same Choose on map as the pin, for the field that has focus.
/// (Replaces #759/#764: the grey bar that rode on the keyboard.) Owner
/// 2026-12-09: it comes up with the keyboard as it closes (see below).
extension _RoutePickerMapBar on _RoutePickerPageState {
  static const Color _barInk = RiderLook.ink;
  static const Color _barLine = RiderLook.line;
  static const double _barHeight = 52;

  double _inset() => MediaQuery.viewInsetsOf(context).bottom;

  /// Owner 2026-12-09 (build 89, "shows late"): shown while the keyboard is
  /// down AND from the first frame it starts going down (the inset falls),
  /// riding on its edge so it lands at the bottom with it. Never while the
  /// keyboard is up, opening or holding still open.
  bool _mapBarShown() {
    final inset = _inset();
    if (inset != _mapBarLastInset) {
      _mapBarClosing = inset < _mapBarLastInset;
      _mapBarLastInset = inset;
    }
    return inset == 0 || _mapBarClosing;
  }

  /// Home indicator area the white runs through, shrinking as the keyboard
  /// covers it (read from the view: the Scaffold drops it).
  double _mapBarSafe() {
    final view = MediaQueryData.fromView(View.of(context));
    return (math.max(view.viewPadding.bottom, view.padding.bottom) - _inset())
        .clamp(0.0, double.infinity);
  }

  /// Room the bar takes from the bottom of the body; none while hidden.
  double _mapBarSpace() => _mapBarShown() ? _barHeight + _mapBarSafe() : 0;

  Widget? _mapBar() {
    if (!_mapBarShown()) {
      _mapBarArmed = false;
      return null;
    }
    // Taps only once the keyboard has been fully down for a whole frame.
    if (_inset() > 0) {
      _mapBarArmed = false;
    } else if (!_mapBarArmed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _inset() == 0 && !_mapBarArmed) {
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
                // The black pin (owner 2027-01-02, 05-search), painted over
                // the room of 22 so the words stay in place.
                SizedBox.square(
                  dimension: 22,
                  child: Transform.translate(
                    offset: const Offset(-1 / 3, -5 / 3),
                    child: OverflowBox(
                      minWidth: 0,
                      minHeight: 0,
                      maxWidth: 56 / 3,
                      maxHeight: 74 / 3,
                      child: SvgPicture.asset(
                        AppAssets.pinBlack,
                        width: 56 / 3,
                        height: 74 / 3,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: moveraFont(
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
