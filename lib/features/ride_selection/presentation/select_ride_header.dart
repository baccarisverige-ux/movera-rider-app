part of 'select_ride.dart';

// Choose your ride: the top bar texts, the "+", the title and Retry.
// Moved out of select_ride_tiles.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideHeader on _SelectRideState {
  /// New rider design (owner 2027-01-02, 07-category.png): one white box
  /// with the back arrow, the pickup in the middle and the plus.
  Widget _searchBar() {
    final side = _stopsRetry ? 0.0 : _topBoxSide;
    return DecoratedBox(
      key: const ValueKey('select-ride-top-bar'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: const Color(0xFFE7E8EB)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF162C36).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 49.5),
          child: Row(
            children: [
              SizedBox(
                width: _topBoxSide,
                child: Align(
                  alignment: const AlignmentDirectional(0, -.3),
                  child: IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: _SelectRideState._ink,
                    ),
                    tooltip: context.l10n.back,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  key: const ValueKey('select-ride-top-bar-field'),
                  padding: const EdgeInsets.fromLTRB(0, 7.4, 0, 8.2),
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
              if (_canAddStop) _addStopButton() else SizedBox(width: side),
            ],
          ),
        ),
      ),
    );
  }

  /// The pickup in the middle of the box: how far the arrow and the plus take
  /// room at both sides.
  static const double _topBoxSide = 48;

  /// Only the pickup (new rider design), then the stops the price includes
  /// and the stops notice.
  Widget _searchBarTexts() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _topBarFace(
        key: const ValueKey('select-ride-top-bar-pickup'),
        line: _topBarPickupLine(),
        address: _topBarFull(_pickupAddress, _pickupPosition),
      ),
      // UI-08: the stops the price includes.
      if (viaStopsLine(_locatedStops.map((s) => s.address)) case final via?)
        Text(
          via,
          key: const ValueKey('select-ride-via-stops'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: _text(12, color: _SelectRideState._muted),
        ),
      if (_stopsNotice case final notice?)
        Padding(
          // Fable review: a long notice never touches the box's edge.
          padding: const EdgeInsets.only(top: 2, bottom: 8),
          child: Text(
            notice,
            key: const ValueKey('select-ride-stops-left-out'),
            textAlign: TextAlign.center,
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
  String _topBarFull(String address, LatLng at) {
    if (address.contains(',') || !TopBarAddressLookup.enabled) return address;
    final r5 = _r5;
    final known = r5.fullPickup;
    if (known != null && known.$1 == address) return known.$2;
    if (r5.askedPickup == address) return address;
    r5.askedPickup = address;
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
      setState(() => r5.fullPickup = value);
    });
    return address;
  }

  /// The top bar's small pickup line, from the SELECTED row's time only
  /// (plan section 4; owner 2026-12-09: no time in the row = no time here,
  /// in the top bar and on the map: label only).
  /// CHOOSE-RIDE-REDESIGN R-3b: read from the same labels the map's
  /// [SelectRideRouteLabelsScope] carries (built in [_syncTimePins] each
  /// build), so the top bar and the pins can never disagree.
  /// All of it is green (new rider design).
  String _topBarPickupLine() =>
      _r5.labels?.topBarPickup ?? context.l10n.topBarPickup;

  /// The small green line over the address (one line; it shrinks), both in the middle. Street + number + city, no postcode.
  Widget _topBarFace({
    required Key key,
    required String line,
    required String address,
  }) {
    final text = formatTopBarAddress(_compactAddress(address));
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      children: [
        // A small phone, a long language, large text: smaller, so the
        // minutes are never cut off.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            line,
            key: ValueKey('${(key as ValueKey<String>).value}-line'),
            maxLines: 1,
            style: _v38RowText(
              _v38TopBarLineSize,
              color: _v38TopBarGreen,
              height: 1.3,
              letterSpacing: -0.08,
            ),
          ),
        ),
        _TopBarAddressText(
          text,
          key: ValueKey('${key.value}-address'),
          style: _v38RowText(
            _v38TopBarAddressSize,
            weight: FontWeight.w600,
            height: 1.05,
            letterSpacing: -0.07,
          ),
          minSize: _v38TopBarAddressMinSize,
        ),
      ],
    );
  }

  /// The plus (16 drawn, the box's whole end to tap), spoken "Add stop".
  Widget _addStopButton() => Semantics(
    button: true,
    label: context.l10n.addStop,
    excludeSemantics: true,
    child: GestureDetector(
      key: const ValueKey('select-ride-add-stop'),
      behavior: HitTestBehavior.opaque,
      onTap: _askAddStop,
      child: const SizedBox(
        width: _topBoxSide,
        height: 48,
        child: Center(
          child: CustomPaint(size: Size.square(16), painter: _TopBoxPlus()),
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

/// The plus of the top box: 16 x 16, 2 pt thick, round ends.
class _TopBoxPlus extends CustomPainter {
  const _TopBoxPlus();

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = _v38TopBarPlus
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final c = size.center(Offset.zero);
    final long = size.width / 2 - 1;
    canvas
      ..drawLine(c - Offset(long, 0), c + Offset(long, 0), pen)
      ..drawLine(c - Offset(0, long), c + Offset(0, long), pen);
  }

  @override
  bool shouldRepaint(_TopBoxPlus old) => false;
}
