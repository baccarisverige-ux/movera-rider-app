part of 'home.dart';

/// The parts of Home's page (owner, "New rider design"): the top row of
/// places, the address card and what lies under it.
extension _HomePageParts on _HomeState {
  List<HomePlace> get _places4Row => HomePlace.listOf(
    context.l10n,
    home: _placeOrNull(_homeAddress),
    work: _placeOrNull(_workAddress),
    saved: _savedPlaces,
  );

  /// The chosen place's index; Home when that place is gone.
  int _chosenIn(List<HomePlace> places) =>
      math.max(0, places.indexWhere((p) => p.id == _placeChosen));

  Widget _placesRow() {
    final places = _places4Row;
    return HomePlaceTabs(
      places: places,
      selected: _chosenIn(places),
      onSelect: (i) {
        if (places[i].id == _placeChosen) return;
        // ignore: invalid_use_of_protected_member
        setState(() => _placeChosen = places[i].id);
      },
      onEdit: _editPlace,
      onAdd: _openAddPlacePicker,
    );
  }

  Widget _addressCard() {
    final places = _places4Row;
    return HomeAddressCard(
      key: _addressCardKey,
      place: places[_chosenIn(places)],
      recent: HomeRecentPlaces.enabled ? _recentAddresses : const [],
      onPlace: (p) => unawaited(
        _useSavedPlaceAsDestination(
          p.address,
          target: p.target,
          customType: p.saved?.type,
        ),
      ),
      onEditPlace: _editPlace,
      onRecent: _useRecentAsDestination,
    );
  }

  void _editPlace(HomePlace p) {
    if (_touchCaughtGlide) return;
    final saved = p.saved;
    unawaited(
      saved == null ? _editSavedPlace(p.target) : _editCustomPlace(saved),
    );
  }

  Widget _belowAddressCard() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // v0.10.0: the admin's rider banners (Content); nothing without one.
      Padding(
        padding: EdgeInsets.symmetric(horizontal: HomeDesign.side),
        child: ContentBanners(controller: AppScope.instance.content),
      ),
      GuestBookingOn(
        builder: (context, on) => HomeForYou(
          onSchedule: _openSchedule,
          onAirport: _handleDestinationTap,
          onSomeone: on ? () => _handleDestinationTap(askWhoRides: true) : null,
          onRide: (id) => _handleDestinationTap(initialRideId: id),
          onSafety: () => _openOverHome(const SafetyHub(), AppRoutes.safety),
          onPlaces: () => _openOverHome(SavedPlaces(), null),
          onPayment: () => _selectTab(HomeTabs.payment),
        ),
      ),
    ],
  );

  /// A full page over Home, its map parked meanwhile, as the menu opens it.
  void _openOverHome(Widget page, String? name) {
    if (_routeFlowOpen) return;
    unawaited(
      _withParkedHomeMap<void>(
        () => Navigator.of(context).push<void>(
          RightToLeftTransition<void>(
            page,
            settings: RouteSettings(name: name),
          ),
        ),
      ),
    );
  }

  /// A recent row: the booking starts with that destination, through the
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
