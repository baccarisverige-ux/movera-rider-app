part of 'select_ride.dart';

// Choose your ride: the top bar texts, the "+", the title and Retry.
// Moved out of select_ride_tiles.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideHeader on _SelectRideState {
  /// Job 7 idea 2 (owner mockup 2026-12-04, 2-topbar-after-1): the white
  /// bar holds the back arrow, a grey rounded field with a magnifier and the
  /// short destination (and its stops), and a round grey "+".
  Widget _searchBar() {
    // Owner 2026-12-10 (competitor image 1): at HIGH the bar stays, dimmed:
    // a light grey fill with the same texts, no white card (no line, no
    // shadow); it turns back as the sheet comes down.
    return AnimatedBuilder(
      animation: _sheetSlide,
      builder: (context, row) {
        final dim = _topBarDim;
        final fill = Color.lerp(
          Colors.white.withValues(alpha: 0.96),
          _v38TopBarDimmed,
          dim,
        )!;
        return Material(
          key: const ValueKey('select-ride-top-bar'),
          color: fill,
          borderRadius: BorderRadius.circular(22),
          elevation: 0,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Color.lerp(_SelectRideState._line, fill, dim)!,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(
                    0xFF162C36,
                  ).withValues(alpha: 0.08 * (1 - dim)),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: row,
          ),
        );
      },
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: _SelectRideState._ink,
            ),
            tooltip: context.l10n.back,
          ),
          Expanded(
            child: Container(
              key: const ValueKey('select-ride-top-bar-field'),
              // Fix 6: two lines in the measured 50 pt bar (76 obstruction).
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.fromLTRB(14, 3, 12, 3),
              constraints: const BoxConstraints(minHeight: 38),
              decoration: BoxDecoration(
                // CHOOSE-RIDE-REDESIGN 1: light grey, no icon.
                color: _SelectRideState._fieldGrey,
                borderRadius: BorderRadius.circular(19),
              ),
              child: _searchBarTexts(),
            ),
          ),
          if (_stopsRetry)
            TextButton(
              key: const ValueKey('select-ride-stops-retry'),
              onPressed: _retryStops,
              child: Text(
                context.l10n.tryAgain,
                style: _text(
                  13,
                  weight: FontWeight.w600,
                  color: _SelectRideState._ink,
                ),
              ),
            ),
          if (_canAddStop)
            _addStopButton()
          else if (!_stopsRetry)
            const SizedBox(width: 8),
        ],
      ),
    );
  }

  /// Owner 2026-12-10: dimmed only at HIGH (with the chips).
  double get _topBarDim => const _HighReveal().transform(_sheetSlide.value);

  /// CHOOSE-RIDE-REDESIGN 1: the pickup and the drop-off (metro slide),
  /// then the stops the price includes and the stops notice.
  Widget _searchBarTexts() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TopBarMetro(
        key: const ValueKey('select-ride-top-bar-metro'),
        faces: [
          _topBarFace(
            key: const ValueKey('select-ride-top-bar-pickup'),
            line: _topBarPickupLine(),
            address: _topBarFull(_pickupAddress, _pickupPosition, pickup: true),
          ),
          _topBarFace(
            key: const ValueKey('select-ride-top-bar-dropoff'),
            line: _topBarDropoffLine(),
            address: _topBarFull(
              widget.destinationAddress,
              widget.destinationPosition,
              pickup: false,
            ),
          ),
        ],
      ),
      // UI-08: the stops the price includes.
      if (viaStopsLine(_locatedStops.map((s) => s.address)) case final via?)
        Text(
          via,
          key: const ValueKey('select-ride-via-stops'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _text(12, color: _SelectRideState._muted),
        ),
      if (_stopsNotice case final notice?)
        Padding(
          // Fable review: a long notice never touches the field's edge.
          // 11 + the field's 3 under it (was 6 + 8: 14 in all).
          padding: const EdgeInsets.only(top: 2, bottom: 11),
          child: Text(
            notice,
            key: const ValueKey('select-ride-stops-left-out'),
            style: _text(
              12,
              weight: FontWeight.w500,
              color: const Color(0xFFB42318),
            ),
          ),
        ),
    ],
  );

  /// Owner (after TestFlight 92): the top bar shows the FULL address,
  /// street + number + city ("Genetaleden 9, Södertälje"), only the
  /// postcode removed. A short label with no city ("Genetaleden 9", as
  /// Home passes it) is completed once from the map service's address for
  /// the same point, when that address starts with the same street.
  String _topBarFull(String address, LatLng at, {required bool pickup}) {
    if (address.contains(',') || !TopBarAddressLookup.enabled) return address;
    final r5 = _r5;
    final known = pickup ? r5.fullPickup : r5.fullDropoff;
    if (known != null && known.$1 == address) return known.$2;
    final asked = pickup ? r5.askedPickup : r5.askedDropoff;
    if (asked == address) return address;
    if (pickup) {
      r5.askedPickup = address;
    } else {
      r5.askedDropoff = address;
    }
    // After this frame, never from build itself; the map service has its
    // own timeout.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      String? full;
      try {
        full = await AppScope.instance.geocoding.reverse(
          GeoPoint(at.latitude, at.longitude),
        );
      } catch (_) {
        return;
      }
      if (!mounted || full == null) return;
      final street = address.trim().toLowerCase();
      if (!full.contains(',') ||
          !full.trim().toLowerCase().startsWith(street)) {
        return;
      }
      final value = (address, full);
      // ignore: invalid_use_of_protected_member
      setState(() {
        if (pickup) {
          r5.fullPickup = value;
        } else {
          r5.fullDropoff = value;
        }
      });
    });
    return address;
  }

  /// The top bar's small pickup line, from the SELECTED row's time only
  /// (plan section 4; owner 2026-12-09: no time in the row = no time here,
  /// in the top bar and on the map: label only).
  /// CHOOSE-RIDE-REDESIGN R-3b: read from the same labels the map's
  /// [SelectRideRouteLabelsScope] carries (built in [_syncTimePins] each
  /// build), so the top bar and the pins can never disagree.
  /// The part after " · " is green ("in 5 min").
  ({String label, String? rest, bool green}) _topBarPickupLine() {
    final labels = _r5.labels;
    if (labels == null) {
      return (label: context.l10n.topBarPickup, rest: null, green: false);
    }
    final ride = _selectedRideOrNull;
    final live = ride != null && _rowTimeFor(ride).minutes != null;
    return _splitLine(labels.topBarPickup, green: live);
  }

  /// "Drop-off · arrive in M min": M = the selected row's pickup minutes +
  /// the server's trip minutes; label only when either is missing. Same
  /// source as the pickup line ([SelectRideRouteLabelsScope]'s labels).
  ({String label, String? rest, bool green}) _topBarDropoffLine() {
    final labels = _r5.labels;
    if (labels == null) {
      return (label: context.l10n.topBarDropoff, rest: null, green: false);
    }
    return _splitLine(labels.topBarDropoff, green: false);
  }

  ({String label, String? rest, bool green}) _splitLine(
    String text, {
    required bool green,
  }) {
    final cut = text.indexOf(' · ');
    if (cut < 0) return (label: text, rest: null, green: false);
    return (
      label: text.substring(0, cut),
      rest: text.substring(cut + 3),
      green: green,
    );
  }

  /// One face of the metro: the small 12 pt line over the address
  /// (SemiBold, +13 % = 18 pt, one line; shrinks to today's 16 pt, then
  /// "…"). Street + number + city, no postcode.
  Widget _topBarFace({
    required Key key,
    required ({String label, String? rest, bool green}) line,
    required String address,
  }) {
    final small = _v38RowText(
      _v38TopBarLineSize,
      weight: FontWeight.w400,
      color: _SelectRideState._muted,
      height: 1.3,
    );
    final text = formatTopBarAddress(_compactAddress(address));
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: line.label),
              if (line.rest case final rest?) ...[
                // Reference: wider spaces around the dot (the text stays
                // " · ").
                TextSpan(text: ' · ', style: small),
                TextSpan(
                  text: rest,
                  style: line.green
                      ? small.copyWith(
                          color: RiderRouteStyle.pickup,
                          fontWeight: FontWeight.w500,
                        )
                      : null,
                ),
              ],
            ],
          ),
          key: ValueKey('${(key as ValueKey<String>).value}-line'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: small,
        ),
        _TopBarAddressText(
          text,
          key: ValueKey('${key.value}-address'),
          style: _v38RowText(
            _v38TopBarAddressSize,
            weight: FontWeight.w600,
            height: 1.3,
          ),
          minSize: _v38TopBarAddressMinSize,
        ),
      ],
    );
  }

  /// The round grey "+" (38 drawn, 44x44 to tap), spoken "Add stop".
  Widget _addStopButton() => Padding(
    padding: const EdgeInsets.only(left: 2, right: 3),
    child: Semantics(
      button: true,
      label: context.l10n.addStop,
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('select-ride-add-stop'),
        behavior: HitTestBehavior.opaque,
        onTap: _askAddStop,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: _SelectRideState._fieldGrey,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_rounded,
                size: 24,
                color: _SelectRideState._ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// "Choose your ride", left-aligned on one line.
  // Kept (Rule 21): replaced by [_smallTitle] (CHOOSE-RIDE-REDESIGN 7).
  // ignore: unused_element
  Widget _titleText() => Align(
    alignment: Alignment.centerLeft,
    child: Text(
      context.l10n.chooseYourRide,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _text(20, weight: FontWeight.w700, letterSpacing: -0.4),
    ),
  );

  /// CHOOSE-RIDE-REDESIGN 7: "Choose a ride" small (15 pt w600), centred,
  /// with a 1 pt line under it.
  // Kept (Rule 21): exact-v2 draws the title in the sheet's header
  // ([_sheetTitle]).
  // ignore: unused_element
  Widget _smallTitle() => Semantics(
    header: true,
    child: Container(
      key: const ValueKey('select-ride-small-title'),
      height: _v38SmallTitleHeight,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _v38Divider)),
      ),
      child: Text(
        context.l10n.supportChooseRide,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: _text(
          15,
          weight: FontWeight.w600,
          color: _v38Price,
          height: 1.2,
        ),
      ),
    ),
  );

  /// fastDispatch.clients (R1, owner 2026-11-13): the automatic retries of
  /// a busy server ran out; the rider asks again. Beside the title, or at
  /// the end of the promotion line when one replaces the title, so it is
  /// always there.
  Widget _busyRetryButton() => TextButton(
    key: const ValueKey('select-ride-quotes-retry'),
    onPressed: _retryBusyQuotes,
    child: Text(
      context.l10n.tryAgain,
      style: _text(13, weight: FontWeight.w600, color: _SelectRideState._ink),
    ),
  );
}

/// CHOOSE-RIDE-REDESIGN 1: the address on one line at [style]'s size; when
/// it does not fit it shrinks down to [minSize], then ends in "…".
class _TopBarAddressText extends StatelessWidget {
  const _TopBarAddressText(
    this.text, {
    super.key,
    required this.style,
    required this.minSize,
  });

  final String text;
  final TextStyle style;
  final double minSize;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = style.fontSize ?? minSize;
        var size = full;
        if (constraints.maxWidth.isFinite) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            maxLines: 1,
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final width = painter.width;
          painter.dispose();
          if (width > constraints.maxWidth) {
            size = (full * constraints.maxWidth / width).clamp(minSize, full);
          }
        }
        return Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style.copyWith(fontSize: size),
        );
      },
    );
  }
}
