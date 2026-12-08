part of 'route_picker_page.dart';

/// #759 round 2 (owner 2026-12-06, mockup-choose-on-map-v6 A + update):
/// while the keyboard is open, a flat "Choose on map" bar sits right on top
/// of it, full width, in the iPhone keyboard's grey (measured on the
/// owner's phone), no line and no shadow, so the two read as one piece. It
/// opens the same Choose on map as the pin, for the field that has focus.
///
/// PLANRIDE-CHOOSE-MAP-BAR (owner 2026-12-08, drawing
/// plan/mockups/choose-on-map-one-piece-two-colours.png, Fable PLAN OK):
/// keyboard up on iOS 26 the bar is WHITE (Apple's keyboard rim white, so the
/// rim merges into it), full width, with the keyboard sheet's rounded top
/// corners and a hair-thin light edge on top and sides; the keyboard's grey
/// is painted behind the whole keyboard area (route_picker_page.dart reads
/// [_RoutePickerMapBar._barGrey] for that) so Apple's rounded corners show
/// grey and bar + keys read as one piece. Keyboard down: flat, square,
/// white. iOS 18 and Android: the same white bar, square, no grey behind.
///
/// PLANRIDE-CHOOSE-MAP-BAR test seam: null = read the device (iOS 26 or
/// later); true/false forces the iOS 26 keyboard-shaped bar on or off.
@visibleForTesting
bool? debugMapBarIos26Override;

extension _RoutePickerMapBar on _RoutePickerPageState {
  /// The keyboard body grey #DADCE0: measured on the owner's iPhone,
  /// picture IMG_9646, iOS TODO(owner: iOS version), 3x. The simulator
  /// keyboard is about #F2F3F4 and is NOT used for colour (it proves the
  /// layout only). Re-measure on the first owner screenshot of this bar
  /// (Fable: at most two rounds, ≤2 per channel). May drift on a later iOS.
  static const Color _keyboardGrey = Color(0xFFDADCE0);

  /// The bar fill: Apple's keyboard rim white (IMG_9646, iOS TODO, 3x:
  /// rim rows FFFFFF, FCFEFF, EFF1F5, for information only; no rim of ours).
  static const Color _barFill = Color(0xFFFFFFFF);

  /// Keyboard sheet top corner radius: ESTIMATE ~27 pt from IMG_9646 (iOS
  /// TODO, 3x); check it on the first owner screenshot of this bar.
  static const double _keyboardRadius = 27;

  /// Owner 2026-12-08 ("Yes, thin light line"): hair-thin light edge on the
  /// rounded top and sides, keyboard up only; from the approved drawing,
  /// #ECEEF1, 2 px at 3x.
  static const Color _edgeColor = Color(0xFFECEEF1);
  static const double _edgeWidth = 2 / 3;

  /// What is painted behind the keyboard while it is up (the page reads it
  /// for the Scaffold background): the keyboard grey on iOS 26, else white.
  static Color get _barGrey => _ios26 ? _keyboardGrey : _barFill;

  /// iOS 26 or later. TODO(ask coordinator): reading the device's iOS
  /// version (and the platform) needs one import in route_picker_page.dart; until that is
  /// allowed, only the test seam turns it on.
  static bool get _ios26 => debugMapBarIos26Override ?? false;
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
    final shaped = _ios26 ? open : 0.0;
    final corner = Radius.circular(_keyboardRadius * shaped);
    final edge = BorderSide(color: _edgeColor, width: _edgeWidth);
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
            padding: EdgeInsets.only(
              left: _keyboardRadius * shaped,
              right: _keyboardRadius * shaped,
              bottom: safe + _openInkGap * open,
            ),
            decoration: BoxDecoration(
              color: _barFill,
              borderRadius: shaped > 0
                  ? BorderRadius.only(topLeft: corner, topRight: corner)
                  : null,
              border: shaped > 0
                  ? Border(
                      top: edge,
                      left: edge,
                      right: edge,
                      bottom: edge.copyWith(style: BorderStyle.none),
                    )
                  : null,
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
