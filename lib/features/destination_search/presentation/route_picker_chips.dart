part of 'route_picker_page.dart';

/// Plan your ride step 3 (Fable 2026-12-05, mockup v5): the chips row
/// under the box, new booking only. Order: the "For me" slot (track B, no
/// space yet), Home, Work, then the other saved places. An unsaved Home or
/// Work is lighter with a "+" and opens onSetFavourite; a saved chip fills
/// the drop-off and goes on through _choose -> _finish.
extension _RoutePickerChips on _RoutePickerPageState {
  /// Lighter chip text: #5C656C is 5.9:1 on white.
  static const Color _lighterInk = _RoutePickerPageState._muted;
  static const Color _chipLine = Color(0xFFE3E6E8);
  static const Color _lighterFill = Color(0xFFF3F5F6);

  Widget _chipsRow() {
    final chips = <Widget>[
      for (final (target, label, value, icon) in [
        ('home', context.l10n.placeHome, _home, AppAssets.solarHome),
        ('work', context.l10n.placeWork, _work, AppAssets.solarCase),
      ])
        _homeWorkChip(target, label, value, icon),
      for (var i = 0; i < widget.savedPlaces.length; i++)
        if (widget.savedPlaces[i].address.trim().isNotEmpty)
          _chip(
            key: ValueKey('route-picker-chip-place-$i'),
            icon: placeIconAssetFor(widget.savedPlaces[i].type),
            label: _savedPlaceTitle(widget.savedPlaces[i]),
            spoken: _savedPlaceTitle(widget.savedPlaces[i]),
            onTap: () => _chooseChip(widget.savedPlaces[i].address.trim()),
          ),
    ];
    return SingleChildScrollView(
      key: const ValueKey('route-picker-chips'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
      child: Row(
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            chips[i],
          ],
        ],
      ),
    );
  }

  Widget _homeWorkChip(
    String target,
    String label,
    String? value,
    String icon,
  ) {
    final saved = value != null && value.trim().isNotEmpty;
    return _chip(
      key: ValueKey('route-picker-chip-$target'),
      icon: icon,
      label: label,
      spoken: saved
          ? '$label, ${compactAddress(value)}'
          : target == 'home'
          ? context.l10n.spAddHome
          : context.l10n.spAddWork,
      lighter: !saved,
      onTap: saved ? () => _chooseChip(value) : () => _setFavourite(target),
    );
  }

  /// Whichever field was active, a saved place is the drop-off.
  void _chooseChip(String address) {
    if (_finishing) return;
    if (_active != 'destination') _activate('destination');
    unawaited(_choose(address));
  }

  Widget _chip({
    required Key key,
    required String icon,
    required String label,
    required String spoken,
    required VoidCallback onTap,
    bool lighter = false,
  }) {
    final colour = lighter ? _lighterInk : _RoutePickerPageState._ink;
    return Semantics(
      key: key,
      button: true,
      label: spoken,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: ConstrainedBox(
          // 44 pt target; the pill grows with the rider's text size.
          constraints: const BoxConstraints(minHeight: 44, maxWidth: 220),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: lighter ? _lighterFill : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: lighter ? _lighterFill : _chipLine),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (lighter) ...[
                    Icon(Icons.add_rounded, size: 16, color: colour),
                    const SizedBox(width: 2),
                  ],
                  AppIconAsset(icon, size: 16, color: colour),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _t(16, color: colour),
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
