import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/core/contracts/search_step.dart';

import 'dart:async';
import 'package:movera_rider/core/sound/app_tones.dart';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_in_car_note.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/drive_games/movera_race.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_services.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching_map_marks.dart';
import 'package:movera_rider/features/finding_driver/presentation/share_location_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/pickup_edit_card.dart';
import 'package:movera_rider/features/pickup/application/pickup_address.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/observability/trace_log.dart';
import 'package:movera_rider/core/maps/point_under_pin.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart'
    show RouteChangeQuote;
import 'package:movera_rider/core/app_update/ride_live_signal.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/promotions/domain/offer_method.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/application/share_location_memory.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_cancelled_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/late_cancel_question.dart';
import 'package:movera_rider/features/active_ride/presentation/cancel_fee_texts.dart';
import 'package:movera_rider/core/contracts/trip_terms.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/pay_card_words.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/search_payment_name.dart';
import 'package:movera_rider/features/finding_driver/presentation/upgrade_offer.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_route_fit.dart';
import 'package:movera_rider/features/finding_driver/application/upgrade_popup_memory.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/router/home_history_observer.dart';
import 'package:movera_rider/app/router/ride_navigator.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_payment.dart';
import 'package:movera_rider/features/booking/presentation/search_again_payment.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/car_fleet.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/maps/map_camera_motion.dart';
import 'package:movera_rider/core/maps/map_owners.dart';
import 'package:movera_rider/core/maps/route_polyline.dart';
import 'package:movera_rider/core/web/web_overlay.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_flow.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart'
    show isCashPayment;
import 'package:movera_rider/features/active_ride/presentation/ride_page_road.dart';
import 'package:movera_rider/features/active_ride/presentation/cancel_preview_note.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/price_bump_card.dart';
import 'package:movera_rider/features/finding_driver/presentation/rebook_price_dialog.dart';
import 'package:movera_rider/core/widgets/price_updated_dialog.dart';
export 'package:movera_rider/features/finding_driver/presentation/rebook_price_dialog.dart'
    show showRebookPriceDialog, rebookCategoryName;
export 'package:movera_rider/core/widgets/price_updated_dialog.dart'
    show
        PriceUpdatedDialog,
        priceChangeNeedsAsk,
        isPriceChangedAsk,
        isPickupCircleRefused,
        priceChangedAskFresh;
import 'package:movera_rider/features/finding_driver/presentation/late_search_heading.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_terminal_state_sheet.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/ride_payment_opening.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart'
    deferred as pay_switch;
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart'
    show RideSnapshot;
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/application/trip_route_line.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/design_system/motion/movera_sheet_physics.dart';
import 'package:movera_rider/shared/design_system/movera_icon_button.dart';
import 'package:movera_rider/shared/formatters/place_format.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/widgets/parkable_map.dart';
import 'package:movera_rider/shared/widgets/realtime_connection_banner.dart';
import 'package:movera_rider/shared/widgets/ride_stage_map.dart';
import 'package:movera_rider/shared/styles/route_style.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:smooth_sheets/smooth_sheets.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';
import 'package:movera_rider/features/wallet/domain/rider_debt.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/approximate_route_badge.dart';

part 'finding_drivers_map_panel.dart';
part 'finding_drivers_pickup_edit.dart';
part 'finding_drivers_upgrade_cancel.dart';
part 'finding_drivers_sheet_stops.dart';
part 'finding_drivers_rebook.dart';
part 'finding_drivers_details.dart';

class FindingDrivers extends StatefulWidget {
  const FindingDrivers({
    super.key,
    required this.pickupAddress,
    required this.destinationAddress,
    required this.pickupPosition,
    required this.destinationPosition,
    required this.rideType,
    required this.price,
    this.moveraDiscountMinor = 0,
    this.currency = Money.defaultCurrency,
    required this.paymentMethod,
    this.paymentMethodId,
    this.walletAmountMinor = 0,
    this.notes = RideNotes.empty,
    this.stops = const <RouteStop>[],
    this.realtime,
    this.etaMinutes,
    this.tripMinutes,
    this.searchStartedAt,
    this.createdAt,
    this.routePolyline,
    this.story = const [],
    @visibleForTesting this.controller,
    @visibleForTesting this.booking,
    @visibleForTesting this.riderLocation,
    @visibleForTesting this.pickupEditor,
  });

  /// Owner 2026-11-23: where the rider is (their marker); tests fake it.
  final SearchingRiderLocation? riderLocation;

  /// Owner 2026-11-23 ("Justera"): the pickup edit services; tests fake it.
  final SearchingPickupEditor? pickupEditor;

  /// v0.18.152: the clock a booked ride's cancel line is read at (the
  /// server's preview is a clock compare); tests move it.
  @visibleForTesting
  static DateTime Function() cancelFeeClock = DateTime.now;

  /// When this ride's search started, for a restored search (ARCH-3: the
  /// "still looking" mark is not restarted by a reload). Null: now.
  final DateTime? searchStartedAt;

  /// When the ride was created, for a restored search. Null: now.
  final DateTime? createdAt;

  /// v0.18.169 (contract.json#riderTripRouteLine): the trip's Google line
  /// kept with the saved ride (`TripProjection.routePolyline`), drawn
  /// first after a reopen. Null: the quote's kept line, then the road
  /// request.
  final String? routePolyline;

  /// The short story over a search just booked (`PayInCarNote.storyFor`);
  /// none on a restored or repeated search.
  final List<PayInCarSlide> story;

  /// Test seam for "Try again" after no driver was found (RIDE-19).
  final BookingController? booking;

  /// The part of the fare booked to the Movera Wallet, in öre.
  final int walletAmountMinor;

  /// Stops between the pickup and the destination, in order.
  final List<RouteStop> stops;

  /// The chosen ride's estimated minutes to the pickup, for the time pins
  /// while searching. Null (for example after a restore) shows plain pins.
  final int? etaMinutes;

  /// v0.18.163 (contract.json#liveTraffic.rider): the server's trip time of
  /// the booked quote, in minutes; null (an older server, a restore) uses
  /// the app's straight-line estimate.
  final int? tripMinutes;

  final String pickupAddress;
  final String destinationAddress;
  final LatLng pickupPosition;
  final LatLng destinationPosition;
  final String rideType;

