part of 'home.dart';

/// HOME-RECENT (owner 2026-12-12): what Home shows under
/// the Plan ahead card ("Schedule a ride").
/// - [HomeRecentPlaces.enabled] off: today's "Your month" + "Start your
///   journey" ([HomeJourneySection]), exactly as before (Rule 21).
/// - On, with recent destinations: "Recent", up to ten, newest first; the
///   rows scroll inside the card when they do not all fit.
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
        listKey: _recentListKey,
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

  /// Owner 2026-12-12 ("only the Recent card scrolls, never the whole
  /// Home screen", all phones, large text too): when the page would not fit
  /// at full even with the Plan ahead picture at its floor, the Recent rows
  /// get the height that is left (1 pt to spare) and scroll inside it.
  /// [over] is how far the page would pass its room with the rows at their
  /// natural height. Returns the cap (null: none) and the height it saves.
  ///
  /// Never two scroll areas: when less than one row would be left (only
  /// with very large text on the smallest phones, where Plan ahead itself
  /// does not fit), the rows are not capped and the page scrolls as before.
  ({double? cap, double saved}) _recentCap(double over) {
    final rows = _recentRowsKey.currentContext?.findRenderObject();
    if (!HomeRecentPlaces.enabled || rows is! RenderBox || !rows.hasSize) {
      return (cap: null, saved: 0);
    }
    if (over <= 0.5) return (cap: null, saved: 0);
    final natural = rows.size.height;
    final count = HomeRecentPlaces.shown(_places.recentAddresses).length;
    if (count == 0) return (cap: null, saved: 0);
    final left = (natural - over - 1).floorToDouble();
    if (left < natural / count) return (cap: null, saved: 0);
    return (cap: left, saved: natural - left);
  }

  /// The rows' natural height minus what they take on screen now.
  double get _recentHidden {
    final rows = _recentRowsKey.currentContext?.findRenderObject();
    final max = _recentListMax;
    if (max == null || rows is! RenderBox || !rows.hasSize) return 0;
    return math.max(0, rows.size.height - max);
  }

  /// True when [y] (global) is inside the capped Recent list: a drag that
  /// starts there is driven by the list's scroll view.
  bool _onRecentList(double y) {
    if (_recentListMax == null) return false;
    final box = _recentListKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    return y >= top && y <= top + box.size.height;
  }
}
