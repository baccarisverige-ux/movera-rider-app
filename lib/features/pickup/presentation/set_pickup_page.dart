import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/payments/domain/paid_in_car.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/zone_clock.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/pickup/domain/pickup_walk.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_circle.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_drawings.dart';
import 'package:movera_rider/shared/widgets/small_globe.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:movera_rider/core/maps/point_under_pin.dart';
import 'package:movera_rider/core/maps/walk_line.dart';
import 'package:movera_rider/core/maps/map_owners.dart';
import 'package:movera_rider/core/web/map_touch.dart';
import 'package:movera_rider/core/web/web_overlay.dart';
import 'package:movera_rider/features/pickup/application/pickup_address.dart';
import 'package:movera_rider/features/pickup/application/pickup_controller.dart';
import 'package:movera_rider/features/pickup/application/pickup_spots_controller.dart';
import 'package:movera_rider/features/pickup/domain/pickup_spot.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_booking_overlay.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_hold.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/features/wallet/domain/wallet_split.dart';
import 'package:movera_rider/shared/formatters/place_format.dart';
import 'package:movera_rider/shared/design_system/movera_icon_button.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/styles/route_style.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/payments/presentation/card_hold_notice.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/payments/presentation/pay_in_car_icon.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/l10n/l10n.dart';

export 'package:movera_rider/core/maps/point_under_pin.dart';
export 'package:movera_rider/features/pickup/presentation/set_pickup_hold.dart';

part 'set_pickup_airport.dart';
part 'set_pickup_card_hold.dart';
part 'set_pickup_lock.dart';
part 'set_pickup_models.dart';
part 'set_pickup_pin.dart';
part 'set_pickup_sheet.dart';
part 'set_pickup_sheet_a.dart';
part 'set_pickup_spot_look.dart';
part 'set_pickup_spot_rows.dart';
part 'set_pickup_top_bar.dart';
part 'set_pickup_walk_line.dart';

/// "Current location" and other stand-ins that are not a real address.
bool _isPlaceholder(String? label) {
  final clean = label?.trim().toLowerCase() ?? '';
  return clean.isEmpty ||
      clean == 'current location' ||
      clean.startsWith('location off');
}

/// "Set pickup": shown every time after Book, with the current location
/// preselected. The rider drags the map under a fixed pin; the map never
/// moves by itself (only a spot chip or My location glides it). The sheet
/// slides between all details and a short pickup + Confirm view.
class SetPickupPage extends StatefulWidget {
  const SetPickupPage({
    super.key,
    required this.initialPosition,
    required this.initialAddress,
    required this.destinationAddress,
    required this.destinationPosition,
    required this.ride,
    required this.fare,
    required this.payment,
    required this.brandMark,
    this.onChangePayment,
    this.onRequote,
    this.fareAfterPaymentChange,
    this.initialBagLevel = 0,
    this.home,
    this.spotsController,
    this.walk,
    this.airports,
    this.initialAirport,
    this.airportAsk,
    this.initialIsCurrentLocation = true,
    this.positionIsFallback = false,
    this.confirmLabel,
    this.scheduledPickup,
    this.geocoding,
    this.stops = const <String>[],
    this.onHeldConfirm,
    this.bookingStage,
    this.showChangeCategory = false,
  });

  static Future<SetPickupResult?> open(
    BuildContext context, {
    required LatLng initialPosition,
    required String initialAddress,
    required String destinationAddress,
    required LatLng destinationPosition,
    required SetPickupRide ride,
    required SetPickupFare fare,
    required SetPickupPayment payment,
    required Widget Function(String brand) brandMark,
    Future<SetPickupPayment?> Function()? onChangePayment,
    Future<SetPickupFare?> Function(LatLng pin)? onRequote,
    SetPickupFare Function(SetPickupFare fare)? fareAfterPaymentChange,
    int initialBagLevel = 0,
    LatLng? home,
    PickupSpotsController? spotsController,
    PickupWalk? walk,
    bool initialIsCurrentLocation = true,
    bool positionIsFallback = false,
    String? confirmLabel,
    DateTime? scheduledPickup,
    List<String> stops = const <String>[],
    bool holdOnConfirm = false,
    bool showChangeCategory = false,
    AppGeocoding? geocoding,
    AirportRepository? airports,
    AirportPickup? initialAirport,
  }) async {
    final ask = _airportAskFor(initialAirport, initialPosition);
    // Owner decision "Confirm and search": with [holdOnConfirm], Confirm
    // answers at once and Set pickup stays, its button spinning, until the
    // caller replaces or closes it (SetPickupResult.hold).
    final confirmed = holdOnConfirm ? Completer<SetPickupResult?>() : null;
    late final SetPickupHold hold;
    // D-4a: the booking stage the held page shows over its map.
    final bookingStage = ValueNotifier<HeldBookingStage?>(null);
    final route = RightToLeftTransition<SetPickupResult>(
      SetPickupPage(
        bookingStage: bookingStage,
        airports: airports,
        initialAirport: initialAirport,
        airportAsk: ask?.future,
        initialPosition: initialPosition,
        initialAddress: initialAddress,
        destinationAddress: destinationAddress,
        destinationPosition: destinationPosition,
        ride: ride,
        fare: fare,
        payment: payment,
        brandMark: brandMark,
        onChangePayment: onChangePayment,
        onRequote: onRequote,
        fareAfterPaymentChange: fareAfterPaymentChange,
        initialBagLevel: initialBagLevel,
        home: home,
        spotsController: spotsController,
        walk: walk,
        geocoding: geocoding,
        initialIsCurrentLocation: initialIsCurrentLocation,
        positionIsFallback: positionIsFallback,
        confirmLabel: confirmLabel,
        scheduledPickup: scheduledPickup,
        stops: stops,
        showChangeCategory: showChangeCategory,
        onHeldConfirm: confirmed == null
            ? null
            : (result) {
                if (confirmed.isCompleted) return;
                confirmed.complete(
                  SetPickupResult(
                    position: result.position,
                    address: result.address,
                    bagLevel: result.bagLevel,
                    fareTotalKr: result.fareTotalKr,
                    fareQuoteId: result.fareQuoteId,
                    keptQuote: result.keptQuote,
                    cardHoldShown: result.cardHoldShown,
                    hold: hold,
                  ),
                );
              },
      ),
      settings: const RouteSettings(name: AppRoutes.confirmPickup),
    );
    hold = SetPickupHold(route, bookingStage);
    final shown = Navigator.of(context).push<SetPickupResult>(route);
    _pushAirportAsk(context, initialAirport, ask, initialPosition);
    if (confirmed == null) {
      final result = await shown;
      await route.completed;
      return result;
    }
    // Back without confirming: null once Set pickup has gone, as before.
    unawaited(
      shown.then((result) async {
        if (confirmed.isCompleted) return;
        await route.completed;
        if (!confirmed.isCompleted) confirmed.complete(result);
      }),
    );
    return confirmed.future;
  }

