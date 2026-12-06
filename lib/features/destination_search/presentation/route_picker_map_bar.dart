part of 'route_picker_page.dart';

/// #759 round 2 (owner 2026-12-06, mockup-choose-on-map-v6 A + update):
/// while the keyboard is open, a flat "Choose on map" bar sits right on top
/// of it, full width, in the iPhone keyboard's grey (measured on the
/// owner's phone), no line and no shadow, so the two read as one piece. It
/// opens the same Choose on map as the pin, for the field that has focus.
extension _RoutePickerMapBar on _RoutePickerPageState {
  static const Color _barGrey = Color(0xFFE2E4E6);
  static const Color _barInk = Color(0xFF000000);

  /// Height the bar takes from the bottom of the body: 52 plus, with the
  /// keyboard closed, the bottom safe area (home indicator) its grey runs
  /// through. Content keeps this much room so it is never under the bar.
  double _mapBarSpace() => 52 + MediaQuery.paddingOf(context).bottom;

  /// Owner 2026-12-06: the bar is always shown. Closed, it sits at the
  /// bottom, grey down through the safe area. Open, the Scaffold body ends
  /// at the keyboard's top edge each frame (Flutter gets the inset per frame
  /// during the iOS keyboard animation), so the bar rides on the keyboard
  /// with no tween of its own.
  Widget? _mapBar() {
    final safe = MediaQuery.paddingOf(context).bottom;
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
            height: 52 + safe,
            padding: EdgeInsets.only(bottom: safe),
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
