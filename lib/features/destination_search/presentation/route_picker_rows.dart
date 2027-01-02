part of 'route_picker_page.dart';

/// The suggestion list rows.
extension _RoutePickerRows on _RoutePickerPageState {
  /// Owner 2026-12-06 (mockup-text-colors-v2): a recent's name and clock
  /// are dark; its address and km dark grey.
  static const Color _recentTop = RiderLook.ink;
  static const Color _recentBottom = Color(0xFF3F3F3F);

  Widget _highlighted(
    String text, {
    FontWeight base = FontWeight.w500,
    Color colour = _RoutePickerPageState._ink,
  }) {
    final range = matchRange(text, _query);
    if (range == null) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _t(16, weight: base, color: colour),
      );
    }
    final (start, end) = range;
    return Text.rich(
      TextSpan(
        style: _t(16, weight: base, color: colour),
        children: [
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: _t(
              16,
              weight: FontWeight.w700,
              color: _RoutePickerPageState._ink,
            ),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// Step 4 (Fable 2026-12-06, mockup v5): a Recent or typed search row.
  /// The km sits under the icon; name bold on one line, the address
  /// lighter below; the row speaks once: "name, address, km".
  Widget _placeRow({
    Key? key,
    required Widget leading,
    required String name,
    required String address,
    required Widget title,
    String? km,
    required VoidCallback onTap,
    bool last = false,
    Color lowColour = _RoutePickerPageState._muted,
  }) => Semantics(
    button: true,
    excludeSemantics: true,
    label: [name, address, ?km].where((p) => p.isNotEmpty).join(', '),
    onTap: onTap,
    child: _row(
      key: key,
      leading: _kmColumn(leading, km, lowColour),
      leadingWidth: 48,
      title: KeyedSubtree(
        key: const ValueKey('route-picker-row-title'),
        child: title,
      ),
      subtitle: address,
      subtitleColour: lowColour,
      onTap: onTap,
      last: last,
    ),
  );

  /// The icon with its km centred under it (nothing under it without km).
  Widget _kmColumn(Widget icon, String? km, Color colour) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      KeyedSubtree(key: const ValueKey('route-picker-row-icon'), child: icon),
      if (km != null) ...[
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            km,
            maxLines: 1,
            softWrap: false,
            style: _t(12, weight: FontWeight.w400, color: colour),
          ),
        ),
      ],
    ],
  );

  /// A recent's name in bold, or with the typed part marked.
  Widget _placeTitle(
    String name, {
    bool highlight = false,
    Color colour = _RoutePickerPageState._ink,
  }) => highlight
      ? _highlighted(name, base: FontWeight.w600, colour: colour)
      : Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _t(16, weight: FontWeight.w600, color: colour),
        );

  /// A recent row (before typing, or a typed match). At an enabled
  /// airport it has the plane and the Airport tag, like a search row, and
  /// opens the airport screen (Bug 1, phone).
  Widget _recentRow(
    String recent, {
    Key? key,
    bool typed = false,
    bool last = false,
  }) {
    final (name, address) = _split(compactAddress(recent));
    final point = widget.recentPoints[recent];
    final atTerminal =
        point != null &&
        AirportPlaceMemory.pointIdAt(point.latitude, point.longitude) != null;
    final airport = atTerminal
        ? null
        : airportOfResult(_airports, name, recent, point);
    final title = _placeTitle(name, highlight: typed, colour: _recentTop);
    return _placeRow(
      key: key,
      leading: airport != null
          ? _airportPlane()
          // The thin clock of the Home sheet (owner 2026-12-27,
          // APPROVED-plan-your-ride), 11 % smaller (owner 2027-01-02).
          : SizedBox.square(
              key: const ValueKey('route-picker-recent-clock'),
              dimension: 24,
              child: OverflowBox(
                maxWidth: 92 / 3 * .89,
                maxHeight: 92 / 3 * .89,
                child: SvgPicture.asset(
                  AppAssets.clockLine,
                  width: 92 / 3 * .89,
                  height: 92 / 3 * .89,
                  excludeFromSemantics: true,
                ),
              ),
            ),
      name: name,
      address: address,
      title: airport != null ? _withAirportTag(title) : title,
      lowColour: _recentBottom,
      km: _recentKm(recent),
      onTap: () => _pick(recent, point: point),
      last: last,
    );
  }

  Widget _airportPlane() => Container(
    key: const ValueKey('route-picker-airport-plane'),
    width: 36,
    height: 36,
    decoration: const BoxDecoration(
      color: RiderLook.softButton,
      shape: BoxShape.circle,
    ),
    child: RiderIconSpot.sticker(RiderSticker.plane, box: 24, size: 30),
  );

  Widget _withAirportTag(Widget title) => Row(
    children: [
      Flexible(child: title),
      const SizedBox(width: 8),
      Container(
        key: const ValueKey('route-picker-airport-tag'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: RiderLook.line),
        ),
        child: Text(
          context.l10n.airportTag,
          style: _t(12, weight: FontWeight.w500),
        ),
      ),
    ],
  );

  /// A typed search result with its own pin.
  Widget _suggestionRow(int i, PlaceSuggestion s) {
    final km = _roadKm(s.address, s.point);
    final airport = airportOfResult(_airports, s.title, s.subtitle, s.point);
    final title = _placeTitle(s.title, highlight: true);
    return _placeRow(
      key: ValueKey('route-picker-row-$i'),
      leading: airport != null
          ? _airportPlane()
          : const RiderStickerInRoom(RiderSticker.pin, room: 24, size: 92 / 3),
      name: s.title,
      address: s.subtitle,
      title: airport != null ? _withAirportTag(title) : title,
      km: km == null ? null : formatDistanceKm(km),
      // The tap checks again (the list may have loaded since this frame).
      onTap: () => _pick(
        s.address,
        point: s.point,
        title: s.title,
        subtitle: s.subtitle,
      ),
    );
  }

  /// "1.4 km" from [RoutePickerPage.here], or null without both points.
  String? _recentKm(String address) {
    final km = _roadKm(address, widget.recentPoints[address]);
    return km == null ? null : formatDistanceKm(km);
  }

  /// Step 5e: the approximate road km (what Choose your ride priced for
  /// this place, else straight); no network call.
  double? _roadKm(String address, GeoPoint? point) =>
      placeRoadKm(here: widget.here, point: point, address: address);

  Widget _row({
    Key? key,
    IconData? icon,
    Widget? leading,
    double leadingWidth = 30,
    required Widget title,
    String subtitle = '',
    String? trailing,
    Color iconColor = _RoutePickerPageState._muted,
    Color subtitleColour = _RoutePickerPageState._muted,
    VoidCallback? onTap,
    bool last = false,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 70),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: last
              ? null
              : const Border(
                  bottom: BorderSide(color: _RoutePickerPageState._line),
                ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: leadingWidth,
              child: leading ?? Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _t(
                        14,
                        weight: FontWeight.w400,
                        color: subtitleColour,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              Text(
                trailing,
                style: _t(
                  14,
                  weight: FontWeight.w400,
                  color: _RoutePickerPageState._muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