  final LatLng initialPosition;
  final String initialAddress;
  final String destinationAddress;
  final LatLng destinationPosition;

  /// UI-08: the stops on the way, shown under the destination.
  final List<String> stops;
  final SetPickupRide ride;
  final SetPickupFare fare;
  final SetPickupPayment payment;
  final Widget Function(String brand) brandMark;
  final Future<SetPickupPayment?> Function()? onChangePayment;

  /// Prices the ride again from the exact pin after the rider moves it.
  /// Returns the new fare, or null to keep the one shown; a throw keeps it
  /// too. Without this the fare never changes.
  final Future<SetPickupFare?> Function(LatLng pin)? onRequote;

  /// The fare's wallet part for the method chosen in Change payment (the
  /// wallet split depends on it), so the split shown is the one booked.
  final SetPickupFare Function(SetPickupFare fare)? fareAfterPaymentChange;
  final int initialBagLevel;

  /// The rider's Home, when known: a "Near Home" spot appears when the
  /// pickup is within a few hundred metres of it.
  final LatLng? home;

  /// Suggests the pickup spots; the app's own controller when null.
  final PickupSpotsController? spotsController;

  /// The way to walk to the pickup; the app's own when null.
  final PickupWalk? walk;

  /// AIRPORT-TERMINAL: the enabled airports (null = the app's).
  final AirportRepository? airports;
  final AirportPickup? initialAirport;
  final Future<Object?>? airportAsk;
  final bool initialIsCurrentLocation;

  /// Button text: "Confirm and search" now, "Confirm and schedule" later.
  final String? confirmLabel;

  /// For a ride booked for later: the chosen pickup time. The pin and the
  /// header then show that time instead of the driver's minutes.
  final DateTime? scheduledPickup;

  /// The start point is a default map point, not the rider: Confirm waits
  /// until the pin is moved or a real location arrives.
  final bool positionIsFallback;

  /// Looks up the pin's address; the app's own geocoder when null.
  final AppGeocoding? geocoding;

  /// Set by [open] with `holdOnConfirm`: Confirm hands the pickup over here
  /// and the page stays, its button spinning, instead of closing.
  final ValueChanged<SetPickupResult>? onHeldConfirm;

  /// Payment screens D-4a: set while a card / Apple Pay / Google Pay ride is
  /// booked from the held page (D15); null otherwise.
  final ValueListenable<HeldBookingStage?>? bookingStage;

  /// Saved-places design step 5: opened straight from a saved place's
  /// fixed category; a "Byt kategori" link goes back to the categories.
  final bool showChangeCategory;

  /// Where the pin's tip sits, as a share of the screen height.
  static const pinFraction = 0.34;

  /// Owner 2026-12-12 (picked mockup Option A, the clean list): the
  /// confirm sheet as one list (the chosen category's car, name, seats and
  /// price; pickup; bags; pay) with Confirm and the price in the button.
  /// False: the sheet as it was (Rule 21).
  static bool optionA = true;

  /// Owner 2026-12-23 (decisions 159 to 181): the new look for every pickup
  /// that is not at an airport. False: the look the airport keeps (Rule 21).
  static bool spotLook = true;

  /// PICKUP-CIRCLE-300 (owner 2026-12-14): how long a new price stays on
  /// Confirm ("Confirm and pay · 245 kr") before it reads "Confirm and pay".
  static const priceFlash = Duration(seconds: 4);

  @override
  State<SetPickupPage> createState() => _SetPickupPageState();
}

