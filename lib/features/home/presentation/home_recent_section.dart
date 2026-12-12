part of 'home.dart';

/// HOME-RECENT (owner 2026-12-12): what Home shows under
/// the Plan ahead card ("Schedule a ride").
/// - [HomeRecentPlaces.enabled] off: today's "Your month" + "Start your
///   journey" ([HomeJourneySection]), exactly as before (Rule 21).
/// - On, with recent destinations: "Recent", at most three, newest first.
/// - On, with none: nothing at all (no title, no gap).
extension _HomeRecentSection on _HomeState {
  List<Widget> _sectionsBelowPlanAhead() {
    if (!HomeRecentPlaces.enabled) {
      return [
        SizedBox(height: HomeSheetLayout.sectionGap),
        HomeJourneySection(
          onDestinationTap: _handleDestinationTap,
          onOpenSchedule: _openSchedule,
          onRideTypeTap: (rideId) =>
              _handleDestinationTap(initialRideId: rideId),
        ),
      ];
    }
    final recent = HomeRecentPlaces.shown(_places.recentAddresses);
    if (recent.isEmpty) return const [];
    return [
      SizedBox(height: HomeSheetLayout.sectionGap),
      HomeRecentPlaces(
        addresses: recent,
        onTap: _useRecentAsDestination,
        rowsKey: _recentRowsKey,
        listMaxHeight: _recentListMax,
      ),
    ];
  }

  /// A Recent row: the booking starts with that destination, through the
  /// same path as a recent chosen in the places popup. A recent with a
  /// point is not looked up again; one without is looked up once.
  Future<void> _useRecentAsDestination(String address) =>
      _useSavedPlaceAsDestination(
        address,
        target: 'destination',
        offerSave: true,
        knownPoint: _places.recentPoints[address],
        alreadyNormalised: true,
      );

  /// Owner 2026-12-12 ("A but scroll only the addresses"): at normal text
  /// size, when the page would not fit at full even with the Plan ahead
  /// picture at its floor, the Recent rows get the height that is left and
  /// scroll there; the page does not. [base] is the content at its largest
  /// sizes, measured with the rows as they are shown now; [over] is how far
  /// it would pass the room given the rows at their natural height. Returns
  /// the new cap (null: no cap) and the height it takes off [base].
  ({double? cap, double saved}) _recentCap(double over) {
    final rows = _recentRowsKey.currentContext?.findRenderObject();
    if (!HomeRecentPlaces.enabled || rows is! RenderBox || !rows.hasSize) {
      return (cap: null, saved: 0);
    }
    final natural = rows.size.height;
    if (over <= 0.5) return (cap: null, saved: 0);
    final count = HomeRecentPlaces.shown(_places.recentAddresses).length;
    // At least one and a half rows show, so the list reads as one.
    final floor = count == 0 ? natural : natural / count * 1.5;
    // 1 pt to spare, so rounding never lets the area pass the content end.
    final cap = math.max(floor, natural - over - 1).floorToDouble();
    if (cap >= natural) return (cap: null, saved: 0);
    return (cap: cap, saved: natural - cap);
  }

  /// The rows' natural height minus what they take on screen now.
  double get _recentHidden {
    final rows = _recentRowsKey.currentContext?.findRenderObject();
    final max = _recentListMax;
    if (max == null || rows is! RenderBox || !rows.hasSize) return 0;
    return math.max(0, rows.size.height - max);
  }
}
