part of 'route_picker_page.dart';

/// Plan your ride step 3 (Fable 2026-12-05, mockup v5): the chips row
/// under the box, new booking only. Order: the "For me" slot (track B, no
/// space yet), Home, Work, then the other saved places. An unsaved Home or
/// Work looks exactly like a saved one (owner 2026-12-06, option B) and
/// opens onSetFavourite; a saved chip is a list pick on the active field.
extension _RoutePickerChips on _RoutePickerPageState {
  static const Color _chipLine = RiderLook.line;

  /// Round 2 (owner A, Fable 2026-12-06): the same chips on all three
  /// screens. An unsaved Home / Work only where its tap can set it
  /// (onSetFavourite: the new booking); elsewhere only saved places, so
  /// no chip ever does nothing.
  List<Widget> _chipList() => [
    // The thin house and bag (owner 2026-12-27, APPROVED-plan-your-ride).
    for (final (target, label, value, icon) in [
      ('home', context.l10n.placeHome, _home, AppAssets.tabHomeOutline),
      ('work', context.l10n.placeWork, _work, AppAssets.lineHelpBag),
    ])
      if (widget.onSetFavourite != null ||
          (value != null && value.trim().isNotEmpty))
        _homeWorkChip(target, label, value, icon),
    for (var i = 0; i < widget.savedPlaces.length; i++)
      if (widget.savedPlaces[i].address.trim().isNotEmpty)
        _chip(
          key: ValueKey('route-picker-chip-place-$i'),
          sticker: RiderSticker.star,
          label: _savedPlaceTitle(widget.savedPlaces[i]),
          spoken: _savedPlaceTitle(widget.savedPlaces[i]),
          onTap: () => _chooseChip(widget.savedPlaces[i].address.trim()),
        ),
  ];

  /// Guest booking R2: "For me" first (it carries its own gap).
  Widget? _forMePill() {
    final on = widget.guestBooking;
    return on == null ? null : ForMePill(on: on, style: _t(16));
  }

  /// The chips row, or null when it has no chip (no row, no gap).
  Widget? _chipsRow({Widget? first}) {
    final chips = _chipList();
    if (chips.isEmpty && first == null) return null;
    // (b) Full width and start-aligned: inside the page's centred Column
    // a shrink-wrapped row was centred under the box.
    return Padding(
      key: const ValueKey('route-picker-chips-gap'),
      padding: const EdgeInsets.only(top: 2, bottom: 2),
      child: SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          key: const ValueKey('route-picker-chips'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
          child: Row(
            children: [
              ?first,
              for (var i = 0; i < chips.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                chips[i],
              ],
            ],
          ),
        ),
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
      line: icon,
      label: label,
      spoken: saved
          ? '$label, ${compactAddress(value)}'
          : target == 'home'
          ? context.l10n.spAddHome
          : context.l10n.spAddWork,
      onTap: saved ? () => _chooseChip(value) : () => _setFavourite(target),
    );
  }

  /// Fix 1 (Fable 2026-12-06): a chip is the same as its list row; it
  /// fills the ACTIVE field (drop-off: finish; stop: then the drop-off;
  /// pickup: finish only when a drop-off is there).
  void _chooseChip(String address) {
    if (_finishing) return;
    unawaited(_pick(address));
  }

  Widget _chip({
    required Key key,
    RiderSticker? sticker,
    String? line,
    required String label,
    required String spoken,
    required VoidCallback onTap,
  }) {
    const colour = _RoutePickerPageState._ink;
    return Semantics(
      key: key,
      button: true,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _chipLine),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (line != null)
                    RiderThinIcon(line)
                  else
                    RiderStickerInRoom(sticker!, room: 16, size: 22),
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