  /// The fare in whole units of [currency].
  final double price;

  /// PROMOTIONS price (0.18.213): what Movera takes off [price], from the
  /// trip's own discount fare line, in minor units; the screen shows
  /// [price] less it. 0: none.
  final int moveraDiscountMinor;

  /// Q7: the trip's currency (its pickup's zone).
  final String currency;
  final String paymentMethod;

  /// The payment method id (`cash`, ...), not the display label in
  /// [paymentMethod] (bug 2026-11-30: the label "Pay in car" never matched
  /// 'cash', so the upgrade offer was never asked for). Null: the session's.
  final String? paymentMethodId;
  final RideNotes notes;
  final RideRealtime? realtime;

  /// Test seam (for example a controller on a fake API); production builds
  /// its own from [realtime].
  final FindingDriverController? controller;

  @override
  State<FindingDrivers> createState() => _FindingDriversState();
}

/// How a "Try again" after no driver found ended.
enum _Rebook {
  /// The new search runs.
  started,

  /// Refused or failed: no new ride exists.
  failed,

  /// No answer (timeout, dropped connection): the ride may exist (RC-09).
  uncertain,

  /// Nothing was booked and the rider decides again: they said no to the
  /// new price (rider-u107), closed the payment sheet or the bank's check,
  /// or the card was refused.
  declined,
}

