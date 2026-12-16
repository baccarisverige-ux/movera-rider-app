part of 'route_picker_page.dart';

/// Plan your ride v5 box outline (owner mockup 2026-12-05).
const Color _planGreen = Color(0xFF079A60);

/// v5: every button beside or above the box is at least 44 x 44.
const BoxConstraints _tapTarget = BoxConstraints(minWidth: 44, minHeight: 44);

/// The route fields: pickup, stops and drop-off, with "+" and swap.
extension _RoutePickerFields on _RoutePickerPageState {
  Widget _field({
    required String field,
    required TextEditingController controller,
    required FocusNode focus,
    required String hint,
    required Widget leading,
    int stop = -1,
  }) {
    final active = _active == field && (field != 'stop' || _activeStop == stop);
    final locked = field == 'pickup' && widget.pickupLocked;
    final name = field == 'stop' ? 'stop-$stop' : field;
    final style = _t(
      16.5,
      color: locked ? _RoutePickerPageState._muted : _RoutePickerPageState._ink,
    );
    // PLANRIDE-DEST-TEXT (owner 2026-12-07 "Destination text look so
    // low"): a dense field whose padding is half of (row - line), so the
    // line sits centred and the field (tap area, UI-4) stays row tall.
    // TextField merges the style onto titleMedium (its line height), so
    // the line is measured the same way.
    final merged =
        (Theme.of(context).textTheme.titleMedium ?? const TextStyle()).merge(
          style,
        );
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: merged),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final line = painter.height;
    painter.dispose();
    final pad = math.max(0.0, (_rowHeight - line) / 2);
    // Plan your ride v5 (owner 2026-12-05): the rows sit inside one green
    // box, so a row has no frame of its own; the dot column is narrower,
    // which leaves more room for the address.
    return Container(
      key: ValueKey('route-picker-row-$name'),
      // 48 at normal text (step 2); grows with the rider's text size.
      constraints: BoxConstraints(minHeight: _rowHeight),
      padding: const EdgeInsets.only(right: 6),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Center(
              child: KeyedSubtree(
                key: ValueKey('route-picker-dot-$name'),
                child: leading,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: TextField(
              keyboardAppearance: MoveraKeyboard.appearance,
              autocorrect: MoveraKeyboard.autocorrect,
              enableSuggestions: MoveraKeyboard.enableSuggestions,
              key: ValueKey(
                field == 'stop'
                    ? 'route-picker-field-stop-$stop'
                    : 'route-picker-field-$field',
              ),
              controller: controller,
              focusNode: focus,
              autofocus: active,
              readOnly: locked,
              enabled: !locked,
              onTap: () {
                if (!active) _activate(field, stop: stop);
              },
              onChanged: active ? _onTyped : null,
              // Owner 2026-12-04 target keyboard: capital first letter,
              // "done" return key (still chooses the first row).
              textCapitalization: MoveraKeyboard.addressCapitalization,
              textInputAction: MoveraKeyboard.addressAction,
              onSubmitted: (_) => _chooseFirstRow(),
              style: style,
              cursorColor: _RoutePickerPageState._accent,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: _t(
                  16.5,
                  weight: FontWeight.w400,
                  // Step 2: darker, so the smaller hint keeps 4.5:1 on white.
                  color: const Color(0xFF6E767C),
                ),
                border: InputBorder.none,
                // UI-4: the field stays at least 48 px tall (it was 33):
                // dense, with the padding computed above.
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: pad),
              ),
              textAlignVertical: TextAlignVertical.center,
            ),
          ),
          if (active && controller.text.isNotEmpty)
            // UI-4: a 44 x 44 target (was 34 x 22); the circle stays put.
            MoveraHitArea(
              label: context.l10n.clear,
              onTap: _clear,
              alignment: Alignment.centerRight,
              child: Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(right: 4),
                decoration: const BoxDecoration(
                  color: Color(0xFFC9CED2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ),
          if (locked)
            _lockNote(
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(
                  Icons.lock_outline_rounded,
                  key: const ValueKey('route-picker-pickup-locked'),
                  size: 18,
                  color: _RoutePickerPageState._muted,
                ),
              ),
            )
          else if (stop >= 0)
            IconButton(
              // MOVERA-RIDER-4: the stop this row shows, by its controller
              // (-1 once it is gone), never the row's index from an older
              // build.
              onPressed: () => _removeStop(_stops.indexOf(controller)),
              icon: const Icon(Icons.close_rounded),
              color: _RoutePickerPageState._muted,
              iconSize: 18,
              tooltip: context.l10n.removeStop,
            )
          // Fable/owner 2026-12-05: the pin sits on the row of the field
          // it acts on; with a locked pickup it stays on the drop-off row.
          else if (field != 'stop' &&
              (active ||
                  (field == 'destination' &&
                      widget.pickupLocked &&
                      _active != 'destination')))
            MoveraHitArea(
              key: const ValueKey('route-picker-map-pin'),
              label: field == 'pickup'
                  ? context.l10n.setPickupOnMap
                  : context.l10n.chooseDestinationOnMap,
              onTap: () {
                if (!active) _activate(field);
                _pickOnMap();
              },
              alignment: Alignment.centerRight,
              child: PremiumRouteLocationBadge(
                color: field == 'pickup'
                    ? _RoutePickerPageState._pickupGreen
                    : _RoutePickerPageState._destinationBlue,
                size: 38,
              ),
            ),
        ],
      ),
    );
  }

  // Step 2: 48 at normal text (mockup v5); grows with the rider's size.
  double get _rowHeight => MediaQuery.textScalerOf(context).scale(13) + 35;

  Widget _fields() {
    final rows = <Widget>[
      _field(
        field: 'pickup',
        controller: _pickup,
        focus: _pickupFocus,
        // GPS without a street name still works as the pickup point.
        hint: _knownPickup != null
            ? context.l10n.pickup
            : widget.here != null
            ? context.l10n.yourCurrentLocation
            : context.l10n.findingYourAddress,
        leading: Container(
          width: 18,
          height: 18,
          decoration: const BoxDecoration(
            color: Color(0xFFDCEFE6),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Container(
              width: 11,
              height: 11,
              decoration: const BoxDecoration(
                color: _RoutePickerPageState._pickupGreen,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
      for (var i = 0; i < _stops.length; i++)
        _field(
          field: 'stop',
          controller: _stops[i],
          focus: _stopFocus[i],
          stop: i,
          hint: context.l10n.stopNumber('${i + 1}'),
          leading: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: _RoutePickerPageState._ink, width: 2),
            ),
          ),
        ),
      _field(
        field: 'destination',
        controller: _destination,
        focus: _destinationFocus,
        hint: context.l10n.whereTo,
        leading: Container(
          width: 11,
          height: 11,
          decoration: const BoxDecoration(
            color: _RoutePickerPageState._ink,
            shape: BoxShape.circle,
          ),
        ),
      ),
    ];
    final count = rows.length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          // v5: one box, 1.6 px #079A60, radius 18, a divider between rows.
          child: Container(
            key: const ValueKey('route-picker-box'),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _planGreen, width: 1.6),
            ),
            child: Stack(
              children: [
                // The line that joins the dots, from the first row's centre
                // to the last one's (rows are all the same height).
                Positioned(
                  left: 17 - 0.8,
                  top: 0,
                  bottom: 0,
                  width: 1.6,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final row = (box.maxHeight - (count - 1)) / count;
                      return Padding(
                        padding: EdgeInsets.symmetric(vertical: row / 2),
                        child: Container(
                          key: const ValueKey('route-picker-dot-line'),
                          color: const Color(0xFF8A9298),
                        ),
                      );
                    },
                  ),
                ),
                Column(
                  children: [
                    for (var i = 0; i < count; i++) ...[
                      if (i > 0)
                        const Divider(
                          height: 1,
                          thickness: 1,
                          indent: 38,
                          endIndent: 12,
                          color: _RoutePickerPageState._line,
                        ),
                      rows[i],
                    ],
                  ],
                ),
                // Q1: with stops, the one swap sits between the last stop
                // and the destination.
                if (_stops.isNotEmpty)
                  Positioned(
                    left: 5,
                    top: (_rowHeight + 1) * (_stops.length + 1) - 22,
                    child: _stopSwap(),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Column(
          children: [
            SizedBox(
              height: _rowHeight,
              child: IconButton(
                constraints: _tapTarget,
                tooltip: context.l10n.addStop,
                onPressed: widget.stopsSupported && _stops.length < _maxStops
                    ? _addStop
                    : null,
                icon: const Icon(Icons.add_rounded, size: 26),
                color: _RoutePickerPageState._ink,
              ),
            ),
            if (_stops.isEmpty)
              SizedBox(
                height: _rowHeight,
                child: IconButton(
                  constraints: _tapTarget,
                  tooltip: context.l10n.swapPickupDestination,
                  onPressed: widget.pickupLocked ? null : _swap,
                  icon: const Icon(Icons.swap_vert_rounded, size: 26),
                  color: _RoutePickerPageState._ink,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _stopSwap() {
    return MoveraHitArea(
      key: const ValueKey('route-picker-swap-stop'),
      label: context.l10n.swapStopDestination,
      onTap: _swap,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: _RoutePickerPageState._line, width: 1.2),
        ),
        child: const Icon(
          Icons.swap_vert_rounded,
          size: 16,
          color: _RoutePickerPageState._muted,
        ),
      ),
    );
  }
}
