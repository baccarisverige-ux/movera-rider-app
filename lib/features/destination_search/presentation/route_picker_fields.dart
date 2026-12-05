part of 'route_picker_page.dart';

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
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 56,
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(
        color: active ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? _RoutePickerPageState._accent : Colors.transparent,
          width: 1.6,
        ),
        boxShadow: active
            ? [
                BoxShadow(
                  color: _RoutePickerPageState._accent.withValues(alpha: 0.10),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Row(
        children: [
          SizedBox(width: 26, child: Center(child: leading)),
          const SizedBox(width: 10),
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
              style: _t(
                16.5,
                color: locked
                    ? _RoutePickerPageState._muted
                    : _RoutePickerPageState._ink,
              ),
              cursorColor: _RoutePickerPageState._accent,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: _t(
                  16.5,
                  weight: FontWeight.w400,
                  color: const Color(0xFF9AA2A8),
                ),
                border: InputBorder.none,
                // UI-4: not dense, so the field is at least 48 px tall (it
                // was 33); same padding, and the text stays centred.
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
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
              onPressed: () => _removeStop(stop),
              icon: const Icon(Icons.close_rounded),
              color: _RoutePickerPageState._muted,
              iconSize: 18,
              tooltip: context.l10n.removeStop,
            )
          else if (active)
            // UI-4: a 44 x 44 target (was 42 x 38); the badge stays put.
            MoveraHitArea(
              label: field == 'pickup'
                  ? context.l10n.setPickupOnMap
                  : context.l10n.chooseDestinationOnMap,
              onTap: _pickOnMap,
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
          width: 22,
          height: 22,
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
            width: 14,
            height: 14,
            decoration: BoxDecoration(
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
        leading: const Icon(
          Icons.search_rounded,
          color: _RoutePickerPageState._ink,
          size: 24,
        ),
      ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: _RoutePickerPageState._box,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Stack(
              children: [
                Column(children: rows),
                // Q1: with stops, the one swap sits between the last stop
                // and the destination.
                if (_stops.isNotEmpty)
                  Positioned(
                    left: 5,
                    top: 56.0 * (_stops.length + 1) - 22,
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
              height: 56,
              child: IconButton(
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
                height: 56,
                child: IconButton(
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
