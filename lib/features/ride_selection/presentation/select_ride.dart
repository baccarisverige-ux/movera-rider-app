import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_in_car_note.dart';
import 'package:movera_rider/features/payments/domain/paid_in_car.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/payments/application/profile_default_payment_store.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/payments/presentation/card_brand_label.dart';

import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/rider_zones_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_price_roll.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/ride_profile_chip.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:movera_rider/features/wallet/domain/rider_debt.dart';
import 'package:movera_rider/features/promotions/application/rider_promotion_controller.dart';
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/payments/presentation/card_hold_notice.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/ride_payment_opening.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart'
    deferred as pay_switch;
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_details_sheet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/airport/application/airport_repository.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/core/location/geocoding_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_flow.dart'
    show routeStopMarkers;
import 'package:movera_rider/core/maps/map_camera_motion.dart';
import 'package:movera_rider/core/maps/map_owners.dart';
import 'package:movera_rider/core/maps/route_polyline.dart';
import 'package:movera_rider/core/maps/sheet_camera_link.dart';
import 'package:movera_rider/core/maps/sheet_map_rule.dart';
import 'package:movera_rider/core/motion/sheet_spring.dart';
import 'package:movera_rider/features/ride_selection/presentation/push_chain.dart';
import 'package:movera_rider/features/top_rated/presentation/top_rated_row.dart';
import 'package:movera_rider/features/ride_booking/application/trip_route_line.dart';
import 'package:movera_rider/core/performance/route_transition_metrics.dart';
import 'package:movera_rider/core/web/web_overlay.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/application/airport_terminal_gone.dart';
import 'package:movera_rider/features/ride_selection/application/payment_refusal.dart';
import 'package:movera_rider/features/ride_selection/application/platform_pay_check.dart';
import 'package:movera_rider/features/ride_selection/application/ride_profile_switcher.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_payment.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/pickup/application/pickup_address.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/payments/domain/saved_card.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/reservations/presentation/same_ride_booked_dialog.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/reservations/application/scheduled_ride_checkout.dart';
import 'package:movera_rider/features/ride_selection/domain/booking_mode.dart';
import 'package:movera_rider/features/ride_selection/application/nearby_cars_controller.dart';
import 'package:movera_rider/features/ride_selection/application/live_eta_poller.dart';
import 'package:movera_rider/features/ride_selection/domain/live_pickup_eta.dart';
import 'package:movera_rider/features/ride_selection/domain/nearby_car.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
// CHOOSE-RIDE-REDESIGN R-4: the new top bar, address and pay row widgets.
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_profile_switch.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_pay_row.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_badge.dart';
import 'package:movera_rider/shared/styles/contrast.dart';
import 'package:movera_rider/features/ride_selection/presentation/top_bar_address.dart';
import 'package:movera_rider/features/ride_selection/presentation/top_bar_metro.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_fit_scheduler.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_map_owner.dart';
import 'package:movera_rider/features/ride_selection/presentation/widgets/select_ride_route_canvas.dart';
import 'package:movera_rider/core/config/zone_clock.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/features/ride_booking/application/sheet_coordinator.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/formatters/place_format.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/features/ride_selection/presentation/categories_split_parts.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/widgets/parkable_map.dart';
import 'package:movera_rider/shared/styles/route_style.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/ride_selection/presentation/not_here_view.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/saved_places/presentation/place_save_sheet.dart';
import 'package:movera_rider/shared/widgets/approximate_route_badge.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/features/ride_selection/presentation/card_debt_quote_line.dart';
import 'package:movera_rider/shared/widgets/safety_notice.dart';

export 'package:movera_rider/features/ride_selection/domain/booking_mode.dart';

part 'select_ride_booking_helpers.dart';
part 'select_ride_book_now.dart';
part 'select_ride_book_scheduled.dart';
part 'select_ride_booking_flow.dart';
part 'select_ride_footer.dart';
part 'select_ride_header.dart';
part 'select_ride_list.dart';
part 'select_ride_loaders.dart';
part 'select_ride_map_follow.dart';
part 'select_ride_map_layer.dart';
part 'select_ride_options.dart';
part 'select_ride_pickers.dart';
part 'select_ride_preferred.dart';
part 'select_ride_push.dart';
part 'select_ride_quotes.dart';
part 'select_ride_reveal.dart';
part 'select_ride_row_look.dart';
part 'select_ride_sheet_control.dart';
part 'select_ride_sheet_layer.dart';
part 'select_ride_stops.dart';
part 'select_ride_tile_lines.dart';
part 'select_ride_tiles.dart';
part 'select_ride_zone_check.dart';
part 'select_ride_loading_frame.dart';
part 'select_ride_top_bar.dart';
part 'select_ride_v38_style.dart';

