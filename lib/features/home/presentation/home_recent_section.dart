part of 'home.dart';

/// HOME-RECENT (owner 2026-12-12, Fable build order): what Home shows under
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
      HomeRecentPlaces(addresses: recent, onTap: _useRecentAsDestination),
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
}
