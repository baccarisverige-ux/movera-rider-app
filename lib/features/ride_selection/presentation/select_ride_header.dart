part of 'select_ride.dart';

// Choose your ride: the top bar texts, the "+", the title and Retry.
// Moved out of select_ride_tiles.dart with no change (RULE 25, RIDER-CHOOSE-RIDE-V38 step 0).

extension _SelectRideHeader on _SelectRideState {
  /// Job 7 idea 2 (owner mockup 2026-12-04, 2-topbar-after-1): the white
  /// bar holds the back arrow, a grey rounded field with a magnifier and the
  /// short destination (and its stops), and a round grey "+".
  Widget _searchBar() {
    return Material(
      key: const ValueKey('select-ride-top-bar'),
      color: Colors.white.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(22),
      elevation: 0,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: _SelectRideState._line),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF162C36).withValues(alpha: 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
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
                margin: const EdgeInsets.symmetric(vertical: 5),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                constraints: const BoxConstraints(minHeight: 38),
                decoration: BoxDecoration(
                  color: _SelectRideState._fieldGrey,
                  borderRadius: BorderRadius.circular(19),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: _SelectRideState._muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: _searchBarTexts()),
                  ],
                ),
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
      ),
    );
  }

  /// The destination, the stops the price includes and the stops notice.
  Widget _searchBarTexts() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _compactAddress(widget.destinationAddress),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        // v38: the route bar 16 pt semibold.
        style: _text(
          16,
          weight: FontWeight.w600,
          letterSpacing: -0.2,
          // The bar keeps its measured height (76 obstruction).
          height: 1.4,
        ),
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
          padding: const EdgeInsets.only(top: 2, bottom: 6),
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
  // Kept (Rule 21): the v38 sheet has no title.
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