class SelectRide extends StatefulWidget {
  const SelectRide({
    super.key,
    required this.pickupAddress,
    required this.destinationAddress,
    required this.pickupPosition,
    required this.destinationPosition,
    this.stops = const <String>[],
    this.stopPoints = const <GeoPoint?>[],
    this.bookingMode = BookingMode.now,
    this.lockBookingMode = false,
    this.initialScheduledFor,
    this.initialRideId,
    this.initialPaymentMethod,
    this.parentReservationId,
    this.editingReservationId,
    this.note,
    this.reservations,
    this.onScheduled,
    this.selection,
    this.booking,
    this.legal,
    this.realtime,
    this.zones,
    this.pickupAlreadyConfirmed = false,
    this.pickupIsFallback = false,
    this.geocoding,
    this.airports,
    this.nearbyCars,
    this.pickupEta,
    this.activeTrips,
    this.preferredCategoryId,
    this.offerSaveAddress,
    this.onAddStop,
  });

  static bool canPlanReturn(Reservation origin) =>
      origin.pickup.lat != null &&
      origin.pickup.lng != null &&
      origin.destination.lat != null &&
      origin.destination.lng != null;

  /// Return ride: reverse route, scheduled; needs both points (CODE-5).
  factory SelectRide.forReturnRide(
    Reservation origin, {
    Key? key,
    ReservationController? reservations,
    Future<void> Function(BuildContext context, String reservationId)?
    onScheduled,
  }) {
    if (!canPlanReturn(origin)) {
      throw ArgumentError.value(
        origin.reservationId,
        'origin',
        L10n.current.selectReturnNeedsPoints,
      );
    }
    final returnPickup = LatLng(
      origin.destination.lat!,
      origin.destination.lng!,
    );
    final returnDest = LatLng(origin.pickup.lat!, origin.pickup.lng!);
    return SelectRide(
      key: key,
      pickupAddress: origin.destination.label,
      destinationAddress: origin.pickup.label,
      pickupPosition: returnPickup,
      destinationPosition: returnDest,
      bookingMode: BookingMode.scheduled,
      lockBookingMode: true,
      initialScheduledFor: origin.pickupWallTime.add(const Duration(hours: 3)),
      initialRideId: origin.categoryId,
      initialPaymentMethod: origin.paymentBrand ?? origin.paymentMethod,
      parentReservationId: origin.reservationId,
      note: origin.note,
      reservations: reservations,
      onScheduled: onScheduled,
    );
  }

  final String pickupAddress;
  final String destinationAddress;
  final LatLng pickupPosition;
  final LatLng destinationPosition;
  final List<String> stops;

  /// rider-r5-36: the point of each of [stops] the rider picked (a
  /// suggestion or a map pin), same order; null where it must be located
  /// from its address.
  final List<GeoPoint?> stopPoints;
  final BookingMode bookingMode;
  final bool lockBookingMode;
  final DateTime? initialScheduledFor;
  final String? initialRideId;

  /// Saved place's fixed category: chosen here, Set pickup opens at once.
  final String? preferredCategoryId;

  /// A recent address that is not saved: the S3 save sheet offers it.
  final String? offerSaveAddress;
  final String? initialPaymentMethod;
  final String? parentReservationId;
  final String? editingReservationId;
  final String? note;
  final ReservationController? reservations;
  final Future<void> Function(BuildContext context, String reservationId)?
  onScheduled;

  /// Optional test seams; production uses the AppScope defaults.
  final RideSelectionController? selection;
  final BookingController? booking;
  final RiderLegalController? legal;
  final RideRealtime? realtime;
  final RiderZonesController? zones;
  final bool pickupAlreadyConfirmed;