class _FindingDriversState extends State<FindingDrivers>
    with RideScreenLive<FindingDrivers> {
  /// The trip's currency: the one the search holds once it started (a
  /// restored or re-requested trip keeps its own), else the widget's.
  String get _currency => _match.ownershipSnapshot?.currency ?? widget.currency;

  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};
  late final FindingDriverController _match =
      widget.controller ?? FindingDriverController(realtime: widget.realtime);
  bool _mapParked = false;
  bool _mapReady = false;

  /// G25: the map's controller, so a map kept while parked (native) is
  /// attached again when this screen is back on top.
  GoogleMapController? _mapController;

  /// Point 18: what stands over the map while the sheet is away (change
  /// pickup, the upgrade popup), and the sheet itself on its way.
  final MapCovers _covers = MapCovers();
  bool _sheetAway = false;

  /// G25 step B: this screen's place in the one trip map (handed to
  /// Waiting at "driver found", taken back after a driver drop).
  final RideStageSeat _mapSeat = RideStageSeat();
  bool _leaving = false;

  /// The story is over this screen.
  late final _payNote = ValueNotifier<bool>(widget.story.isNotEmpty);

  /// W2 switch: the ride's current method (server projection; app brand).
  late final RidePaymentMethod _payment = RidePaymentMethod(
    label: widget.paymentMethod,
    id: widget.paymentMethodId ?? AppScope.instance.ride.bookedPaymentMethodId,
    onChange: appRememberRidePayment,
  );

  /// Plan job 2: the method's name on the payment line.
  late final SearchPaymentName _payName = SearchPaymentName(_payment);

  /// Decided once, when the search starts: the "Pay in the car" card shows
  /// only on a ride paid in the car. A later change of method leaves it in
  /// its place, with other words ([rideCards]), so nothing jumps.
  late final bool _payInCarCard;

  /// rider-u106: "Try again" is creating the new booking. The screen must
  /// not be left meanwhile, or the new live search has no owner.
  bool _rebooking = false;

  /// rider-u107: the quote the rider confirmed for "Try again", kept while
  /// an uncertain booking is retried so it is not asked again.
  RideQuote? _rebookQuote;

  /// v0.18.174: the rider said yes to [_rebookQuote]'s higher price.
  bool _rebookPriceAccepted = false;

  /// The price of [_rebookQuote] the rider last saw: the amount of the
  /// Apple Pay / Google Pay sheet.
  Money? _rebookPrice;
  bool _cancelSheetOpen = false;
  bool _pickupEditOpen = false;
  final bool _detailsSheetOpen = false;
  bool _matchedPending = false;

  /// Tells an open "Cancel ride?" sheet that a driver accepted (RIDE-15).
  final ValueNotifier<bool> _driverMatched = ValueNotifier<bool>(false);
  final _RaiseLink _raise = _RaiseLink();

  /// v0.18.186: the optional reason picked on the cancel sheet.
  final ValueNotifier<String?> _cancelReason = ValueNotifier<String?>(null);

  /// Owner 2026-12-03: Movera Race, played inside the 4th card; it closes
  /// when a driver accepts.
  final MoveraRaceController _race = MoveraRaceController();
  final GlobalKey _raceCardStackKey = GlobalKey(debugLabel: 'race-card-stack');
  RideStatus? _terminalPending;

  /// 2026-11-27 (stuck Finding): a completed status seen while searching
  /// (the trip was accepted and finished while the app was away).
  RideStatus? _completedPending;
  bool _overlayOn = false;

  /// Whether the sheet is pulled up past its resting height; the collapse
  /// chevron is only offered then (AUD-3).
  /// job-rider-sheet-drag (owner 2026-12-03): a notifier, so crossing the
  /// threshold mid-drag rebuilds only the chevron, never the screen.
  final ValueNotifier<bool> _sheetExpanded = ValueNotifier<bool>(false);
  int _nearbyPaintKey = 0;

  /// Owner 2026-12-10 (map cars): the cars move like real cars.
  late final CarFleet _searchFleet = CarFleet(
    onFrame: _paintSearchCars,
    firstMoveSeconds: 3,
  );
  final SheetController _sheetController = SheetController();

  /// job-rider-sheet-drag: the 1 s search tick bumps this; only the panel
  /// body listens. The screen rebuilds only when its shape changes.
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  Object? _tickShape;

  /// The panel body rebuilds only when what it shows changed (not every
  /// second); the progress line alone follows [_tick].
  final ValueNotifier<int> _panelRev = ValueNotifier<int>(0);
  Object? _panelShape;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _raiseFailedBar;

  /// job-rider-sheet-drag: the map's markers/lines changed (the 400 ms
  /// rider pulse, nearby cars); only the map listens.
  final ValueNotifier<int> _mapBits = ValueNotifier<int>(0);

  /// Quick critically damped snap, soft rubber edge, light haptic on landing.
  late final MoveraSnapSheetPhysics _sheetPhysics = MoveraSnapSheetPhysics(
    onLanded: _onSheetLanded,
    reduceMotion: () =>
        mounted && (MediaQuery.maybeDisableAnimationsOf(context) ?? false),
  );

  /// True from a drag start until the sheet lands (stops never change then).
  bool _sheetMoving = false;

  @visibleForTesting
  bool get debugSheetMoving => _sheetMoving;

  /// Height of the small stop that shows the top of the cards (measured
  /// from the card stack once the sheet rests; null until then).
  Timer? _routeFitTimer;
  double? _fittedStop;

  /// Test hooks: route fits after a settle, and the last fit's padding.
  @visibleForTesting
  int debugRouteFits = 0;
  @visibleForTesting
  double? debugLastFitBottom;

  /// v0.18.186 (contract.json#upgradeWhileSearching): the server's upgrade
  /// price shown on the sheet; asked again when it runs out, and not before
  /// the server's retry time when it said "not yet".
  UpgradeQuote? _upgrade;

  /// v0.18.191 (contract.json#cancelFreeAnyTime.popup): the floating card
  /// shows once per search, until [_popupUntil] (the server's seconds).
  bool _popupShown = false;
  DateTime? _upgradeAvailableAt;
  DateTime? _popupUntil;
  int _popupSeconds = 0;
  Timer? _popupTimer;
  bool _upgradeAsking = false;
  bool _upgradeOff = false;
  DateTime _upgradeNextTry = DateTime.fromMillisecondsSinceEpoch(0);

  /// Green pickup pin (the rider waits there).
  BitmapDescriptor? _riderPuck;
  BitmapDescriptor? _destinationPin;
  Offset _pinAnchor = const Offset(0.5, 0.5);
  BitmapDescriptor? _driverCar;
  List<LatLng>? _roadRoutePoints;
  bool _roadApproximate = false;

  late String _pickupAddress;
  late LatLng _pickupPosition;
  late String _destinationAddress;
  late LatLng _destinationPosition;
  late List<RouteStop> _stops;

  // Owner 2026-11-23 (search screen): the rider's marker.
  late final SearchingRiderLocation _riderLocation =
      widget.riderLocation ?? const SearchingRiderLocation();
  GeoPoint? _riderFix;

  /// Job 16: the pin and its wave, step by step, blue (true) and grey.
  Map<bool, List<BitmapDescriptor>> _riderPins = const {};
  Map<bool, List<BitmapDescriptor>> _riderWaves = const {};
  int _pulseStep = 0;
  Timer? _pulseTimer;
  bool _shareSheetOpen = false;

  // Owner 2026-11-23 ("Justera"): the locked pickup and its edit mode.
  late final SearchingPickupEditor _pickupEditor =
      widget.pickupEditor ?? const SearchingPickupEditor();
  BitmapDescriptor? _adjustIcon;
  bool _editingPickup = false;
  LatLng _editTarget = const LatLng(0, 0);

  /// The map's zoom while the pickup is changed (the ground under the pin
  /// depends on it).
  double _editZoom = 16;

  /// The opening move is over: from now on [_editMinZoom] holds.
  bool _editOpened = false;
  Timer? _editOpenTimer;

  /// The map moves under the pin.
  bool _editMoving = false;

  /// The map moved and the address of where it rests is not there yet:
  /// Confirm waits, so point and address are always of the same place.
  bool _editSettling = false;

  /// Where [_editAddress] was read, and the height the pin was placed for.
  LatLng _editAddressAt = const LatLng(0, 0);
  double? _editHeight;
  String _editAddress = '';
  RouteChangeQuote? _editQuote;
  bool _editBusy = false;
  int _editSeq = 0;

  @override
  void initState() {
    super.initState();
    _payInCarCard = _payment.value == 'cash';
    _pickupAddress = widget.pickupAddress;
    _pickupPosition = widget.pickupPosition;
    _destinationAddress = widget.destinationAddress;
    _destinationPosition = widget.destinationPosition;
    _stops = List<RouteStop>.from(widget.stops);
    _sheetController.addListener(_syncSheetOverlay);
    moveraNavigationEpoch.addListener(_onNavigationChanged);
    RiderModeration.current.addListener(_onBlockChanged);
    setWebOverlayOpen(false);
    _match.onPayment = _payment.observeLive;
    _match.onLostRaiseMade = _onLostRaiseMade;
    _payment.addListener(_onPaymentChanged);
    _loadMapBits();
    unawaited(_prepareMapVisuals());
    unawaited(_prepareSearchMarks());
    unawaited(_readRiderFix());
    _startMatching(
      price: widget.price,
      discountMinor: widget.moveraDiscountMinor,
      searchStartedAt: widget.searchStartedAt,
      createdAt: widget.createdAt,
    );
    unawaited(_loadZoneConfig());
    // v0.18.6 (G4-E4): a new rider config version (config_published, e.g.
    // the admin changed the raise limit) or a refused raise reads the
    // zone's config again.
    final source = AppScope.instance.riderConfig;
    _configSource = source;
    if (source case final Listenable listenable) {
      listenable.addListener(_onConfigChanged);
    }
    _match.onRaiseLimitRefused = _onRaiseLimitRefused;
    // R-O2: a queued cancel the launch flush refused or dropped before this
    // screen existed (a cold restore) is told now.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final id = (_match.ownedRideId ?? AppScope.instance.ride.rideId)?.trim();
      if (!mounted || id == null || id.isEmpty) return;
      _cancelAskResume;
      unawaited(_askCancelAgain());
      final stale = ActiveRideController.takeQueuedCancelNotice(id);
      if (stale == true) {
        _showCancelNotice(rideJustChangedMessage);
      } else if (stale == false) {
        _showCancelNotice(context.l10n.driverAlreadyAccepted);
      }
    });
  }

  void _startMatching({
    double? price,
    DateTime? searchStartedAt,
    DateTime? createdAt,
    int? maxOfferMinor,
    int? bookedFareMinor,
    int? discountMinor,
    RideSnapshot? saved,
  }) {
    final effectivePrice =
        price ?? (_match.currentPrice > 0 ? _match.currentPrice : widget.price);
    // PROMOTIONS price: the discount of the trip this search is for.
    final effectiveDiscount =
        discountMinor ??
        (_match.currentPrice > 0
            ? _match.moveraDiscountMinor
            : widget.moveraDiscountMinor);
    _match.startFrom(
      pickupAddress: _pickupAddress,
      destinationAddress: _destinationAddress,
      pickupLat: _pickupPosition.latitude,
      pickupLng: _pickupPosition.longitude,
      destinationLat: _destinationPosition.latitude,
      destinationLng: _destinationPosition.longitude,
      rideType: saved?.rideType ?? _rideType,
      price: effectivePrice,
      currency: _currency,
      paymentMethod: _payment.label,
      walletAmountMinor: saved?.walletAmountMinor ?? _walletMinor,
      notes: widget.notes,
      stops: _stops,
      searchStartedAt: searchStartedAt,
      createdAt: createdAt,
      maxOfferMinor: maxOfferMinor,
      bookedFareMinor: bookedFareMinor,
      moveraDiscountMinor: effectiveDiscount,
      // v0.18.169: only while the places are the ones it was read for.
      routePolyline:
          _pickupPosition == widget.pickupPosition &&
              _destinationPosition == widget.destinationPosition &&
              _sameStopPlaces(_stops, widget.stops)
          ? widget.routePolyline
          : null,
      onTick: (_) {
        if (!mounted) return;
        _syncRaise();
        _syncPayNote();
        _nearbyOnTick();
        // job-rider-sheet-drag: the tick no longer rebuilds the whole screen
        // (one hitch per second while dragging); the panel body listens to
        // [_tick], the screen rebuilds only when its shape changes.
        final shape = Object.hash(
          _match.showPriceBump,
          _match.ride.rideId,
          _match.cancelled,
        );
        if (shape != _tickShape) {
          _tickShape = shape;
          setState(() {});
        } else {
          _tick.value++;
          final panel = Object.hash(
            _match.copy.headline,
            _match.copy.subtitle,
            _match.offerConfirmation,
            _match.showRaiseEntry,
            _match.currentPrice,
            _rideType,
            _match.moveraDiscountMinor,
            _match.maxOfferPrice,
            _match.editInFlight,
            _match.searchStep,
            _match.showStillLooking,
            _match.currency,
          );
          if (panel != _panelShape) {
            _panelShape = panel;
            _panelRev.value++;
          }
        }
        _syncSheetOverlay();
        unawaited(_refreshUpgrade());
      },
      onMatched: () {
        if (!mounted || _leaving) return;
        _payNote.value = false;
        _matchedPending = true;
        _driverMatched.value = true;
        _syncRaise();
        _drainDeferredNavigation();
      },
      onTerminal: (status) {
        if (!mounted || _leaving) return;
        _payNote.value = false;
        _terminalPending = status;
        _syncRaise();
        _drainDeferredNavigation();
      },
      onCompleted: (status) {
        if (!mounted || _leaving) return;
        _payNote.value = false;
        _completedPending = status;
        _syncRaise();
        _drainDeferredNavigation();
      },
      onCancelRefused: () {
        if (!mounted) return;
        setState(() {});
        if (_match.lastRefusalAsksAgain) return unawaited(_askCancelAgain());
        final id = _match.ownedRideId;
        if (id != null) ActiveRideController.takeQueuedCancelNotice(id);
        _showCancelNotice(
          _match.lastRefusalWasStale
              // R-O2: the queued cancel was dropped; the trip moved on.
              ? rideJustChangedMessage
              : context.l10n.driverAlreadyAccepted,
        );
      },
    );
  }

  bool get _routeIsCurrent => ModalRoute.of(context)?.isCurrent ?? true;

  void _onNavigationChanged() {
    if (!mounted) return;
    // NavigatorObserver notifications fire while Navigator is still locked.
    // A deferred match/terminal may need to push a route, so drain it only
    // after the current push/pop has fully committed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_routeIsCurrent) _payNote.value = false;
      _drainDeferredNavigation();
    });
  }

  void _drainDeferredNavigation() {
    if (!mounted ||
        _leaving ||
        !_routeIsCurrent ||
        _cancelSheetOpen ||
        _pickupEditOpen ||
        _shareSheetOpen ||
        _detailsSheetOpen) {
      return;
    }

    final completed = _completedPending;
    if (completed != null) {
      _completedPending = null;
      _terminalPending = null;
      _matchedPending = false;
      unawaited(_openCompleted(completed));
      return;
    }

    final terminal = _terminalPending;
    if (terminal != null) {
      _terminalPending = null;
      _matchedPending = false;
      unawaited(_handleTerminal(terminal));
      return;
    }

    if (_matchedPending) {
      _matchedPending = false;
      unawaited(_openWaiting());
    }
  }

  Future<void> _resumeFindingAfterDriverCancel() async {
    if (!mounted) return;
    // RIDE-8: a route change made on Waiting is saved to the ride snapshot
    // (and the server), not handed back here. Search again with the ride's
    // current route and price, not the ones this screen started with.
    // G25 step B (supervisor F2): take the trip map back before any await, so
    // it is never left without a seat while Waiting's route leaves.
    _takeTripMapBack();
    setState(() => _mapParked = false);
    final current = await _match.storedRide();
    if (!mounted) return;
    if (current != null) _adoptRoute(current);
    // N1: the method Waiting may have switched. The saved ride first, then
    // the session, which a switch writes first, so the session wins.
    _payment.adopt(current?.paymentMethodId);
    _payment.adopt(AppScope.instance.ride.bookedPaymentMethodId);
    final effectivePrice = current != null
        ? current.price
        : (_match.currentPrice > 0 ? _match.currentPrice : widget.price);
    // rider-u93: and the offer ceiling that route change set, not the one
    // the session kept from booking.
    final maxOfferMinor =
        current?.maxOfferMinor ?? _match.ownershipSnapshot?.maxOfferMinor;
    final bookedFareMinor =
        current?.bookedFareMinor ?? _match.ownershipSnapshot?.bookedFareMinor;
    _leaving = false;
    _cancelSheetOpen = false;
    _driverMatched.value = false;
    _pickupEditOpen = false;
    _overlayOn = false;
    _nearbyPaintKey = 0;
    setWebOverlayOpen(false);
    // G25 step B: the trip map came back from Waiting above (before the
    // await); its owner is attached again once it is shown (_onKeptMapResumed).
    // A new dispatch round: its own "still looking" mark.
    _startMatching(
      price: effectivePrice,
      discountMinor: current?.moveraDiscountMinor,
      searchStartedAt: DateTime.now(),
      maxOfferMinor: maxOfferMinor,
      bookedFareMinor: bookedFareMinor,
      saved: current,
    );
    _loadMapBits();
  }

  Future<void> _handleTerminal(RideStatus status) async {
    if (!mounted || _leaving) return;
    unawaited(UpgradePopupMemory.clear());
    // The search is over: nothing to change any more.
    _endPickupEdit(by: 'ended_by_search');
    if (status == RideStatus.cancelledByRider) {
      // The rider's own cancel (decision 245): one that waited offline
      // (RC-03), one whose event came before its answer, or one from another
      // phone. Always the rider's own end, never "Ride ended".
      await _finishCommittedCancel();
      return;
    }
    if (status == RideStatus.closed) {
      // As on the trip screen (rider-u52): paid and rated, a finished trip.
      _leaving = true;
      RideNavigator.home(context, status: status);
      return;
    }
    _leaving = true;
    setState(() {});
    final ended = _match.ownershipSnapshot;
    final canRetry =
        status == RideStatus.noDriverFound &&
        ended != null &&
        ended.categoryId != null &&
        ended.paymentMethodId != null;
    if (!canRetry) {
      await showRideTerminalStateSheet(context, status: status);
      if (!mounted) return;
      RideNavigator.home(context, status: status);
      return;
    }
    // RIDE-19: the server found no driver. Offer the same request again, or
    // a different route from "Where to?".
    var choice = await showNoDriverFoundSheet(context);
    while (mounted && choice == NoDriverChoice.tryAgain) {
      final outcome = await _requestAgain(ended);
      if (outcome == _Rebook.started) return;
      if (!mounted) break;
      if (outcome == _Rebook.declined) {
        // rider-u107: "Not now" on the new price, or no payment; the rider
        // decides again.
        choice = await showNoDriverFoundSheet(context);
        continue;
      }
      if (outcome != _Rebook.uncertain) break;
      // rider-u108: the new ride may exist on the server. The rider stays
      // here and may send the same booking again (same key, so never a
      // second ride) rather than being sent Home with a live ride unseen.
      choice = await showNoDriverFoundSheet(
        context,
        message: context.l10n.bookingUncertain,
      );
    }
    if (!mounted) return;
    RideNavigator.home(context, status: status);
  }

  /// Takes over [ride]'s route on this screen (without telling the server,
  /// which already has it).
  void _adoptRoute(RideSnapshot ride) {
    _pickupAddress = ride.pickupAddress;
    _pickupPosition = LatLng(ride.pickupLat, ride.pickupLng);
    _destinationAddress = ride.destinationAddress;
    _destinationPosition = LatLng(ride.destinationLat, ride.destinationLng);
    _stops = List<RouteStop>.from(ride.stops);
    _roadRoutePoints = null;
    _loadMapBits();
    if (_mapReady) unawaited(_refreshRoadRoute());
  }

  /// G25 step B: take the trip map back from Waiting. A map that is gone
  /// (Waiting built a new one) is replaced by a new one here, whose
  /// onMapCreated attaches it.
  void _takeTripMapBack() {
    if (!_mapSeat.handedOn) return;
    final back = _mapSeat.reclaim();
    _mapController = back;
    _mapReady = back != null;
  }

  /// G25: the map kept under a covering screen is this screen's again.
  void _onKeptMapResumed() {
    final controller = _mapController;
    if (controller == null || _mapParked) return;
    AppScope.instance.maps.attach(controller, owner: MapOwners.finding);
    unawaited(_refreshRoadRoute());
  }

  /// 2026-11-27 (stuck Finding): the trip ended while the app was away.
  /// Same Ride completed screen as a cold restore (RestoredSurface.complete),
  /// never the cancel flow.
  Future<void> _openCompleted(RideStatus status) async {
    if (!mounted || _leaving) return;
    unawaited(UpgradePopupMemory.clear());
    _leaving = true;
    _endPickupEdit(by: 'ended_by_search', back: false);
    final rideId = _match.ownedRideId ?? AppScope.instance.ride.rideId;
    _match.dispose();
    setWebOverlayOpen(false);
    AppScope.instance.maps.detach(owner: MapOwners.finding);
    try {
      await ActiveRideController().markCompleted(status);
    } catch (error) {
      AppLog.warning(
        'ride.finding.mark_completed_failed',
        extra: {'rideId': rideId, 'error': error.toString()},
      );
    }
    if (!mounted) return;
    final completed = RideCompleted(
      status: status,
      rideId: rideId,
      realtime: widget.realtime,
      showConnectionBanner: widget.realtime == null,
    );
    final navigator = Navigator.of(context);
    if (!navigator.canPop() &&
        RideRestoreCoordinator.instance.replaceRootSurface(
          completed,
          RestoredSurface.complete,
        )) {
      return;
    }
    unawaited(
      navigator.pushReplacement(
        RideStageTransition(
          completed,
          settings: const RouteSettings(name: AppRoutes.rideCompleted),
        ),
      ),
    );
  }

  Future<void> _openWaiting() async {
    if (!mounted || _leaving) return;
    _leaving = true;
    _endPickupEdit(by: 'ended_by_search', back: false);

    // Freeze and detach this map before the next map-heavy ride stage. Keeping
    // Finding alive but parked prevents SelectRide/Home from resuming their maps
    // underneath the active ride.
    _match.dispose();
    setWebOverlayOpen(false);
    AppScope.instance.maps.detach(owner: MapOwners.finding);
    // G25 step B: on a phone this map becomes Waiting's in Waiting's first
    // frame (no new map at "driver found"), so the push follows at once.
    final handedOn = _mapSeat.handOn();
    if (mounted) setState(() => _mapParked = true);
    if (!handedOn) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }

    final researchDriver = await Navigator.push<bool>(
      context,
      RideStageTransition(
        // T20 (3): the one road to the ride page, as a reopen takes it.
        RidePageRoad.of(
          RidePageRoad.accepted(
            pickupAddress: _pickupAddress,
            destinationAddress: _destinationAddress,
            pickupPosition: _pickupPosition,
            destinationPosition: _destinationPosition,
            rideType: _rideType,
            price: _match.currentPrice,
            moveraDiscountMinor: _match.moveraDiscountMinor,
            currency: _match.currency,
            paymentMethod: _payment.label,
            walletAmountMinor: _walletMinor,
            notes: widget.notes,
            stops: _stops,
            driver: _match.matchedDriver,
          ),
          realtime: widget.realtime,
        ),
        settings: const RouteSettings(name: AppRoutes.waitingForDriver),
      ),
    );
    if (!mounted || researchDriver != true) return;
    await _resumeFindingAfterDriverCancel();
  }

  /// Change the destination or the stops while searching: the new price is
  /// confirmed first, then the matching continues with the new route.
  Future<void> _changeRoute(
    BuildContext? sheetContext,
    RouteChangeEntry entry, {
    int? removeStop,
  }) async {
    if (_pickupEditOpen || _leaving) return;
    final ride = _ownedRide;
    if (ride == null) return;
    AppScope.instance.maps.detach(owner: MapOwners.finding);
    if (!mounted) return;
    setState(() {
      _mapParked = true;
      _pickupEditOpen = true;
    });
    if (sheetContext != null) {
      await popCurrentRouteAndWaitForExit(sheetContext);
      if (!mounted) return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final updated = removeStop != null
        ? await removeRouteStop(context, ride: ride, index: removeStop)
        : await openRouteChange(
            context,
            ride: ride,
            entry: entry,
            pickupLocked: _match.matchCount > 0,
            driverAccepted: _match.matchCount > 0,
          );
    if (!mounted) return;
    _applyRouteChange(updated);
    setState(() {
      _mapParked = false;
      _pickupEditOpen = false;
    });
    if (updated != null) {
      showRouteUpdated(
        context,
        driverAssigned: _match.matchCount > 0,
        paymentMethod: _payment.label,
        // rider-u36: the server's difference, as the sheet showed it.
        differenceKr: lastRouteDifferenceKr ?? updated.price - ride.price,
        currency: updated.currency,
        // PROMOTIONS price: the new price the rider pays.
        newPrice: updated.payPrice,
      );
    }
    if (_match.matchCount == 1) _matchedPending = true;
    _drainDeferredNavigation();
  }

  /// The owned ride with the CURRENT method (a route change after a switch
  /// prices and words it with the new one).
  RideSnapshot? get _ownedRide => _match.ownershipSnapshot?.copyWith(
    paymentMethod: _payment.label,
    paymentMethodId: _payment.isBrand ? _payment.value : null,
  );

  void _onPaymentChanged() {
    if (mounted) setState(() {});
  }

  /// S4: no switch once the search is over (leaving, an ended ride).
  bool get _searchEnded => _leaving || _terminalPending != null || !mounted;

  final RidePaymentOpening _payOpening = RidePaymentOpening();

  // The switch (page, controller, wallet sheet) loads on first use.
  Future<void> _changePayment(BuildContext sheet) => _payOpening.run(
    sheet,
    load: pay_switch.loadLibrary,
    open: (opened) => pay_switch.changeRidePayment(
      sheet,
      onOpen: opened,
      tripId: _match.ownedRideId ?? AppScope.instance.ride.rideId,
      method: _payment,
      // What the rider pays now (as the sheet's Price row).
      price: Money.fromLegacyMajor(
        _match.currentPrice > 0
            ? _match.payPrice
            : TripDiscount.payMajor(
                widget.price,
                widget.moveraDiscountMinor,
                widget.currency,
              ),
        _match.currency,
      ),
      walletAmountMinor: _walletMinor,
      pickupLat: _pickupPosition.latitude,
      pickupLng: _pickupPosition.longitude,
      ended: () => _searchEnded,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
    if (_payInCarCard) preparePayCardImage(context);
  }

  late final _cancelAskResume = AppLifecycleListener(
    onShow: () => unawaited(_askCancelAgain()),
    onResume: () => unawaited(_askCancelAgain()),
  );

  @override
  void dispose() {
    _cancelAskResume.dispose();
    _match.onPayment = null;
    _match.onLostRaiseMade = null;
    _payName.dispose();
    _payment.dispose();
    _searchFleet.dispose();
    _pulseTimer?.cancel();
    _editOpenTimer?.cancel();
    _popupTimer?.cancel();
    _routeFitTimer?.cancel();
    _covers.dispose();
    _tick.dispose();
    _payNote.dispose();
    _panelRev.dispose();
    _mapBits.dispose();
    _sheetExpanded.dispose();
    if (_configSource case final Listenable source) {
      source.removeListener(_onConfigChanged);
    }
    _match.onRaiseLimitRefused = null;
    moveraNavigationEpoch.removeListener(_onNavigationChanged);
    RiderModeration.current.removeListener(_onBlockChanged);
    _sheetController.removeListener(_syncSheetOverlay);
    _sheetController.dispose();
    _driverMatched.dispose();
    _mapSeat.dispose();
    _race.dispose();
    // Widget teardown is not a rider business action. Navigation, hot
    // reload, restoration, or parent replacement may dispose this surface
    // while the ride is still active; cancellation must happen only through
    // the explicit cancel flow.
    _match.dispose();
    setWebOverlayOpen(false);
    AppScope.instance.maps.detach(owner: MapOwners.finding);
    super.dispose();
  }

  final GlobalKey _sheetCardKey = GlobalKey(debugLabel: 'finding-sheet');
  String _shortPlace(String value) => shortenPlace(value);

  /// "Keep searching" to the server's "keep waiting?". The other answer is
  /// the normal cancel, which asks first ([_confirmCancel], decision 239).
  Future<void> _answerStep() async {
    setState(() {});
    final ok = await _match.answerKeepWaiting(wait: true);
    if (!mounted) return;
    setState(() {});
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.searchStepAnswerFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final mapReserve = 300.0 + _raise.lift;
    return PopScope(
      canPop: _leaving && !_rebooking,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_payNoteHolds()) _confirmCancel();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F5F1),
        body: SearchTextScope(
          child: Stack(
            // The screen's size, whatever stands on it: never nothing.
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                // Owner 2026-11-30: with the popup the sheet slides away and
                // the map takes the whole screen.
                // Owner 2026-12-04: map under the sheet; the fit pads it.
                bottom: 0,
                child: RepaintBoundary(
                  // G25 step A: on native the parked map stays mounted.
                  child: ParkableMap(
                    parked: _mapParked,
                    placeholder: const ColoredBox(color: Color(0xFFF6F5F1)),
                    onResumed: _onKeptMapResumed,
                    // G25 step B: the one trip map (Waiting takes it over).
                    child: RideStageMapSlot(
                      seat: _mapSeat,
                      placeholder: const ColoredBox(color: Color(0xFFF6F5F1)),
                      onAdopted: (controller) {
                        _mapReady = true;
                        _mapController = controller;
                        if (_mapParked) return;
                        _onKeptMapResumed();
                      },
                      builder: (context, sharedKey) => ValueListenableBuilder<int>(
                        valueListenable: _mapBits,
                        builder: (context, _, _) => LogoOverSheet(
                          // Point 18: the Google logo stands on the sheet (or
                          // on the card that is there instead).
                          height: media.size.height,
                          sheet: _sheetController,
                          covered: () => _coveredBelow(media),
                          covers: _covers,
                          // The still pin reads the ground of a still box.
                          fixedLift: _editingPickup ? _editMapLift : null,
                          builder: (context, padding) => CustomGoogleMap(
                            key: sharedKey ?? const ValueKey('finding-map'),
                            livePadding: padding,
                            // Owner, live test 2026-10-26 (N6): the booking and trip maps stay
                            // flat; the route is read from above, never along a tilted horizon.
                            tiltWithZoom: false,
                            minZoom: _editMinZoom,
                            initialPosition: CameraPosition(
                              target: _pickupPosition,
                              zoom: 14.0,
                            ),
                            markers: _markers,
                            polylines: _polylines,
                            circles: _editCircles,
                            polygons: _editPolygons,
                            onCameraMove: _onEditCameraMove,
                            onCameraIdle: () => unawaited(_onEditCameraIdle()),
                            myLocationEnabled: false,
                            myLocationButtonEnabled: false,
                            zoomControlsEnabled: false,
                            mapToolbarEnabled: false,
                            compassEnabled: false,
                            buildingsEnabled: false,
                            indoorViewEnabled: false,
                            tiltGesturesEnabled: false,
                            rotateGesturesEnabled: false,
                            mapType: MapType.normal,
                            onMapCreated: (controller) {
                              _mapReady = true;
                              _mapController = controller;
                              _mapSeat.noteCreated(controller);
                              AppScope.instance.maps.attach(
                                controller,
                                owner: MapOwners.finding,
                              );
                              unawaited(_refreshRoadRoute());
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Owner N2/A14: a leg without road (direct line): say so.
              if (!_mapParked &&
                  !_editingPickup &&
                  _roadRoutePoints != null &&
                  _roadApproximate)
                _approximateBadge(media, mapReserve + 24),
              if (_editingPickup) ..._editLayers(media),
              // M18: the banner stands 8 under the top row (the Safety Kit
              // button grows with the text), never over the button.
              // The banner follows the trip's live connection; once the
              // search is over (a committed cancel on its way Home) the
              // transport lets go of the trip, which is not a lost
              // connection to tell the rider about.
              if (!_editingPickup || !_leaving)
                Positioned(
                  top: media.padding.top + 8,
                  left: 12,
                  right: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_editingPickup)
                        PointerInterceptor(
                          child: Row(
                            children: [
                              // Owner 2026-12-23 (decision 293): no X here;
                              // cancelling is behind the ride card's three
                              // points. The chevron only collapses the sheet
                              // (AUD-3).
                              ValueListenableBuilder<bool>(
                                valueListenable: _sheetExpanded,
                                builder: (context, expanded, _) {
                                  if (!expanded) return const SizedBox.shrink();
                                  return MoveraIconButton.round(
                                    icon: Icons.keyboard_arrow_down_rounded,
                                    onPressed: () {
                                      if (!_sheetController.hasClient) return;
                                      _sheetController.animateTo(
                                        SheetOffset.absolute(
                                          _smallSheet(media),
                                        ),
                                        duration: MoveraDurations.large,
                                        curve: MoveraCurves.close,
                                      );
                                    },
                                    label: context.l10n.collapse,
                                  );
                                },
                              ),
                              // UI-10: the Safety Kit button gets the rest of the row
                              // (right-aligned) and never pushes past the screen edge.
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: SafetyKitMapButton(
                                    rideId: _match.ride.rideId,
                                    // G14: no driver yet, no trip: Call 112 only.
                                    driverAssigned: false,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        const SizedBox(height: 48),
                      if (!_leaving) ...[
                        const SizedBox(height: 8),
                        PointerInterceptor(
                          child: RealtimeConnectionBanner(
                            connection: AppScope.instance.realtime,
                            // proof5: the cancel commits under the sheet,
                            // before _leaving; the transport's release is no
                            // lost link.
                            hidden: () => _leaving || _match.cancelled,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (!_editingPickup)
                Positioned(
                  right: 12,
                  bottom: mapReserve + 16,
                  child: PointerInterceptor(
                    child: MoveraIconButton.round(
                      icon: Icons.my_location_rounded,
                      onPressed: _showPickup,
                      label: context.l10n.recenterMap,
                    ),
                  ),
                ),
              if (!_editingPickup)
                // Owner 2026-11-30: while the upgrade popup shows, the sheet
                // slides down off the screen (map + popup only) and comes
                // back to where it was when the popup closes.
                IgnorePointer(
                  key: const ValueKey('finding-sheet-slide'),
                  ignoring: _popupOn,
                  child: AnimatedSlide(
                    offset: _popupOn ? const Offset(0, 1) : Offset.zero,
                    duration: MoveraDurations.large,
                    curve: MoveraCurves.open,
                    onEnd: _sheetIsBack,
                    child: NotificationListener<SheetNotification>(
                      onNotification: _onSheetNotification,
                      child: SheetViewport(
                        child: Sheet(
                          controller: _sheetController,
                          initialOffset: SheetOffset.absolute(
                            _smallSheet(media),
                          ),
                          // job-rider-sheet-drag (owner 2026-12-03): 3 stops
                          // (small shows the top of the cards / half / full),
                          // fling > 500 px/s goes to the next stop, a slow
                          // release to the nearest; ~0.3 s critically damped
                          // settle, soft 18 px rubber edge, haptic on landing.
                          physics: _sheetPhysics,
                          snapGrid: MoveraSnapGrid(snaps: _searchSnaps(media)),
                          // N4: a drag on the sheet body moves the sheet (and scrolls
                          // the body once the sheet is up). Disabled, the body's scroll
                          // view swallowed every swipe and only the 22 px handle could
                          // open the sheet, so the raise card's Confirm stayed off
                          // screen.
                          scrollConfiguration: MoveraSheetMotion.scroll,
                          child: PointerInterceptor(
                            child: SizedBox(
                              // + white room under the content for the rubber
                              // edge (no band opens under the sheet).
                              height:
                                  _maxSheet(media) +
                                  MoveraSnapSheetPhysics.contentPad,
                              width: double.infinity,
                              // Owner 2026-11-23: full width, 28 px top, a soft
                              // upward shadow.
                              child: MapCover(
                                covers: _covers,
                                active: _sheetAway,
                                child: DecoratedBox(
                                  key: const ValueKey('finding-sheet-card'),
                                  decoration: riderSheetGround(
                                    shadow: const [
                                      BoxShadow(
                                        color: Color(0x1F162C36),
                                        blurRadius: 24,
                                        offset: Offset(0, -6),
                                      ),
                                    ],
                                  ),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(
                                        RiderLook.sheetRadius,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: SearchTextScope(
                                      child: Column(
                                        children: [
                                          const SizedBox(
                                            width: double.infinity,
                                            height: 22,
                                            child: Center(
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: RiderLook.handle,
                                                  borderRadius:
                                                      BorderRadius.all(
                                                        Radius.circular(99),
                                                      ),
                                                ),
                                                child: SizedBox(
                                                  width: 36,
                                                  height: 4,
                                                ),
                                              ),
                                            ),
                                          ),
                                          // Owner 2026-11-30 (v0.18.192): no radar
                                          // scan picture on any rider sheet.
                                          // job-rider-sheet-drag: only the body
                                          // follows the 1 s tick, in its own layer.
                                          Expanded(
                                            key: _sheetCardKey,
                                            child: RepaintBoundary(
                                              child: ListenableBuilder(
                                                listenable: Listenable.merge([
                                                  _panelRev,
                                                  _payName,
                                                ]),
                                                builder: (context, _) {
                                                  final copy = _match.copy;
                                                  return _panelBody(
                                                    (_match.elapsedSeconds / 90)
                                                        .clamp(0.08, 0.86),
                                                    copy.headline,
                                                    copy.subtitle,
                                                  );
                                                },
                                              ),
                                            ),
                                          ),
                                          const SizedBox(
                                            height: MoveraSnapSheetPhysics
                                                .contentPad,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // Bug 2026-11-30 (owner prod screenshot): the popup sat at
              // mapReserve (300) while the resting sheet is 332 + the bottom
              // inset, so the sheet drew over "Valid" and Switch. It is now the
              // top layer (after the sheet), over the map, with the sheet slid
              // away.
              if (_popupOn)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: media.padding.bottom + 24,
                  child: PointerInterceptor(
                    child: MapCover(
                      covers: _covers,
                      child: UpgradePopupCard(
                        quote: _upgrade!.paying(_match.moveraDiscountMinor),
                        categoryName: upgradeCategoryName(
                          _upgrade!.toCategoryId!,
                        ),
                        until: _popupUntil!,
                        seconds: _popupSeconds,
                        image: _zoneConfig?.searchingSheet.popupImage,
                        onClose: _closeUpgradePopup,
                        onSwitch: () {
                          _closeUpgradePopup();
                          unawaited(_switchUpgrade(context));
                        },
                      ),
                    ),
                  ),
                ),
              if (_rebooking)
                const Positioned.fill(
                  child: ColoredBox(
                    key: ValueKey('finding-rebooking'),
                    color: Color(0x33FFFFFF),
                    child: Center(
                      child: CircularProgressIndicator(color: RiderLook.blue),
                    ),
                  ),
                ),
              if (widget.story.isNotEmpty)
                Positioned.fill(
                  child: PayInCarNote(open: _payNote, slides: widget.story),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The pickup zone's config (Q6 raise steps, v0.18.6 raise limit), once
  /// read.
  RiderAppConfig? _zoneConfig;

  /// The config repository listened to for new versions.
  RiderConfigRepository? _configSource;

  Future<void> _loadZoneConfig() async {
    try {
      final config = await AppScope.instance.riderConfig.forTrip(
        currency: _currency,
        pickupLat: _pickupPosition.latitude,
        pickupLng: _pickupPosition.longitude,
      );
      if (!mounted || config == null) return;
      // v0.18.6 (G4-E4): the zone's raise limit (raisePrice.maxFactor).
      _match.raiseMaxFactor = config.raiseMaxFactor;
      setState(() => _zoneConfig = config);
    } catch (_) {
      // The seed's steps and the default limit stay.
    }
  }

  void _onConfigChanged() {
    if (!mounted) return;
    unawaited(_loadZoneConfig());
  }

  /// v0.18.6 (G4-E4): the server refused a raise as above the limit (the
  /// admin lowered it): the zone's document is asked for again.
  void _onRaiseLimitRefused() {
    final source = _configSource;
    if (source is ApiRiderConfigRepository) {
      final zoneId = _zoneConfig?.zoneId;
      if (zoneId != null && zoneId.isNotEmpty) {
        unawaited(source.refresh(zoneId).then((_) => _onConfigChanged()));
        return;
      }
    }
    _onConfigChanged();
  }

  /// The enabled raise steps of the trip's zone in [currency], whole units;
  /// the built-in seed's until the zone's config is read.
  List<int> _raiseSteps(String currency) =>
      PriceBumpCard.stepsFor(_zoneConfig, currency);
}