class _SetPickupPageState extends State<SetPickupPage>
    with TickerProviderStateMixin {
  static const _ink = RiderLook.ink;
  static const _muted = Color(0xFF5C656C);
  static const _line = RiderLook.line;
  static const _accent = RiderLook.blueText;
  static const _field = RiderLook.card;
  static const _cta = RiderLook.ink;

  /// How far a drag must travel to move the sheet from open to short.
  static const _dragRange = 340.0;

  // Opens short (pickup + Confirm); the handle or a drag up shows the rest.
  late final AnimationController _sheet = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 0,
  );
  late final AnimationController _lift = pickupPinLift(this);
  String? _airportOffered;

  // rider-u143: built once, not on every build (each CurvedAnimation adds a
  // status listener to its parent until it is disposed).
  late final CurvedAnimation _pinDrop = pickupPinDrop(_lift);
  final Map<(double, double), CurvedAnimation> _reveals = {};
  late final PickupMapController _pickup = PickupMapController(
    location: AppScope.instance.location,
    geocoding: widget.geocoding ?? AppScope.instance.geocoding,
  );
  late final PickupSpotsController _spotsController =
      widget.spotsController ?? AppScope.instance.pickupSpots;

  // Spots for the address under the pin. They reload (debounced, and only
  // the newest request lands) when the pin settles on a new point.
  List<PickupSpot> _spots = const <PickupSpot>[];
  PickupSpot? _selectedSpot;
  // The street the chips belong to; the label reads "<street> – <spot>".
  String _spotStreet = '';
  Timer? _spotsTimer;
  int _spotsGeneration = 0;

  /// The new look (set_pickup_spot_look.dart): the pickup was used before,
  /// the rider chose to move the pin himself, the map moves right now.
  bool _usedBefore = false;
  bool _choosing = false;
  bool _mapMoving = false;
  int _usedGeneration = 0;

  /// Web: the globe waits while the map moves or a finger holds it.
  final ValueNotifier<bool> _globeStill = ValueNotifier<bool>(false);

  /// The way to walk to the pin (set_pickup_walk_line.dart).
  PickupWalkRoute? _walk;
  double _walkZoom = 0;
  int _walkGeneration = 0;

  GoogleMapController? _map;
  late LatLng _center = widget.initialPosition;
  late LatLng _routeStart = widget.initialPosition;
  late String _address = widget.initialAddress;
  late bool _atCurrentLocation = widget.initialIsCurrentLocation;
  late bool _usable = !widget.positionIsFallback;
  late int _bags = widget.initialBagLevel;
  late SetPickupPayment _payment = widget.payment;
  late SetPickupFare _fare = widget.fare;
  bool _requoting = false;

  /// PICKUP-CIRCLE-300 (owner 2026-12-14): the new price shows on Confirm
  /// for [SetPickupPage.priceFlash] after it arrives, then goes.
  bool _flashPrice = false;

  /// Owner 2026-12-14: the layers button shows the satellite map (with
  /// labels) so the pin can be placed exactly; kept while the screen is open.
  bool _satellite = false;
  Timer? _flashTimer;

  /// PICKUP-CIRCLE-300 (owner FINAL 2026-12-14: "The circle must stay
  /// around the first location"): the point Set pickup opened with and its
  /// quote; the circle of [SetPickupFare.lockMeters] stays around it, a pin
  /// re-quote outside never moves it.
  late LatLng _lockCenter = widget.initialPosition;
  bool _relockOnQuote = false; // left an airport: the next price re-roots
  late SetPickupFare _lockFare = widget.fare;

  /// The method changed: [_lockFare] was the price of the other one. The
  /// next price asked inside the circle (which stays) is asked at its
  /// centre and is the circle's.
  bool _lockPriceDue = false;

  /// The address of the circle's own place, and whether [_address] is one
  /// from outside it.
  String? _circleAddress;
  bool _addressOutside = false;

  /// Bug 3 (owner 2026-12-14): the enabled airport under the pin; there is
  /// no circle there, the rider picks the terminal.
  late AirportPickup? _airport = widget.initialAirport;

  /// [pin] is inside the first price's circle: no new price, no lookup.
  bool _insideLock(LatLng pin) => !_lockPriceDue && _insideCircle(pin);

  bool _insideCircle(LatLng pin) =>
      _airport == null &&
      !_relockOnQuote &&
      _lockFare.quoteId != null &&
      insideSetPickupCircle(_lockCenter, _lockFare.lockMeters, pin);

  /// Option A (review 2026-12-12): the last re-quote failed, so the pin's
  /// price is not known; Confirm waits for a fresh one (Try again).
  bool _requoteFailed = false;
  int _requoteGeneration = 0;
  bool _mapReady = false;
  bool _mapMountScheduled = false;
  bool _moving = false;
  bool _fingerDown = false;
  MapTouchSubscription? _mapTouch;
  // Screen geometry of the pin: how far above the map centre it sits, and
  // the current zoom, so camera positions convert to the pickup point.
  double _pinAboveCentrePx = 0;

  /// Point 18: how far the map runs on above the screen, so that the logo
  /// can stand on the highest sheet while the map and the pin stay still.
  double _mapAbove = 0;
  static const double _maxSheetPart = 0.72;

  /// Point 18: what stands over the map: the sheet, the booking's panels.
  final MapCovers _covers = MapCovers();
  late double _zoom = kIsWeb && widget.initialAirport == null && _spotLook
      ? SetPickupZoom.near
      : SetPickupZoom.opened;

  /// Phones: the map comes closer once its streets are there
  /// ([SetPickupZoom.closerAfter]).
  Timer? _closerTimer;

  /// The app itself moves the camera (to show the way to walk, or an
  /// airport): not the rider's move.
  bool _ownMove = false;
  bool _resolving = false;
  bool _confirming = false;

  /// [_address] does not (yet) name the point under the pin: the pin moved
  /// and its lookup has not answered, or the lookup failed.
  late bool _addressIsStale =
      _isPlaceholder(_address) || needsDroppedPinLabel(_address);
  int _resolveGeneration = 0;
  int _searchGeneration = 0;
  Future<void>? _resolveTask;
  Future<void>? _requoteTask;

  /// Confirm was tapped while the address or the price was still loading;
  /// the button shows a spinner for at most [confirmWait].
  bool _confirmWaiting = false;

  /// How long Confirm waits for the pin's address and price before booking
  /// with what is known (a dropped-pin label, the fare shown).
  static const confirmWait = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();
    _circleAddress = _addressIsStale ? null : _address;
    widget.bookingStage?.addListener(_bookingStageChanged);
    setWebOverlayOpen(false);
    _mapTouch = watchMapTouch(onDown: _onMapFingerDown, onUp: _onMapFingerUp);
    if (_isPlaceholder(_address) || isUnusablePickupLabel(_address)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resolveAddress());
    }
    _scheduleSpots(immediately: true);
    unawaited(_checkUsedBefore());
    // Bug 3 (owner, TestFlight 125): opened at an airport, the terminal
    // choice shows at once (it only came after a pin move before).
    _listenAirportAsk();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _checkAirport(from: widget.initialPosition),
    );
  }

  /// Loads the spots for the point under the pin. Debounced so a series of
  /// small moves asks once; a generation counter drops answers for points
  /// the pin has already left.
  void _scheduleSpots({bool immediately = false}) {
    _spotsTimer?.cancel();
    final generation = ++_spotsGeneration;
    _spotsTimer = Timer(
      immediately ? Duration.zero : const Duration(milliseconds: 350),
      () => unawaited(_loadSpots(generation)),
    );
  }

  Future<void> _loadSpots(int generation) async {
    final at = _center;
    final address = _address;
    List<PickupSpot> spots;
    try {
      spots = await _spotsController.forAddress(
        at: at,
        address: address,
        home: widget.home,
      );
    } catch (_) {
      spots = const <PickupSpot>[];
    }
    if (!mounted || generation != _spotsGeneration) return;
    setState(() {
      _spots = spots;
      if (_selectedSpot == null) _spotStreet = pickupSpotStreet(_address);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mapMountScheduled) return;
    _mapMountScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_mountMapWhenRouteSettles());
    });
  }

  Future<void> _mountMapWhenRouteSettles() async {
    await waitForCurrentRouteToSettle(context);
    if (!mounted) return;
    setState(() => _mapReady = true);
  }

  @override
  void dispose() {
    widget.bookingStage?.removeListener(_bookingStageChanged);
    _flashTimer?.cancel();
    _spotsTimer?.cancel();
    _closerTimer?.cancel();
    _mapTouch?.cancel();
    _covers.dispose();
    _globeStill.dispose();
    for (final curve in _reveals.values) {
      curve.dispose();
    }
    _pinDrop.dispose();
    _sheet.dispose();
    _lift.dispose();
    _pickup.dispose();
    AppScope.instance.maps.detach(owner: MapOwners.pickup);
    _heldRoute?.unregisterPopEntry(_heldPopEntry);
    _heldPopEntry.dispose();
    super.dispose();
  }

  static String _clock(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:'
      '${at.minute.toString().padLeft(2, '0')}';

  /// Review round 3: the arrival only from the server's numbers (trip time,
  /// and for a ride now the pickup time too); null = not shown.
  String? get _arriveClock {
    final trip = widget.ride.tripMinutes;
    if (trip == null) return null;
    final scheduled = widget.scheduledPickup;
    if (scheduled == null && widget.ride.pickupMinutes == null) return null;
    final at = scheduled != null
        // rider-r5-9: real trip time in the pickup zone, as the date picker
        // estimates it, so a clock change between pickup and arrival holds.
        ? ZoneClock.wallAfter(
            RiderZones.at(
              widget.initialPosition.latitude,
              widget.initialPosition.longitude,
            ).timeZone,
            scheduled,
            Duration(minutes: trip),
          )
        : DateTime.now().add(
            Duration(minutes: widget.ride.pickupMinutes! + trip),
          );
    return _clock(at);
  }

  /// "Driver arrives in 8 min · Arrive 08:19", or for a scheduled ride
  /// "Pickup 07:05 · Arrive 08:19".
  String get _timesLine {
    final scheduled = widget.scheduledPickup;
    if (scheduled != null) {
      final arrive = _arriveClock;
      return arrive == null
          ? _clock(scheduled)
          : context.l10n.pickupAtArriveAt(_clock(scheduled), arrive);
    }
    // route-eta-2026-12-01 (review round 2): only the server's pickup time;
    // without one the line is not shown.
    final pickup = widget.ride.pickupMinutes;
    final arrive = _arriveClock;
    if (pickup == null || arrive == null) return '';
    return context.l10n.driverArrivesInArriveAt('$pickup', arrive);
  }

  bool _isAwayFrom(LatLng a, LatLng b) =>
      (a.latitude - b.latitude).abs() > 0.00015 ||
      (a.longitude - b.longitude).abs() > 0.00015;

  // ---- Pin: lifts while the map moves, drops with a small bounce. ----

  // The pin lifts while a finger holds the map and drops when it lets go.
  // On phones the map reports the drag itself. On the web the map is a
  // browser element, so the finger is watched on the page instead
  // (_mapTouch) and the lift never runs while the map itself is sliding:
  // animating over a moving map re-renders every canvas on each frame, and
  // iPhone Safari ran out of graphics memory doing that and reloaded.
  void _onMoveStarted() {
    _moving = true;
    _globeStill.value = kIsWeb;
    if (!kIsWeb && !_ownMove) _lift.forward();
  }

  void _onMapFingerDown() {
    _fingerDown = true;
    _globeStill.value = kIsWeb;
    _lift.forward();
  }

  void _onMapFingerUp() {
    if (!_fingerDown) return;
    _fingerDown = false;
    // Still gliding: drop once the map settles.
    if (!_moving) {
      _globeStill.value = false;
      _lift.reverse();
    }
  }

  /// rider-u140: a Confirm tapped while the camera still moves waits here
  /// for the next idle (which starts the new pin's lookup and quote).
  Completer<void>? _settled;

  void _onCameraIdle() {
    _settleIdle();
    final settled = _settled;
    _settled = null;
    settled?.complete();
  }

  void _settleIdle() {
    if (!_moving) return;
    _moving = false;
    _ownMove = false;
    if (!_fingerDown) {
      _globeStill.value = false;
      _lift.reverse();
    }
    _spotMapRests();
    unawaited(_checkAirport());
    if (_isAwayFrom(_center, _routeStart) && _insideLock(_center)) {
      // PICKUP-CIRCLE-300 (owner 2026-12-14): inside the circle the pin
      // moves freely: the address text and the price stay, no quote and
      // no address lookup (no Google call).
      HapticFeedback.lightImpact();
      var ask = false;
      setState(() {
        _keepLockFare();
        ask = _backToCircleAddress();
        _routeStart = _center;
        _usable = true;
        _atCurrentLocation =
            widget.initialIsCurrentLocation &&
            !_isAwayFrom(_center, widget.initialPosition);
      });
      if (ask) unawaited(_resolveAddress());
    } else if (_isAwayFrom(_center, _routeStart)) {
      HapticFeedback.lightImpact();
      setState(() {
        _routeStart = _center;
        _usable = true;
        _addressIsStale = true;
        _atCurrentLocation =
            widget.initialIsCurrentLocation &&
            !_isAwayFrom(_center, widget.initialPosition);
        _deselectSpot();
      });
      unawaited(_resolveAddress());
      _scheduleSpots();
      unawaited(_requote());
    } else if (_addressIsStale && !_resolving) {
      // rider-u138: back near the last rest point after its lookup was
      // dropped (the pin was elsewhere when it answered): ask again.
      unawaited(_resolveAddress());
    }
  }

  /// The pin left the chosen spot: the chip lets go and the label returns
  /// to the plain street until the new address resolves.
  void _deselectSpot() {
    if (_selectedSpot == null) return;
    _selectedSpot = null;
    if (_spotStreet.isNotEmpty) _address = _spotStreet;
  }

  /// A fresh price from the exact pin. The latest move wins: an older answer
  /// that arrives late is ignored. A failed quote keeps the price shown.
  Future<void> _requote() {
    final task = _requoteNow();
    _requoteTask = task;
    return task;
  }

  Future<void> _requoteNow() async {
    final requote = widget.onRequote;
    if (requote == null) return;
    final generation = ++_requoteGeneration;
    _flashTimer?.cancel();
    setState(() {
      _requoting = true;
      _flashPrice = false;
    });
    SetPickupFare? fare;
    final ofCircle = _lockPriceDue && _insideCircle(_center);
    final asked = ofCircle ? _lockCenter : _center;
    try {
      fare = await requote(asked);
    } catch (_) {
      fare = null;
    }
    if (!mounted || generation != _requoteGeneration) return;
    final shownBefore = _fare;
    setState(() {
      _requoting = false;
      _requoteFailed = fare == null;
      if (fare != null) {
        // Owner FINAL 2026-12-14: the circle stays around the first
        // point; the new price does not move it (unless the pin left an
        // airport, where there was no circle: then it starts here).
        _fare = fare;
        if (_relockOnQuote || ofCircle) _relockAt(asked, fare);
        // Owner 2026-12-14: "Confirm and pay · price" for 4 s, then
        // "Confirm and pay" only.
        _flashPrice = true;
      }
    });
    _flashTimer?.cancel();
    if (fare != null) {
      _flashTimer = Timer(SetPickupPage.priceFlash, () {
        if (mounted) setState(() => _flashPrice = false);
      });
    }
    if (SetPickupPage.optionA) _announceNewPriceA(shownBefore);
  }

  Future<void> _resolveAddress() {
    final task = _resolveAddressNow();
    _resolveTask = task;
    return task;
  }

  Future<void> _resolveAddressNow() async {
    final at = _center;
    final generation = ++_resolveGeneration;
    setState(() => _resolving = true);
    final address = await _pickup.reverse(at);
    if (!mounted || generation != _resolveGeneration) return;
    if (_isAwayFrom(at, _center)) {
      // rider-u138: the pin moved on during the lookup. Stop saying it is
      // being found; the next rest asks again for the pin's own point.
      setState(() => _resolving = false);
      return;
    }
    setState(() {
      _resolving = false;
      if (!isUnusablePickupLabel(address)) {
        _address = address!.trim();
        _addressIsStale = false;
      } else if (_addressIsStale || _isPlaceholder(_address)) {
        // No street for this point: say it is a dropped pin rather than
        // keep the previous street or a placeholder (AUD-2).
        _address = droppedPinPickupAddress(at);
        _addressIsStale = false;
      }
      if (!_addressIsStale) _noteAddressAt(at);
      final spot = _selectedSpot;
      if (spot == null) {
        _spotStreet = pickupSpotStreet(_address);
      } else if (_spotStreet.isEmpty && !_addressIsStale) {
        // A spot chosen before its street was known: named now.
        _spotStreet = pickupSpotStreet(_address);
        _address = pickupSpotLabel(_spotStreet, spot);
      }
    });
    unawaited(_checkUsedBefore());
  }

  LatLng _cameraFor(LatLng pickup) =>
      setPickupCameraFor(pickup, _zoom, _pinAboveCentrePx);

  /// Chips and My location are the only things that move the map.
  Future<void> _glideTo(
    LatLng target, {
    String? address,
    bool here = false,
    PickupSpot? spot,
  }) async {
    HapticFeedback.selectionClick();
    // The camera target depends on the zoom; until the map has moved once,
    // _zoom is only the requested value (the web map may round it), so ask
    // the map. Otherwise the pin lands a little off the spot and the chip
    // would let go at once.
    try {
      final zoom = await _map?.getZoomLevel();
      if (zoom != null) _zoom = zoom;
    } catch (_) {
      // The map is not ready; the requested zoom stands in.
    }
    if (!mounted) return;
    // PICKUP-CIRCLE-300: a spot or My location inside the circle keeps the
    // price and the address text (no quote, no lookup).
    final inside = _insideLock(target);
    var ask = !inside;
    setState(() {
      if (inside) _keepLockFare();
      _center = target;
      _routeStart = target;
      _usable = true;
      _atCurrentLocation = here;
      if (spot != null) {
        _selectedSpot = spot;
      } else {
        _deselectSpot();
      }
      if (address != null && address.trim().isNotEmpty) {
        _address = address.trim();
        _addressIsStale = false;
        // A lookup still running for an earlier point must not replace it.
        _resolveGeneration += 1;
        _resolving = false;
        if (spot == null) {
          _noteAddressAt(target);
        } else {
          // The spot's label carries the street: one from outside stays one.
          _addressOutside = _addressOutside || !_insideCircle(target);
        }
      } else if (inside) {
        ask = _backToCircleAddress();
      } else {
        _addressIsStale = true;
      }
    });
    unawaited(_checkUsedBefore());
    // A new place gets its own spots; a spot keeps the row it came from.
    if (spot == null) _scheduleSpots();
    if (!kIsWeb) {
      _lift.forward().then((_) {
        if (mounted) _lift.reverse();
      });
    }
    try {
      await _map?.animateCamera(_glideCamera(target, here: here));
    } catch (_) {
      // The map is gone or not ready; the pin still moved.
    }
    // Owner 2026-12-15: a jump (My location, a spot, a search) checks the
    // airport again: outside one, the 300 m circle is back, around here.
    unawaited(_checkAirport(from: target));
    if (address == null && ask) unawaited(_resolveAddress());
    if (inside) return;
    unawaited(_requote());
  }

  Future<void> _useSpot(PickupSpot spot) async {
    if (_selectedSpot?.id == spot.id) return;
    if (!_spotBackInCircle(spot)) {
      // Its street is asked for the spot; the label follows the answer.
      await _glideTo(spot.position, spot: spot);
      return;
    }
    final street = _spotStreet.isNotEmpty
        ? _spotStreet
        : pickupSpotStreet(_address);
    if (_spotStreet.isEmpty) _spotStreet = street;
    await _glideTo(
      spot.position,
      address: pickupSpotLabel(street, spot),
      spot: spot,
    );
  }

  Future<void> _searchAddress() async {
    final controller = TextEditingController();
    final query = await MoveraSheet.show<String>(
      context: context,
      // rider-u139: MoveraSheet already lifts the sheet over the keyboard;
      // padding by the inset again here doubled it.
      builder: (sheetContext) => PointerInterceptor(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          decoration: riderSheetGround(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.pickupAddress,
                style: _text(18, weight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              TextField(
                keyboardAppearance: MoveraKeyboard.appearance,
                autocorrect: MoveraKeyboard.autocorrect,
                enableSuggestions: MoveraKeyboard.enableSuggestions,
                controller: controller,
                autofocus: true,
                textInputAction: MoveraKeyboard.action,
                onSubmitted: (value) => Navigator.pop(sheetContext, value),
                decoration: InputDecoration(
                  hintText: context.l10n.searchAddress,
                  prefixIcon: const Center(
                    widthFactor: 1,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: RiderSearchMark(size: 21),
                    ),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(RiderLook.chosenRadius),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    final text = query?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    final at = _center;
    final generation = ++_searchGeneration;
    final found = await _pickup.search(text);
    if (!mounted) return;
    // rider-58: the page stays usable while the search runs. If the pin
    // was moved (a drag, a spot, My location) or a newer search started,
    // this answer must not pull the pin back to the searched place.
    if (generation != _searchGeneration ||
        _moving ||
        _isAwayFrom(at, _center)) {
      return;
    }
    if (found == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.l10n.addressNotFoundMoveMap)),
      );
      return;
    }
    // A place looked up: shown as used before when it was.
    _choosing = false;
    await _glideTo(found.position, address: found.address ?? text);
  }

  Future<void> _changePayment() async {
    final change = widget.onChangePayment;
    if (change == null) return;
    final next = await change();
    if (!mounted) return;
    final refresh = widget.fareAfterPaymentChange;
    setState(() {
      if (next != null) _payment = next;
      if (refresh != null) {
        _fare = refresh(_fare);
        _lockFare = refresh(_lockFare);
      }
      if (next?.newPrice ?? false) _lockPriceDue = true;
    });
    if (next?.newPrice ?? false) unawaited(_requote());
  }

  /// Books the point under the pin. While its address or price is still
  /// loading, waits a moment (bounded by [confirmWait]) so the street and
  /// the fare confirmed are the pin's own (RIDE-12). If the street is still
  /// unknown then, the pickup is a labelled dropped pin with its
  /// coordinates, never the previous street or "Pickup location" (AUD-2).
  Future<void> _confirm() async {
    if (_confirming || !_usable) return;
    // Owner 2026-12-14: a tap continues in every state, also while the
    // new price is being calculated (Confirm then waits for it, below);
    // only a price that could not be fetched books nothing.
    if (SetPickupPage.optionA && _requoteFailed) return;
    // P5-R6: a tap while this screen is still sliding in is the second tap
    // of a double tap on "Select" (same spot), not the rider confirming a
    // pickup they have not seen: it booked a ride on the live build.
    final opening = ModalRoute.of(context)?.animation;
    if (opening != null && !opening.isCompleted) {
      // G31 phone run 1: a Confirm that does nothing is said in the log.
      AppLog.info('set_pickup.confirm_ignored', extra: {'why': 'opening'});
      return;
    }
    _confirming = true;
    HapticFeedback.mediumImpact();
    // Review 2026-12-12: the price the rider saw when tapping.
    final seenFare = _fare;
    // Fable research M1: the card hold the rider saw when tapping (none
    // while the price was being updated); a higher real hold is refused.
    final seenHold = _requoting || _requoteFailed ? null : _cardHoldOnScreen;
    // rider-u140: mid-glide the pin's street and fare are still the old
    // point's; only the idle marks them stale and asks again. Wait for it.
    if (_moving || _isAwayFrom(_center, _routeStart)) {
      setState(() => _confirmWaiting = true);
      try {
        await (_settled ??= Completer<void>()).future.timeout(confirmWait);
      } catch (_) {
        // Still moving: the rider confirms again once it rests.
      }
      if (!mounted) return;
      setState(() => _confirmWaiting = false);
      if (_moving || _isAwayFrom(_center, _routeStart)) {
        AppLog.info(
          'set_pickup.confirm_ignored',
          extra: {'why': _moving ? 'map_moving' : 'pin_not_settled'},
        );
        _confirming = false;
        return;
      }
    }
    final at = _center;
    final pending = <Future<void>>[
      if (_resolving && _resolveTask != null) _resolveTask!,
      if (_requoting && _requoteTask != null) _requoteTask!,
    ];
    if (pending.isNotEmpty) {
      setState(() => _confirmWaiting = true);
      try {
        await Future.wait(pending).timeout(confirmWait);
      } catch (_) {
        // Book with what is known.
      }
      if (!mounted) return;
      setState(() => _confirmWaiting = false);
      if (_isAwayFrom(at, _center)) {
        // The pin moved while waiting: the rider confirms again.
        AppLog.info(
          'set_pickup.confirm_ignored',
          extra: {'why': 'pin_moved_while_waiting'},
        );
        _confirming = false;
        return;
      }
    }
    // Option A (review 2026-12-12): a tap while the pin was still moving
    // waited for the new quote. If it is still on its way, failed, or came
    // back with another price, the rider has not seen what would be booked:
    // the sheet shows it and the rider confirms again.
    // Owner 2026-12-14 ("he click to continue"): a tap while the new price
    // was on its way continues at that price once it is known; only an
    // unknown price (still on its way after the wait, or failed) books
    // nothing.
    if (SetPickupPage.optionA && (_requoting || _requoteFailed)) {
      AppLog.info(
        'set_pickup.confirm_ignored',
        extra: {'why': 'price_unknown'},
      );
      _confirming = false;
      return;
    }
    if (seenFare.totalKr != _fare.totalKr ||
        seenFare.currency != _fare.currency) {
      AppLog.info('set_pickup.confirm_new_price');
    }
    final address = _addressIsStale || needsDroppedPinLabel(_address)
        ? droppedPinPickupAddress(_center)
        : confirmedPickupAddress(_address, _center);
    // Next time this address comes up, the spot is offered as "Previously
    // used". Fire and forget: confirming never waits on storage.
    unawaited(_spotsController.remember(position: _center, address: address));
    final result = SetPickupResult(
      position: _center,
      address: address,
      bagLevel: _bags,
      fareTotalKr: _fare.totalKr,
      fareQuoteId: _fare.quoteId,
      keptQuote: _insideLock(_center),
      cardHoldShown: seenHold ?? _cardHoldOnScreen,
    );
    final held = widget.onHeldConfirm;
    if (held != null) {
      // Owner decision "Confirm and search": the screen stays with the
      // spinner while the ride is booked; the caller moves on from here.
      setState(() {
        _held = true;
        _confirmWaiting = true;
      });
      // No back (system back, swipe) while the ride is booked.
      _heldRoute = ModalRoute.of(context)?..registerPopEntry(_heldPopEntry);
      held(result);
      return;
    }
    Navigator.pop(context, result);
  }

  /// Confirmed and handed over ([SetPickupPage.onHeldConfirm]): the ride
  /// is being booked, so the page neither changes nor goes back.
  bool _held = false;
  final _HeldPopEntry _heldPopEntry = _HeldPopEntry();
  ModalRoute<Object?>? _heldRoute;

  // ---- Sheet: drag anywhere on it, soft landing + haptic. ----

  bool _sheetDragging = false;

  void _onSheetDragStart(DragStartDetails details) {
    _sheetDragging = true;
  }

  void _onSheetDrag(DragUpdateDetails details) {
    if (!_sheetDragging) return;
    _sheet.value -= (details.primaryDelta ?? 0) / _dragRange;
  }

  void _onSheetDragEnd(DragEndDetails details) {
    if (!_sheetDragging) return;
    _sheetDragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final open = velocity.abs() > 420 ? velocity < 0 : _sheet.value > 0.5;
    _settleSheet(open);
  }

  void _settleSheet(bool open) {
    final target = open ? 1.0 : 0.0;
    if (_sheet.value != target) HapticFeedback.selectionClick();
    _sheet.animateTo(
      target,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  TextStyle _text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = _ink,
  }) => moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: 1.25,
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = media.size.height;
    final pinY = height * SetPickupPage.pinFraction;
    // The map fills the screen like every other map screen, on every
    // platform. The pin sits a third of the way down, so the pickup is the
    // point that far above the camera centre (plain map maths; on the web
    // no map drawn larger than the screen: the oversized map crashed the
    // live web app in Safari on touch). The sheet never resizes the map, so
    // the map never moves on its own.
    // Point 18, phones: the map runs on above the screen ([_mapAbove]).
    _mapAbove = LogoOverSheet.roomAbove(height, height * _maxSheetPart);
    _pinAboveCentrePx = (height - _mapAbove) / 2 - pinY;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Positioned.fill(
            top: -_mapAbove,
            child: _mapReady
                ? _liveMap()
                : const ColoredBox(color: Color(0xFFE9EEF1)),
          ),
          Positioned(
            top: pinY - _PickupPin.tipOffset,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: _searchingStage
                    ? const SizedBox.shrink()
                    : _PickupPin(
                        key: const ValueKey('set-pickup-pin'),
                        lift: _pinDrop,
                        // Owner 2026-12-15: black on Set pickup at all times,
                        // the same pin as the airport screen.
                        color: Colors.black,
                      ),
              ),
            ),
          ),
          if (_spotLook) ...[
            _pickupLabel(media, pinY),
            _backButton(media),
            if (!_staged) _globeButton(media),
          ] else
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    Expanded(child: _topBar()),
                    const SizedBox(width: 10),
                    PointerInterceptor(
                      child: MoveraIconButton.round(
                        key: const ValueKey('set-pickup-layers'),
                        icon: Icons.layers_outlined,
                        onPressed: () =>
                            setState(() => _satellite = !_satellite),
                        label: context.l10n.setPickupMapLayers,
                        iconSize: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _bookingSheet(
              _spotLook ? _spotSheetView(media) : _sheetView(media),
            ),
          ),
          // Held while the ride is booked: the pickup handed over can no
          // longer be changed under the spinner (last, so nothing above
          // is rebuilt).
          if (_held)
            Positioned.fill(
              key: const ValueKey('set-pickup-held'),
              child: PointerInterceptor(
                child: const AbsorbPointer(child: SizedBox.expand()),
              ),
            ),
          // D-4a (D15): the booking stage over the map, the sheet hidden;
          // above the hold, so the declined sheet's buttons answer.
          if (widget.bookingStage case final stage? when _staged)
            Positioned.fill(
              key: const ValueKey('set-pickup-booking-stage'),
              child: SetPickupBookingOverlay(
                stage: stage,
                covers: _covers,
                pinY: pinY,
                onZoomOut: _zoomOutForBooking,
              ),
            ),
        ],
      ),
    );
  }

  /// D-4a: a booking stage shows (D15); until then Set pickup's tree is
  /// exactly as before.
  bool _staged = false;

  void _bookingStageChanged() {
    final staged = widget.bookingStage?.value != null;
    if (mounted && (staged != _staged || staged)) {
      setState(() => _staged = staged);
    }
  }

  /// Owner 2026-12-20: the Searching look is full screen: no pin, no sheet.
  bool get _searchingStage => switch (widget.bookingStage?.value) {
    HeldSearching() => true,
    HeldDeclined(:final overSearching) => overSearching,
    _ => false,
  };

  /// D-4a: Set pickup's own sheet slides away while a booking stage shows.
  Widget _bookingSheet(Widget sheet) {
    if (!_staged) return sheet;
    if (_searchingStage) return const SizedBox.shrink();
    return TweenAnimationBuilder<Offset>(
      key: const ValueKey('set-pickup-sheet-slide'),
      tween: Tween(begin: Offset.zero, end: const Offset(0, 1.05)),
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeIn,
      child: sheet,
      builder: (context, offset, child) =>
          FractionalTranslation(translation: offset, child: child),
    );
  }

  /// D15-b: the map zooms out once while the ride is confirmed; owner
  /// 2026-12-21: on Searching it eases out around the pickup and completes
  /// once the move is done (the payment sheet waits for it). No map: done.
  Future<void> _zoomOutForBooking(double by) async {
    final map = _map;
    if (map == null) return;
    await Future.wait<void>([
      map.animateCamera(_bookingCamera(by), duration: D15Timing.searchZoom),
      Future<void>.delayed(D15Timing.searchZoom),
    ]);
  }

  Widget _liveMap() {
    return LogoOverSheet(
      height: MediaQuery.sizeOf(context).height + _mapAbove,
      covers: _covers,
      // The logo's place in the owner's picture; the same on the right, so
      // the map's middle stays.
      beside: _spotLook ? _logoLeft - LogoOverSheet.ownLeft : 0,
      // The still pin reads the ground under it.
      fixedLift: 0,
      builder: (context, padding) => CustomGoogleMap(
        key: const ValueKey('set-pickup-map'),
        livePadding: padding,
        initialPosition: CameraPosition(
          target: _cameraFor(_center),
          zoom: _zoom,
        ),
        // The pin sits above the centre and its ground point is worked out
        // with flat-map maths, which a tilted camera would throw off.
        tiltWithZoom: false,
        // P2-1 (finder 2026-11-07): the same flat-map maths takes "up on
        // screen" as north (setPickupPointAbove never sees the bearing), so a
        // rotated map saved a pickup 28-164 m away from the pin. Set pickup
        // stays north-up.
        rotateGesturesEnabled: false,
        mapType: _satellite ? MapType.hybrid : MapType.normal,
        // Only the map and the pin: the route and the times live in the sheet.
        myLocationEnabled: true,
        onMapCreated: (controller) {
          _map = controller;
          AppScope.instance.maps.attach(controller, owner: MapOwners.pickup);
          _comeCloserSoon();
        },
        onCameraMoveStarted: _onMoveStarted,
        onCameraMove: (position) {
          if (!_moving) _onMoveStarted();
          _zoom = position.zoom;
          _center = setPickupPointAbove(
            position.target,
            position.zoom,
            _pinAboveCentrePx,
          );
          _spotMapMoves();
        },
        onCameraIdle: _onCameraIdle,
        polylines: _walkLines,
        // PICKUP-CIRCLE-300: none at an airport, nor before its price is known.
        circles: _airport != null || _relockOnQuote
            ? const <Circle>{}
            : setPickupCircles(_lockCenter, _lockFare.lockMeters),
      ),
    );
  }

  Widget _sheetView(MediaQueryData media) {
    return PointerInterceptor(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              0,
              0,
              16,
              12 + LogoOverSheet.legalRoom,
            ),
            child: MoveraIconButton.round(
              icon: Icons.my_location_rounded,
              onPressed: _useCurrentLocation,
              label: context.l10n.myLocation,
              iconSize: 20,
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: _onSheetDragStart,
            onVerticalDragUpdate: _onSheetDrag,
            onVerticalDragEnd: _onSheetDragEnd,
            onVerticalDragCancel: () => _sheetDragging = false,
            child: MapCover(
              covers: _covers,
              child: Container(
                key: const ValueKey('set-pickup-sheet'),
                width: double.infinity,
                constraints: BoxConstraints(
                  maxHeight: media.size.height * _maxSheetPart,
                ),
                // D-6 (picture Bs): in Option A the hairlines run to the
                // sheet's right edge, so the right inset is on each row.
                padding: EdgeInsets.fromLTRB(
                  20,
                  10,
                  SetPickupPage.optionA ? 0 : 20,
                  16 + media.padding.bottom,
                ),
                decoration: riderSheetGround(
                  shadow: const [
                    BoxShadow(
                      color: Color(0x1411181D),
                      blurRadius: 24,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                // rider-u141: Confirm is a pinned footer. Only the sections
                // above it fold into the height cap, so opening the sheet can
                // no longer clip Confirm off the screen.
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        // Large text (job C2, session A 15:05): from text 1.6
                        // what does not fit above Confirm scrolls, never cut
                        // away. Below, it does not scroll, as before.
                        physics: media.textScaler.scale(1) >= _largeTextFromA
                            ? const ClampingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _handleInsetA(
                              Center(
                                child: GestureDetector(
                                  key: const ValueKey('set-pickup-handle'),
                                  onTap: () => _settleSheet(_sheet.value < 0.5),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                      horizontal: 24,
                                    ),
                                    color: Colors.transparent,
                                    child: Container(
                                      width: 40,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: RiderLook.handle,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (SetPickupPage.optionA)
                              ..._sheetListA()
                            else ...[
                              _reveal(0.0, 0.55, _rideHeader()),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      context.l10n.pickupSpot,
                                      style: _text(
                                        13.5,
                                        weight: FontWeight.w600,
                                        color: _muted,
                                      ),
                                    ),
                                  ),
                                  _shortBagsChip(),
                                ],
                              ),
                              const SizedBox(height: 8),
                              _pickupCard(),
                              _spotChips(),
                              _reveal(0.25, 0.85, _bagsRow()),
                              _reveal(0.35, 0.95, _priceBox()),
                              _reveal(0.45, 1.0, _paymentLine()),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (SetPickupPage.optionA)
                      Padding(
                        padding: const EdgeInsets.only(right: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [_priceNoticeA(), _confirmButtonA()],
                        ),
                      )
                    else ...[
                      ..._cardHoldLine(),
                      _confirmButton(),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _spotIcon(PickupSpotKind kind) => switch (kind) {
    PickupSpotKind.entrance => Icons.door_front_door_rounded,
    PickupSpotKind.parking => Icons.local_parking_rounded,
    PickupSpotKind.previous => Icons.history_rounded,
    PickupSpotKind.home => Icons.home_rounded,
  };

  static const Color _walletGreen = Color(0xFF079A60);
}