  /// True when [pickupPosition] is only a default map point because the app
  /// had no location fix: Set location opens with its button disabled until
  /// the rider moves the pin or their location arrives.
  final bool pickupIsFallback;

  /// Looks the stops up; defaults to the app's geocoder.
  final GeocodingRepository? geocoding;

  /// AIRPORT-TERMINAL: the enabled airports (null = the app's).
  final AirportRepository? airports;

  /// Free cars around the pickup (§13); default `GET /rider/nearby-vehicles`.
  final NearbyCarsSource? nearbyCars;

  /// v0.18.204: the live pickup ETA; default `GET /rider/pickup-eta`.
  final PickupEtaSource? pickupEta;

  /// The rider's live trip; defaults to `GET /rider/trips/active`.
  final ActiveTripRepository? activeTrips;

  /// Job 7 idea 2 (owner 2026-12-01): the "+" in the top bar. Set by the
  /// flow that opened this screen; the screen closes and that flow reopens
  /// Plan your ride with a new empty stop. Null (the upgrade screen while
  /// finding a driver, or stops unsupported): no "+".
  final VoidCallback? onAddStop;

  @override
  State<SelectRide> createState() => _SelectRideState();
}

class _SelectRideState extends State<SelectRide>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const Color _ink = RiderLook.ink;
  static const Color _muted = RiderLook.muted;
  static const Color _line = RiderLook.line;

  /// Job 7 idea 2: the top bar's address field and "+" (mockup grey).
  static const Color _fieldGrey = Color(0xFFF1F1EF);
  static const Color _accent = RiderLook.blueText;
  static const Color _accentSoft = RiderLook.blueFill;

  // CHOOSE-RIDE-REDESIGN 6: the Select button, pure black.
  static const Color _cta = RiderLook.ink;

  /// Owner round 2: the chosen ride's strong outline.
  // Kept (Rule 21): v38 draws the chosen outline in _v38Green.
  // ignore: unused_field
  static const Color _selectedOutline = Color(0xFF0F1B2D);

  /// The small badge drawn over the category picture, by the catalog's
  /// glyph key. Unknown keys draw nothing.
  static IconData? _glyphIcon(String? key) => switch (key) {
    'bolt' => Icons.bolt_rounded,
    'pets' => Icons.pets_rounded,
    'car' => Icons.directions_car_rounded,
    'van' => Icons.airport_shuttle_rounded,
    'wheelchair' => Icons.accessible_rounded,
    'briefcase' => Icons.work_rounded,
    'plane' => Icons.flight_takeoff_rounded,
    'child' => Icons.child_care_rounded,
    'person' => Icons.person_rounded,
    'parcel' => Icons.inventory_2_rounded,
    _ => null,
  };

  /// Owner round 2: the free cars around the pickup, gliding between the
  /// server's answers.
  late final NearbyCarsController _nearby = NearbyCarsController(
    source:
        widget.nearbyCars ??
        NearbyCarsController.apiSource(AppScope.instance.api),
    // Owner TestFlight 2026-12-10: a car without a server heading faces
    // along the route line it stands on.
    roads: () => [
      if (_roadRoutePoints case final points?)
        [for (final p in points) GeoPoint(p.latitude, p.longitude)],
    ],
  );
  Timer? _glideTicker;

  /// v0.18.204 (contract.json#livePickupEta.app): feeds the time line only.
  late final LiveEtaPoller _liveEta = LiveEtaPoller(
    source: widget.pickupEta ?? LiveEtaPoller.apiSource(AppScope.instance.api),
    quoteMinutes: (id) => _selection.authoritativeQuotes[id]?.pickupMinutes,
  );

  void _onAnyPointer(PointerEvent event) {
    if (event is PointerDownEvent) _liveEta.touch();
  }

  void _onLiveEta() {
    if (!mounted) return;
    setState(() {});
    _syncLivePulse();
  }

  /// One animation drives every live dot (tiles repaint, never rebuild).
  late final AnimationController _livePulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    value: 1,
  );
  ({BitmapDescriptor right, BitmapDescriptor left})? _carIcons;

  /// Owner 2026-12-10 (map cars): the top-view car every nearby car uses.
  BitmapDescriptor? _carTopIcon;
  bool _appInForeground = true;
  late final bool _ownsSelection = widget.selection == null;
  late final RiderZonesController _zones =
      widget.zones ?? AppScope.instance.zones;
  late final RideSelectionController _selection =
      widget.selection ??
      RideSelectionController(
        bookingMode: widget.bookingMode,
        lockBookingMode: widget.lockBookingMode,
        paymentStore: ProfileDefaultPaymentStore(
          AppScope.instance.profilePaymentDefaults,
        ),
      );
  bool _mapReady = false;

  /// uat-r1/A14: the road pickup → stops → destination, and whether a leg had no road.
  List<LatLng>? _roadRoutePoints;
  bool _roadApproximate = false;
  Stopwatch? _nextMapReadyWatch;
  bool _mapMountScheduled = false;
  bool _mapParked = false;
  bool _overlayOn = false;
  bool _pickupConfirmed = false;
  bool _bookingInFlight = false;
  bool _preferredTried = false;
  bool _preferredOpened = false;
  late bool _preferredHidden = widget.preferredCategoryId != null;
  // The driver-notes block was removed (owner request); bags are asked
  // on Set pickup instead.
  RideNotes _notes = RideNotes.empty;
  late String _pickupAddress;
  late LatLng _pickupPosition;
  // ignore: unused_field
  GoogleMapController? _mapController;
  late final AnimationController _sheetSlide;
  BitmapDescriptor? _pickupPin;
  BitmapDescriptor? _destinationPin;
  BitmapDescriptor? _pickupTimePin;
  BitmapDescriptor? _destinationTimePin;
  String? _timePinKey;
  bool _openedAtMiddle = false;
  // One scrollable drives both the sheet and the list: dragging anywhere on
  // the sheet moves it between its stops, and once it is fully up the same
  // finger keeps scrolling the rides.
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();
  MediaQueryData? _media;
  double? _settledStop;

  late final RouteFitScheduler _fits = RouteFitScheduler(
    plan: () => _routeFitPlan(),
  );

  /// True while a finger moves the sheet (web overlay waits for settle).
  bool _sheetDragging = false;

  /// A drag on the fixed header, and where it started (0 low, 1 full).
  bool _headerDragging = false;
  double? _headerDragFrom;

  /// Fable F / risk: the LOW card's and the footer's measured heights.
  double? _lowCardHeight;
  double? _footerMeasured;
  bool? _stopRefitToLow; // a stop refit after a size change, pending

  /// Rider job 3 (Fable step 2c): a finger is on the sheet. A drag of the
  /// ride list is the sheet's own (DraggableScrollableSheet); its stop is
  /// guessed from the first move after the finger lifts.
  bool _sheetFingerDown = false;
  double? _liftExtent;

  /// The stop the camera started for at the lift (null: none guessed).
  double? _guessedStop;

  /// A finger stopped a slide fit: the camera re-frames after the lift.
  bool _cameraStoppedByFinger = false;

  /// The screen snapped the sheet itself at this lift (header, handle).
  bool _snapStartedAtLift = false;

  /// A camera move that goes with the sheet was started since the last
  /// finger down (a finger then stops it).
  bool _slideFitStarted = false;

  /// Fires when the sheet has not moved for a frame after a guessed lift.
  Timer? _sheetRest;

  void _onPromotionChanged() {
    if (mounted) setState(() {});
  }

  /// The rider's promotion (admin panel), shown on top of the list.
  RiderPromotion? get _promotion => AppScope.instance.promotion.active;

  ReservationController get _reservations =>
      widget.reservations ?? AppScope.instance.reservations;

  @override
  void initState() {
    super.initState();
    // Fable D: a promotion that arrives late shows its band at once.
    AppScope.instance.promotion.addListener(_onPromotionChanged);
    _pickupAddress = widget.pickupAddress;
    _pickupPosition = widget.pickupPosition;
    unawaited(_refreshRoadRoute());
    unawaited(_homePosition().then((home) => _homeKnown = home));
    unawaited(_lookUpPickupAirport());
    _nextMapReadyWatch = Stopwatch()..start();
    _pickupConfirmed = widget.pickupAlreadyConfirmed;
    // Q7: the pickup's zone decides the currency of every price here.
    _selection.currency = RiderZones.at(
      _pickupPosition.latitude,
      _pickupPosition.longitude,
    ).currency;
    if (RiderZones.known) _zoneRecheck.servedSeen = _pickupServedHere;
    _zones.addListener(_onZonesChanged);
    _sheetSlide = AnimationController(
      vsync: this,
      duration: MoveraDurations.sheetOpen,
      value: 1,
    );
    _sheetSlide.addListener(_syncSheetOverlay);
    _sheetController.addListener(_syncSheetSlide);
    _syncSheetOverlay();
    WidgetsBinding.instance.addObserver(this);
    _nearby.addListener(_onNearbyCars);
    _liveEta.addListener(_onLiveEta);
    // Any touch keeps the live ETA asking (a global route: same tree).
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onAnyPointer);
    unawaited(_loadCarIcons());
    if (RideProfileChip.enabled()) unawaited(_profile.read());
    if (widget.initialRideId != null) {
      final ride = _selection.rideByIdOrNull(widget.initialRideId!);
      if (ride != null) {
        _selection.selectRide(
          ride.id,
          ride.price,
          catalogCurrency: ride.currency,
        );
      }
    }
    _selection.onPriceMethodChanged = _onPriceMethodChanged;
    _selection.onHeldOffersShown = _onHeldOffersShown;
    _selection.ensureCatalogSelection();
    _catalogIds = _selection.rides().map((ride) => ride.id).toList();
    // Fresh categories from the server, without blocking: the known list
    // shows at once and the sheet rebuilds when the answer lands.
    _selection.catalogChanges?.addListener(_onCatalogChanged);
    unawaited(_selection.refreshCatalog());
    final paymentName = widget.initialPaymentMethod ?? _bookedPayment;
    _selection.bookedPayment = _bookedPayment;
    _selection.selectPaymentNamed(paymentName);
    _selection.awaitDefaultPayment();
    unawaited(_loadSavedCards(paymentName));
    if (widget.initialScheduledFor != null) {
      _selection.scheduleFor(widget.initialScheduledFor);
    } else if (widget.bookingMode == BookingMode.scheduled) {
      _selection.setBookingMode(BookingMode.scheduled);
    }
    _selection.takeBookingModeRequote();
    _loadQuotes();
    unawaited(_loadRoutePins());
    unawaited(_loadWalletBalance());
    unawaited(_loadZoneConfig());
  }

  /// The method of the booked ride being changed.
  String? get _bookedPayment {
    final id = widget.editingReservationId;
    final booked = id == null ? null : _reservations.byId(id);
    return booked?.paymentBrand ?? booked?.paymentMethod;
  }

  /// Owner 2026-11-10: the kept zone list is read again before "not here".
  final _zoneRecheck = _ZoneRecheck();

  /// The pickup zone's config: its payment methods (Q7) and time zone (Q9).
  RiderAppConfig? _zoneConfig;

  /// Ids of the catalog the sheet currently shows; a server answer with a
  /// different set (a category added in the admin panel) needs quotes for
  /// the new ids too.
  List<String> _catalogIds = const [];

  void _onCatalogChanged() {
    if (!mounted) return;
    final ids = _selection.rides().map((ride) => ride.id).toList();
    final sameIds =
        ids.length == _catalogIds.length &&
        List.generate(
          ids.length,
          (i) => ids[i] == _catalogIds[i],
        ).every((same) => same);
    setState(() {
      _catalogIds = ids;
      _selection.ensureCatalogSelection();
    });
    if (sameIds) return;
    // rider-u187: while a booking flow is open the list prices the
    // unconfirmed pickup and would replace the pin's price; the lock's
    // release prices the new ids.
    if (_bookingInFlight) {
      _catalogRequoteDeferred = true;
      return;
    }
    unawaited(_loadQuotes());
  }

  bool _catalogRequoteDeferred = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sheetSlide.duration = MoveraMotion.of(context, MoveraDurations.sheetOpen);
    if (!_openedAtMiddle) {
      // Opens at the middle stop: the route and about three rides.
      _openedAtMiddle = true;
      _sheetSlide.value = _midValue(MediaQuery.of(context));
    }
    if (!_mapMountScheduled) {
      _mapMountScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_mountMapWhenRouteSettles());
      });
    }
  }

  /// The top bar's measured height; null until its first layout
  /// (job 7 idea 2, select_ride_top_bar.dart).
  double? _searchBarHeight;

  /// The "+" was tapped: one hand-back, one Plan your ride.
  bool _addStopAsked = false;

  /// R3: never send "Current location" as the pickup name; use a dropped pin.
  String get _quotePickupLabel => isUnusablePickupLabel(_pickupAddress)
      ? droppedPinPickupAddress(_pickupPosition)
      : _pickupAddress;

  /// rider-u185: prices the rides again when their quotes run out, so the
  /// list never sits on a fare that is no longer offered.
  Timer? _expiryRequote;

  /// fastDispatch.clients: the next price round after a busy one (503 /
  /// 429 / timeout), at the server's Retry-After or a short backoff.
  Timer? _busyRequote;

  void _onQuotesExpired() {
    _expiryRequote = null;
    // While Set pickup is open the booking refreshes its own quote, and a
    // list load must not replace the pin's price; the lock's release
    // schedules again.
    if (!mounted || _bookingInFlight) return;
    setState(() {});
    unawaited(_loadQuotes());
  }

  /// ARCH-8: quotes carry the points, so the server prices the route itself.
  static GeoPoint _geoPoint(LatLng point) =>
      GeoPoint(point.latitude, point.longitude);

  /// Home's point (the "Near Home" spot on Set pickup), once known.
  LatLng? _homeKnown;

  /// The Home lookup's time limits; cancelled when the categories close.
  final List<Timer> _homeLimits = [];

  /// Fable 2026-12-15: the enabled airport at the pickup (with its points),
  /// asked when the categories open, so Set pickup opens straight on the
  /// airport screen with no circle; keyed by the pickup it was asked for.
  ({LatLng at, AirportPickup? airport})? _pickupAirport;

  /// The latest pin re-quote still in flight, so booking can wait for it.
  Future<RideQuote?>? _pinQuote;

  /// A pin quote was adopted for a point the rider has not confirmed yet.
  bool _pinQuoteAdopted = false;

  /// PICKUP-CIRCLE-300 (owner FINAL 2026-12-14: "The circle must stay
  /// around the first location"): the quote Set pickup opened with and
  /// its pickup; a pin back inside its circle books it while it is valid.
  ({RideQuote quote, LatLng at})? _circleRoot;

  /// A changed method is looked at once ([_onPriceMethodChanged]).
  bool _methodChangeSeen = false;

  /// The method changed while a booking flow is open: Set pickup's price is
  /// asked again.
  bool _pinPriceDue = false;

  /// A quote that is still good for the next [_quoteMargin], or null.
  static const _quoteMargin = Duration(seconds: 10);

  @override
  void dispose() {
    AppScope.instance.promotion.removeListener(_onPromotionChanged);
    _selection.onPriceMethodChanged = null;
    _selection.onHeldOffersShown = null;
    _selection.settleDefaultPayment();
    _zones.removeListener(_onZonesChanged);
    WidgetsBinding.instance.removeObserver(this);
    _glideTicker?.cancel();
    for (final limit in _homeLimits) {
      limit.cancel();
    }
    _nearby.removeListener(_onNearbyCars);
    _nearby.dispose();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onAnyPointer);
    _liveEta.removeListener(_onLiveEta);
    _liveEta.dispose();
    _livePulse.dispose();
    _carTick.dispose();
    _profile.dispose();
    _expiryRequote?.cancel();
    _busyRequote?.cancel();
    _fits.dispose();
    _sheetRest?.cancel();
    _selection.catalogChanges?.removeListener(_onCatalogChanged);
    if (_ownsSelection) _selection.dispose();
    _sheetSlide.removeListener(_syncSheetOverlay);
    _sheetController.removeListener(_syncSheetSlide);
    _sheetController.dispose();
    _sheetSlide.dispose();
    // The rows' elements hold the whole screen: a booked ride keeps none.
    _r5.push.slots.clear();
    _mapController = null;
    setWebOverlayOpen(false);
    AppScope.instance.maps.detach(owner: MapOwners.selectRide);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appInForeground = state == AppLifecycleState.resumed;
    _syncNearbyWatch();
    _syncLiveEta();
    // A busy retry that fell due while the app was away runs now.
    if (_appInForeground &&
        _busyRequote == null &&
        _selection.busyRetry.nextWait != null &&
        !_bookingInFlight) {
      unawaited(_loadQuotes());
    }
  }

  bool _nearbySyncScheduled = false;

  /// Ticks the map (only the map) to redraw the nearby cars.
  /// A booked ride's Payment page: one tap = one page.
  late final RidePaymentOpening _payOpening = RidePaymentOpening()
    ..addListener(() {
      if (mounted) setState(() {});
    });

  /// The Personal / Business button of the payment line.
  late final RideProfileSwitcher _profile =
      RideProfileSwitcher(
        loadBusiness: RideProfileChip.loadBusiness,
        saveBusiness: RideProfileChip.saveBusiness,
        methodOf: (business) async =>
            (await AppScope.instance.profilePaymentDefaults.defaultFor(
              business ? RideProfileKind.business : RideProfileKind.personal,
            )).brand,
        useMethod: _useProfileMethod,
        maySwitch: () => mounted && !_bookingInFlight,
      )..addListener(() {
        if (mounted) setState(() {});
      });
  final ValueNotifier<int> _carTick = ValueNotifier<int>(0);

  void _syncSheetOverlay() {
    if (_sheetDragging) return;
    // Hysteresis around the low stop, so a sheet resting near it does not
    // flip the map's pointer events back and forth.
    final v = _sheetSlide.value;
    final cover = _overlayOn ? v > 0.02 : v > 0.05;
    if (cover == _overlayOn) return;
    _overlayOn = cover;
    setWebOverlayOpen(cover);
  }

  void _selectRide(String id) {
    // rider-u189: the booking under way has captured its ride.
    if (_bookingInFlight) return;
    _RideOption? selected;
    for (final ride in _allRides) {
      if (ride.id == id) {
        selected = ride;
        break;
      }
    }
    if (selected == null) return;
    _keepMiddle();
    setState(() {
      _selection.selectRide(
        selected!.id,
        selected.price,
        catalogCurrency: selected.currency,
      );
    });
  }

  /// Owner round 2: two groups like the other ride apps, each in catalog
  /// order: the everyday rides first, then the premium and special ones.
  static const _premiumGroup = {
    'premium',
    'business',
    'electric',
    'pet',
    'kids',
    'child_seat',
  };

  // CHOOSE-RIDE-REDESIGN 2: today x 1.12 (78 -> 87.4, rounded).
  static const double _rowHeight = 87;

  /// The sheet's fixed top: the handle (22), the promotion line or the
  /// title, and the line under them.
  // Kept (Rule 21): the v38 sheet has no title.
  // ignore: unused_field
  static const double _titleHeight = 42;
  static const double _promotionLineHeight = 44;

  /// RIDER-CHOOSE-RIDE-V38 (Fable fix 6): the live pulse stays off.
  static const bool _livePulseOn = false;

  /// Mockup v3: a 22 pt handle row; Fable B (a): its 44 pt touch area
  /// overlaps the first card's top padding.
  // Owner 2026-12-10 (competitor image 2): the handle row 13: the 5 pt
  // handle 8 under the sheet's top (was 16).
  static const double _handleHeight = 13;
  // Kept (Rule 21): the handle's touch area is the 23 pt strip above the
  // first card now (owner 2026-12-10).
  // ignore: unused_field
  static const double _handleTouch = 44;

  /// Fable D: how much of the promo band shows above the sheet.
  static const double _promoBandShown = 28;

  /// Owner 2026-12-22 (approved picture, plan job 10): the promotion row on
  /// top of the white sheet, how much lower the full stop is with it (the
  /// row sits just under the clock), and the row above the first card with
  /// no grab line ([_handleHeight] less 8).
  static const double _promoRowHeight = 40;
  static const double _promoFullDrop = 34;
  static const double _promoHandleHeight = 5;

  /// Mirrors the sheet's position onto [_sheetSlide] (0 = low stop, 1 = full),
  /// which the list, the filters, the map framing and the web overlay follow.
  void _syncSheetSlide() {
    // A stop resized during build (LOW card, debt line): follow after it.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncSheetSlide();
      });
      return;
    }
    final media = _media;
    if (media == null || !_sheetController.isAttached) return;
    final minSheet = _minSheet(media);
    final range = _maxSheet(media) - minSheet;
    if (range <= 0) return;
    // The push first: it says how far the sheet is held back at a touch, and
    // everything that follows the sheet follows the DRAWN sheet.
    _r5GlideSelected();
    final hold = _pushHold();
    _r5.hold.value = hold;
    final drawn = _sheetController.pixels + hold;
    final slide = ((drawn - minSheet) / range).clamp(0.0, 1.0);
    // At a stop exactly 0 or 1 (rounding left 2e-16 at LOW: the footer's
    // strip was not fully clear).
    _sheetSlide.value = slide < 1e-9
        ? 0
        : slide > 1 - 1e-9
        ? 1
        : slide;
    if (_r5.middle != null &&
        (_sheetSlide.value == 0 || _sheetSlide.value > 0.98)) {
      // At another stop: the middle one is counted anew.
      _r5.middle = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    final mid = _midValue(media);
    final reveal = mid <= 0 ? 1.0 : (_sheetSlide.value / mid).clamp(0.0, 1.0);
    _r5.foot.value = _chosenFoot(reveal);
    _r5.sheetTop.value = media.size.height - drawn - _promoBandRise;
    _mapFollowsTheSheet();
  }

  /// Owner round 3: while the sheet snaps to a stop, the camera already
  /// frames the route for that stop, so the map moves with the sheet
  /// instead of after it.
  double? _fitSlideTarget;

  Future<List<RouteStop>>? _stopsLookup;

  /// The stops that made it into the quote, for the map and the header.
  List<RouteStop> _locatedStops = const [];

  /// UI-04: which stops the price leaves out, said where the stops are
  /// shown (under the destination), so it never covers Book.
  String? _stopsNotice;
  bool _stopsRetry = false;

  @override
  Widget build(BuildContext context) {
    // L-a R1/R3 (owner Q5 A): a live build before the server's zones: no
    // sample zone, no price; an error with Retry when the read fails.
    if (!RiderZones.known) return _checkingAreaFrame();
    // v0.11.0 §21: outside every open zone there is nothing to book. The
    // server's quote answer is final; a pickup outside the kept list is
    // checked against a fresh read first (owner 2026-11-10).
    if (_selection.notServed) return const NotHereView();
    if (_preferredHidden) return _preferredHolding();
    if (!_pickupServedHere) {
      return _zoneRecheckGate() ?? const NotHereView();
    }
    final media = MediaQuery.of(context);
    _media = media;
    _settledStop ??= _midValue(media);
    _syncTimePins();
    _keepMapOnSheet(media);
    _scheduleNearbySync();
    final showLiveMap = _mapReady && !_mapParked;
    // G25: the map exists (mounted, maybe parked) once the route settled.
    final mapMounted = _mapReady;
    final minSheet = _minSheet(media);
    // Owner 2026-11-18: the two-part open (header down, sheet up).
    final split = CategoriesSplit.maybeOf(context);
    return PopScope(
      onPopInvokedWithResult: _onRoutePop,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F5F1),
        body: Stack(
          children: [
            _mapLayer(minSheet, mapMounted),
            // Owner N2/A14: a leg without road (direct line): say so.
            if (showLiveMap && _roadRoutePoints != null && _roadApproximate)
              Positioned(
                left: 12,
                bottom: minSheet + 12,
                child: const ApproximateRouteBadge(),
              ),
            _topBarLayer(media, split),
            ..._sheetLayers(media, minSheet, split),
            if (widget.offerSaveAddress != null) _saveSheetLayer(),
          ],
        ),
      ),
    );
  }

  /// [child] grows in from the top and fades in as [detail] goes 0 → 1;
  /// only this wrapper follows the sheet, [child] is built once.
  static Widget _reveal(Animation<double> detail, Widget child) {
    return AnimatedBuilder(
      animation: detail,
      builder: (context, child) => ClipRect(
        child: Align(
          alignment: Alignment.topLeft,
          heightFactor: detail.value,
          child: child,
        ),
      ),
      child: FadeTransition(opacity: detail, child: child),
    );
  }

  static const Color _teal = Color(0xFF1DA298);

  /// The promotion's text colour: teal dark enough to read on white.
  static const Color _tealText = Color(0xFF117C74);
}
