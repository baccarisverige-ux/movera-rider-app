part of 'route_picker_page.dart';

/// #759 round 2 (owner 2026-12-06, mockup-choose-on-map-v6 A): while the
/// keyboard is open, a flat white "Choose on map" bar sits right on top of
/// it, full width; a 1 px grey line on top, no shadow. It opens the same
/// Choose on map as the pin, for the field that has focus.
extension _RoutePickerMapBar on _RoutePickerPageState {
  static const Color _barLine = Color(0xFFE5E7EB);
  static const Color _barInk = Color(0xFF000000);

  Widget? _mapBar() {
    if (MediaQuery.viewInsetsOf(context).bottom <= 0) return null;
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
            height: 52,
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: _barLine)),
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
