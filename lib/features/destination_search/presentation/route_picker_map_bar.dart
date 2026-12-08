part of 'route_picker_page.dart';

/// #759 round 2 (owner 2026-12-06, mockup-choose-on-map-v6 A + update):
/// while the keyboard is open, a flat "Choose on map" bar sits right on top
/// of it, full width, in the iPhone keyboard's grey (measured on the
/// owner's phone), no line and no shadow, so the two read as one piece. It
/// opens the same Choose on map as the pin, for the field that has focus.
/// PLANRIDE-CHOOSE-MAP-BAR test seam: null = read the device (iOS 26 or
/// later); true/false forces the iOS 26 keyboard-shaped bar on or off.
@visibleForTesting
bool? debugMapBarIos26Override;

extension _RoutePickerMapBar on _RoutePickerPageState {
  static const Color _barGrey = Color(0xFFE2E4E6);
  static const Color _barInk = Color(0xFF000000);
  // Owner 2026-12-06: keyboard closed, the bar is 52 with the content
  // centred; keyboard open, 40 with pin and text low near the keyboard edge.
  static const double _closedHeight = 52;
  static const double _openHeight = 40;
  static const double _openInkGap = 6;
  // Inset over which the bar goes from the closed to the open shape, so it
  // follows the keyboard frame by frame with no jump.
  static const double _morphInset = 80;

  /// 0 = keyboard closed, 1 = open; follows viewInsets each frame.
  double _mapBarOpen() =>
      (MediaQuery.viewInsetsOf(context).bottom / _morphInset).clamp(0.0, 1.0);

  /// Home indicator area the grey runs through, shrinking as the keyboard
  /// covers it (read from the view: the Scaffold drops it at once).
  double _mapBarSafe() {
    final view = MediaQueryData.fromView(View.of(context));
    return (math.max(view.viewPadding.bottom, view.padding.bottom) -
            MediaQuery.viewInsetsOf(context).bottom)
        .clamp(0.0, double.infinity);
  }

  /// Room the bar takes from the bottom of the body; content keeps it so it
  /// is never under the bar.
  double _mapBarSpace() =>
      _closedHeight +
      (_openHeight - _closedHeight) * _mapBarOpen() +
      _mapBarSafe();

  /// Owner 2026-12-06: the bar is always shown. Closed, it sits at the
  /// bottom, grey down through the safe area. Open, the Scaffold body ends
  /// at the keyboard's top edge each frame (Flutter gets the inset per frame
  /// during the iOS keyboard animation), so the bar rides on the keyboard
  /// with no tween of its own.
  Widget? _mapBar() {
    final safe = _mapBarSafe();
    final open = _mapBarOpen();
    final label = context.l10n.chooseOnMapBar;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: _pickOnMap,
        child: GestureDetector(
          key: const ValueKey('route-picker-map-bar'),
          behavior: HitTestBehavior.opaque,
          onTap: _pickOnMap,
          child: Container(
            height: _mapBarSpace(),
            alignment: Alignment.lerp(
              Alignment.center,
              Alignment.bottomCenter,
              open,
            ),
            padding: EdgeInsets.only(bottom: safe + _openInkGap * open),
            decoration: const BoxDecoration(color: _barGrey),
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
