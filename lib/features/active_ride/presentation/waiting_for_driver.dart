import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/wallet/domain/wallet_split.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_profile_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/ride_booking/application/share_location_memory.dart';
import 'package:movera_rider/core/realtime/trip_calls_on.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/ride_sheet_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_contact.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/active_ride/presentation/trip_pin_card.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:movera_rider/core/app_update/ride_live_signal.dart';
import 'package:movera_rider/features/fee_payment/presentation/pay_fee_button.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/config/driver_profile_settings.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_on_way_card.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_fee_counter.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/promotions/domain/offer_method.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, SystemUiOverlayStyle;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/search_payment_name.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/ride_payment_opening.dart';
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart'
    deferred as pay_switch;
import 'package:movera_rider/features/active_ride/presentation/route_change_flow.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart'
    show RideSnapshot, RouteChangeController, RouteChangeException;
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/router/home_history_observer.dart';
import 'package:movera_rider/app/router/ride_navigator.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_payment.dart';
import 'package:movera_rider/features/booking/presentation/search_again_payment.dart';
import 'package:movera_rider/features/pickup/application/pickup_address.dart';
import 'package:movera_rider/features/ride_booking/application/sheet_coordinator.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/maps/geo_distance.dart';
import 'package:movera_rider/core/maps/car_motion.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/maps/map_owners.dart';
import 'package:movera_rider/core/maps/route_polyline.dart';
import 'package:movera_rider/core/motion/bearing.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/web/web_overlay.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/active_ride/application/long_ride_controller.dart';
import 'package:movera_rider/features/active_ride/application/pickup_move_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/long_ride_prompt.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart'
    show liveLocationSenders;
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/ride_fix_watch.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_location_tools.dart';
import 'package:movera_rider/features/finding_driver/presentation/share_location_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/cancel_fee_texts.dart';
import 'package:movera_rider/features/active_ride/presentation/trip_terms_note.dart';
import 'package:movera_rider/features/active_ride/presentation/cancel_preview_note.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/leg_route_hub.dart';
import 'package:movera_rider/core/contracts/cancel_fee.dart';
import 'package:movera_rider/core/contracts/trip_terms.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_sheet_bits.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/features/messages/domain/trip_messages_transport.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/features/driver_arriving/application/driver_tracking_controller.dart';
import 'package:movera_rider/features/driver_arriving/presentation/driver_profile_page.dart';
import 'package:movera_rider/features/finding_driver/domain/cancellation_reason.dart';
import 'package:movera_rider/features/finding_driver/domain/driver_eta.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/active_ride/application/trip_pin.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_cancelled_notice.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_terminal_state_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/reservations/application/reservation_error_message.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/reservations/presentation/card_renewal_note.dart';
import 'package:movera_rider/features/payments/application/card_renewal_confirm.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/messages/presentation/trip_call.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride_geometry.dart';
import 'package:movera_rider/features/active_ride/presentation/trip_arrival.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/domain/ride_check_monitor.dart';
import 'package:movera_rider/features/safety/domain/ride_check_record.dart';
import 'package:movera_rider/features/safety/domain/safety_event.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/core/maps/fit_in_rect.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/design_system/motion/movera_sheet_physics.dart';
import 'package:movera_rider/shared/design_system/motion/sheet_driven.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/design_system/movera_icon_button.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/logo_over_sheet.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/widgets/parkable_map.dart';
import 'package:movera_rider/shared/widgets/realtime_connection_banner.dart';
import 'package:movera_rider/shared/widgets/ride_stage_map.dart';
import 'package:movera_rider/shared/widgets/safety_notice.dart';
import 'package:movera_rider/shared/styles/route_style.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_sheet.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:smooth_sheets/smooth_sheets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/core/contracts/on_trip.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_pending_card.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/wallet/domain/rider_debt.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

import 'route_change_outcome_text.dart';
import 'top_row_height_probe.dart';

part 'waiting_for_driver_alerts.dart';
part 'waiting_for_driver_camera.dart';
part 'waiting_for_driver_cancel.dart';
part 'waiting_for_driver_changes.dart';
part 'waiting_for_driver_chat.dart';
part 'waiting_for_driver_compact_row.dart';
part 'waiting_for_driver_details.dart';
part 'waiting_for_driver_feed.dart';
part 'waiting_for_driver_layout.dart';
part 'waiting_for_driver_live.dart';
part 'waiting_for_driver_location.dart';
part 'waiting_for_driver_long_ride.dart';
part 'waiting_for_driver_map.dart';
part 'waiting_for_driver_research.dart';
part 'waiting_for_driver_screen.dart';
part 'waiting_for_driver_setup.dart';
part 'waiting_for_driver_here.dart';
part 'waiting_for_driver_sheet.dart';
part 'waiting_for_driver_stages.dart';
part 'waiting_for_driver_terminal.dart';
part 'waiting_for_driver_trip.dart';
part 'waiting_for_driver_widgets.dart';

/// What the trip screen's three dots open
/// ([WaitingForDriver.detailsAction]).
enum DetailsAction { routeScreen, movePickup, refused }

class _WaitingForDriverState extends State<WaitingForDriver>
    with RideScreenLive<WaitingForDriver> {
  late final ActiveRideController _ride =
      widget.controller ?? ActiveRideController();
  late final DriverTrackingController _tracking = DriverTrackingController(
    realtime: widget.realtime,
    pickupLat: widget.pickupPosition.latitude,
    pickupLng: widget.pickupPosition.longitude,
    destinationLat: widget.destinationPosition.latitude,
    destinationLng: widget.destinationPosition.longitude,
    persistRideSnapshot: widget.persistRideSnapshot,
  );
  late final CameraPosition _initialPosition;
  final SheetController _sheetController = SheetController();

  /// Point 18: sheets of other routes that stand over this map.
  final MapCovers _covers = MapCovers();
  final GlobalKey<_WaitingRideMapState> _mapKey =
      GlobalKey<_WaitingRideMapState>(debugLabel: 'waiting-ride-map');
  bool _leaving = false;
  bool _completedOpened = false;
  bool _arrivalAnnounced = false;
  bool _shareForgotten = false;

  /// rider-u49: whether the saved "already announced" flag was read yet.
  bool _arrivalFlagRead = false;
  bool _researching = false;
  bool _overlayOn = false;
  bool _mapParked = false;
  bool _modalHandoffInProgress = false;
  bool _arrivedSheetShowing = false;
  Route<Object?>? _arrivedSheetRoute;

  /// The once-only "Share your location" sheet while it is open, and whether
  /// the ride closed it (then he did not answer).
  Route<Object?>? _shareAskRoute;
  bool _shareAskClosed = false;

  /// rider-r5-26: which arrived sheet [_arrivedSheetShowing] is about. A
  /// replaced driver's sheet closes after the new one opened; its close
  /// must not clear the new one's state.
  int _arrivedSheetToken = 0;
  bool _cancelling = false;

  /// rider-29: the cancel or end-early request is out. Back must not pop
  /// this screen meanwhile: the answer would be dropped on `!mounted`, a
  /// confirmed cancel would never go Home and a refused one would leave
  /// the ride with no screen.
  bool _cancelInFlight = false;
  StreamSubscription<({String rideId, bool stale})>? _outboxSub;
  RideStatus? _pendingStageStatus;
  String _sheetSignature = '';

  /// Waiting messages still to show, and the one on the screen.
  final List<String> _alertQueue = [];
  _WaitingAlertUp? _alertUp;
  Timer? _alertTimer;
  late final AppLifecycleListener _alertResume;

  // The live route: starts from the widget, changes when the rider edits it.
  late String _pickupAddress = widget.pickupAddress;
  late LatLng _pickupPosition = widget.pickupPosition;
  late String _destinationAddress = widget.destinationAddress;
  late LatLng _destinationPosition = widget.destinationPosition;
  late List<RouteStop> _stops = List<RouteStop>.from(widget.stops);

  /// G26 / G-S6: when this screen first saw the trip running; the planned
  /// arrival is counted from it until the live ETA arrives.
  DateTime? _tripStartedAt;
  bool _routeEditOpen = false;

  /// v0.18.9: a withdraw of the pending route change is on its way.
  bool _routeWithdrawing = false;
  String? _routeChangeShown;

  /// Plan job 21: the longer-ride question, once the server asked it.
  LongRidePrompt? _longRide;

  /// Natural height of the sheet's content; the full stop ends there.
  double? _contentHeight;

  /// The driver sheet (accept until pickup): its measured stops, the stop it
  /// rests at (0 closed, 1 open, 2 pulled up), and whether it already opened
  /// by itself on this ride.
  _HereSizes? _hereSizes;
  int _hereAt = 0;
  bool _hereSelfOpened = false;

  /// From the closed sheet up to the trip panel's stop, as the trip starts.
  bool _tripRising = false;
  bool? _hereShown;
  bool _hereProfileOpening = false;
  ScrollController? _hereScroll;
  final ValueNotifier<bool> _hereScrolled = ValueNotifier<bool>(false);
  final GlobalKey _hereListKey = GlobalKey(debugLabel: 'here-list');
  final GlobalKey _hereLastKey = GlobalKey(debugLabel: 'here-last-closed');
  final GlobalKey _hereContactKey = GlobalKey(debugLabel: 'here-contact');
  late final MoveraSnapSheetPhysics _herePhysics = MoveraSnapSheetPhysics(
    onLanded: _onSheetLanded,
    settle: _WaitingHere.spring,
    reduceMotion: () =>
        mounted && (MediaQuery.maybeDisableAnimationsOf(context) ?? false),
  );
  final GlobalKey _headerKey = GlobalKey(debugLabel: 'waiting-header');
  final GlobalKey _panelKey = GlobalKey(debugLabel: 'waiting-panel-body');

  /// The stop the sheet last came to rest at (for the camera). A notifier:
  /// job-rider-sheet-drag (owner 2026-12-03) - only the map listens, so the
  /// settle reframes the map once without rebuilding the screen.
  final ValueNotifier<double?> _settledSheet = ValueNotifier<double?>(null);

  /// M18: the top row's height (48 until it reports), for the banners.
  final ValueNotifier<double> _topRowHeight = ValueNotifier<double>(48);
  Timer? _settleTimer;

  /// job-rider-sheet-drag: true from a drag start until the sheet lands; no
  /// settle, reframe or stop change happens while it is true.
  bool _sheetMoving = false;

  /// False from any sheet move until it has been still for 140 ms (settle
  /// timer) or a user release landed.
  bool _sheetAtRest = true;
  double? _lastSyncedOffset;

  @visibleForTesting
  bool get debugSheetMoving => _sheetMoving;

  @visibleForTesting
  double? get debugHereOpen => _hereSizes?.open;

  @visibleForTesting
  set debugHereOpen(double? value) =>
      _hereSizes = (closed: value!, open: value, whole: value);

  @visibleForTesting
  void debugMeasureContent() => _measureContent();

  /// Quick critically damped snap, soft rubber edge, light haptic on landing.
  late final MoveraSnapSheetPhysics _sheetPhysics = MoveraSnapSheetPhysics(
    onLanded: _onSheetLanded,
    reduceMotion: () =>
        mounted && (MediaQuery.maybeDisableAnimationsOf(context) ?? false),
  );

  /// job-rider-sheet-drag: the fade gates (pointer/semantics, compact row in
  /// the tree) flip only when crossed, not every drag frame.
  final ValueNotifier<bool> _revealOpen = ValueNotifier<bool>(true);
  final ValueNotifier<bool> _compactOn = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _compactTappable = ValueNotifier<bool>(false);

  RideRealtime get _realtime =>
      widget.realtime ?? AppScope.instance.rideRealtime;
  String? get _rideId => widget.rideId ?? AppScope.instance.ride.rideId;

  /// W2 switch: the ride's current method (server projection; app brand).
  /// The sheet and the in-trip lines read [RidePaymentMethod.label].
  late final RidePaymentMethod _payment =
      RidePaymentMethod(
        label: widget.paymentMethod,
        id: AppScope.instance.ride.rideId == _rideId
            ? AppScope.instance.ride.bookedPaymentMethodId
            : null,
        onChange: appRememberRidePayment,
      )..addListener(() {
        if (mounted) setState(() {});
      });

  /// Row L-LIVE-CARD-RENEWAL-NOTE: the booked ride's card note, from the
  /// booked ride, then from the live payment news that carries it.
  late CardRenewal? _cardRenewal = widget.cardRenewal;

  /// Set after a change or confirm that worked: the note goes (L 09:17)
  /// until news names a refusal again.
  bool _renewalSettled = false;

  /// The note shown now: the booked ride's current one when this is a
  /// booked ride, else the live news'; none after a change that worked.
  CardRenewal? get _shownRenewal {
    if (_renewalSettled) return null;
    final now = widget.cardRenewalNow;
    return now != null ? now() : _cardRenewal;
  }

  void _observePayment(Map<Object?, Object?> payment) {
    _payment.observeLive(payment);
    // The news carries cardRenewal while there is one; without it the
    // ride's hold is fine again (contract 0.18.252 renewalRefused.state).
    final renewal = CardRenewal.fromWire(payment['cardRenewal']);
    if (!mounted) return;
    setState(() {
      _cardRenewal = renewal;
      if (renewal != null) _renewalSettled = false;
    });
  }

  /// The pickup zone's pay in the car, read once (null = not known).
  bool? _zoneCash;

  Future<void> _readZoneCash() async {
    final read = widget.payInCarOffered;
    if (read == null) return;
    bool? cash;
    try {
      cash = await read();
    } catch (_) {
      cash = null;
    }
    if (mounted && cash != null) setState(() => _zoneCash = cash);
  }

  void _onRenewalChanged() {
    if (!mounted) return;
    setState(() {
      // A ride read that names a refusal again shows it again.
      if (widget.cardRenewalNow?.call() == null) _renewalSettled = false;
    });
  }

  void _settleRenewal() {
    if (mounted) setState(() => _renewalSettled = true);
  }

  /// Change payment method from the note: a new method that took = done.
  Future<void> _changeRenewalCard(BuildContext sheet) async {
    final before = _payment.value;
    final change = widget.changeRidePaymentFor;
    await (change == null ? _changePayment(sheet) : change(sheet, _payment));
    if (_payment.value != before) _settleRenewal();
  }

  /// Decision 122 on the live page: the same card again (holdReconfirm),
  /// read first; a failure is told with the switch's own words.
  Future<void> _confirmRenewalCard() async {
    final id = _rideId;
    final brand = _payment.isBrand ? _payment.value : widget.paymentBrand;
    if (id == null || brand == null || brand.isEmpty) return;
    final l10n = context.l10n;
    String? failure;
    try {
      failure = await (widget.cardConfirm ?? CardRenewalConfirm.app()).run(
        tripId: id,
        label: _payment.label,
        brand: brand,
        price: Money.fromLegacyMajor(_price, widget.currency),
        l10n: l10n,
        onConfirmed: _settleRenewal,
      );
    } catch (error, stack) {
      // Recorded, as the booked ride page does (L 09:17).
      AppScope.instance.crashes.record(
        error,
        stack,
        operation: 'live_ride.card_renewal_confirm',
      );
      failure = l10n.tryAgain;
    }
    if (failure != null && mounted) MoveraToast.show(context, failure);
  }

  /// The method's name, also for a card chosen during the ride.
  late final SearchPaymentName _payName = SearchPaymentName(_payment)
    ..addListener(() {
      if (mounted) setState(() {});
    });

  final RidePaymentOpening _payOpening = RidePaymentOpening();

  /// The trip chat on the live wire: read once, then kept current by the
  /// trip stream's `message` events (v0.18.56 §78 `chat.stream`) so the
  /// Message button's unread badge follows. Null in the demo, which has no
  /// chat server.
  MessagesController? _messages;

  /// Unread messages last seen, so only a NEW one opens the sheet.
  int _seenUnread = 0;

  /// LOC-6b: a guest name read back later takes the location tools away.
  void _onGuestNames() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    TripCallsOn.changes.addListener(_onCallsOn);
    GuestNames.instance.addListener(_onGuestNames);
    _alertResume = AppLifecycleListener(
      onResume: () {
        _pumpWaitingAlerts();
        // No network when the page opened: the zone is read again.
        if (_liveLocation == null) unawaited(_loadRouteChangeRules());
      },
    );
    _initialPosition = CameraPosition(target: widget.pickupPosition, zoom: 14);
    _sheetController.addListener(_syncSheetOverlay);
    moveraNavigationEpoch.addListener(_onNavigationChanged);
    RiderModeration.current.addListener(_onBlockChanged);
    setWebOverlayOpen(false);
    _tracking.driver = widget.driver;
    _tracking.onPayment = _observePayment;
    widget.cardRenewalChanges?.addListener(_onRenewalChanged);
    _readZoneCash();
    SafetyController.shared.load();
    final realtime = _realtime;
    if (AppEnv.demoBinary && realtime is MockRideRealtime) {
      realtime.destinationLat = _destinationPosition.latitude;
      realtime.destinationLng = _destinationPosition.longitude;
    }
    _outboxSub = ActiveRideController.queuedCancelNotices.listen(
      _onQueuedCancelNotice,
    );
    final rideId = _rideId;
    if (rideId != null && rideId.trim().isNotEmpty) {
      // R-O2: a queued cancel the launch flush refused or dropped before
      // this screen existed (a cold restore) is told now.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final stale = ActiveRideController.takeQueuedCancelNotice(
          rideId.trim(),
        );
        if (stale != null) _showQueuedCancelNotice(stale: stale);
      });
    }
    if (rideId != null && rideId.trim().isNotEmpty) {
      _tracking.start(
        rideId: rideId,
        initial: widget.driver,
        initialStatus: _knownStatus(rideId),
        onChange: _onLiveTick,
      );
      RideCheckController.shared.attachTrip(
        _rideCheckTrip(rideId.trim()),
        _rideCheckPlan(),
      );
      _startRideCheckStillTimer(rideId.trim());
      unawaited(_loadWaitingTerms());
      AppScope.instance.ride.observeBookedPickup(
        rideId,
        widget.pickupPosition.latitude,
        widget.pickupPosition.longitude,
      );
      unawaited(_readArrivalAnnounced(rideId.trim()));
      if ((widget.tripMessages ?? AppScope.instance.tripMessages)
          case final transport?) {
        _startTripChat(rideId, transport);
      }
    } else {
      // No rideId means nothing will ever subscribe: no driver marker, no
      // status changes, and previously no error either — the screen just
      // sat there silently. Say so explicitly instead.
      _missingRideId = true;
    }
  }

  bool _missingRideId = false;

  /// Q41/Q42: the waiting terms of the trip's category in its zone (free
  /// wait, then the fee per minute), once the zone's config is read.
  RiderCategoryWaiting? _waitingTerms;

  /// v0.18.9 `routeChange.beforePickup` of the trip zone (default on).
  bool _changeBeforePickup = true;

  RiderAppConfig? _zoneConfig;

  /// The zone's live-location settings. Read apart from [_zoneConfig], which
  /// stays empty when the trip's category or its waiting terms are not known
  /// (a ride opened again): sharing must not hang on those.
  LiveLocationSettings? _liveLocation;

  /// Reads the zone again when it could not be read.
  Timer? _zoneAgain;
  String? _categoryIdNow;

  DateTime? _waitingSinceFallback;

  bool _pinFetchStarted = false;

  /// When this screen first saw the driver accepted: the fallback start of
  /// the live free-cancel window when the projection has no `acceptedAt`.
  /// A reload restarts it, so the preview errs toward "free"; the server's
  /// own `cancellation.fee` is what is charged.
  final DateTime _shownAt = DateTime.now();

  /// Q12: the free-cancel clock counts from the driver's accept, as the
  /// server stamped it (`TripProjection.acceptedAt`), else from [_shownAt].
  /// Whether the last live preview of [_cancelFeeNote] was a fee.
  bool _cancelFeeChargedNow = false;

  double? _changedPrice;

  /// PROMOTIONS price (0.18.213): the trip's Movera discount after a route
  /// change, read again with the new price (0 when the fresh trip has no
  /// discount line); null until a change: the screen's own then.
  int? _changedDiscountMinor;

  /// The Movera discount shown before boarding, in minor units.
  int get _discountMinor => _changedDiscountMinor ?? widget.moveraDiscountMinor;

  bool _pickupMoveOpen = false;

  // ---- Ride check (RC1): live positions against the admin's triggers. ----

  bool _rideCheckEnded = false;

  /// Whether this screen saw the rider on board: a driver's end of the trip
  /// after that is a trip end for Ride check.
  bool _rideCheckOnBoard = false;

  /// The end-of-trip Ride check being decided (the phone may be asked).
  Future<void>? _rideCheckEnding;

  /// The longest the phone gets for a fix at the end of the trip.
  static const rideCheckOwnFixTimeout = Duration(seconds: 8);
  bool _autoShareAsked = false;
  Timer? _rideCheckStillTimer;
  bool _liveFeedWasDown = false;

  /// "Solna centrum" from "Solna centrum, 171 45 Solna".
  static String _placeName(String address) {
    final first = address.split(',').first.trim();
    return first.isEmpty ? address.trim() : first;
  }

  Future<GeoPoint?> _whereThePhoneIs() async {
    try {
      final here = await (widget.location ?? AppScope.instance.location)
          .getCurrentPosition()
          .timeout(rideCheckOwnFixTimeout);
      final point = GeoPoint(here.latitude, here.longitude);
      return point.isValid ? point : null;
    } catch (_) {
      return null;
    }
  }

  // ---- Contract v0.18.9 (driver group 7): on trip. ----

  /// L-CALLS-ON-REDRAW: callsOn changed with nothing else of the ride: the
  /// sheet is drawn again (the signature holds callsOn).
  void _onCallsOn() {
    if (!mounted) return;
    _sheetSignature = '';
    setState(() {});
  }

  @override
  void dispose() {
    _zoneAgain?.cancel();
    TripCallsOn.changes.removeListener(_onCallsOn);
    GuestNames.instance.removeListener(_onGuestNames);
    _topRowHeight.dispose();
    unawaited(_outboxSub?.cancel());
    _alertTimer?.cancel();
    _alertResume.dispose();
    _dropWaitingAlert();
    moveraNavigationEpoch.removeListener(_onNavigationChanged);
    RiderModeration.current.removeListener(_onBlockChanged);
    _sheetController.removeListener(_syncSheetOverlay);
    _settleTimer?.cancel();
    _settledSheet.dispose();
    _hereScrolled.dispose();
    _revealOpen.dispose();
    _compactOn.dispose();
    _compactTappable.dispose();
    _rideCheckStillTimer?.cancel();
    _longRide?.dispose();
    _messages?.removeListener(_onTripChatChanged);
    _messages?.dispose();
    _sheetController.dispose();
    _covers.dispose();
    _tracking.dispose();
    _tracking.onPayment = null;
    widget.cardRenewalChanges?.removeListener(_onRenewalChanged);
    _payName.dispose();
    _payment.dispose();
    final rideId = _rideId?.trim();
    if (rideId != null && rideId.isNotEmpty) {
      RideCheckController.shared.detachTrip(rideId);
    }
    setWebOverlayOpen(false);
    AppScope.instance.maps.detach(owner: MapOwners.waiting);
    super.dispose();
  }

  /// Reads the natural content height after layout (header + scroll
  /// content), so the full stop ends where the content does.
  void _measureContent() {
    if (!mounted) return;
    final media = MediaQuery.maybeOf(context);
    final body = _panelKey.currentContext;
    if (media == null || body == null) return;
    // job-rider-sheet-drag: the stops never change under the finger or
    // while the sheet is still on its way; the next landing measures again.
    // Fable round 2: only when the sheet is AT REST (no drag, and no move
    // for 140 ms - the settle timer or a landing said so), not merely near
    // a stop.
    if (_sheetMoving || !_sheetAtRest) return;
    if (!_isInTrip) return _measureHere(media);
    // The panel is a SingleChildScrollView; its child's own size is the
    // natural content height, whatever room the sheet gives it right now.
    SingleChildScrollView? scrollView;
    Element? content;
    void find(Element element) {
      if (content != null) return;
      final widget = element.widget;
      if (scrollView == null && widget is SingleChildScrollView) {
        scrollView = widget;
      } else if (scrollView != null && identical(widget, scrollView!.child)) {
        content = element;
        return;
      }
      element.visitChildElements(find);
    }

    body.visitChildElements(find);
    final box = content?.renderObject;
    if (box is! RenderBox || !box.hasSize) return;
    final padding =
        scrollView!.padding?.resolve(Directionality.of(context)).vertical ?? 0;
    final header = _headerKey.currentContext?.size?.height ?? 0;
    final needed =
        _handleHeight +
        header +
        box.size.height +
        padding +
        media.padding.bottom;
    final current = _contentHeight;
    if (current != null && (current - needed).abs() < 2) return;
    setState(() => _contentHeight = needed);
  }

  static const double _handleHeight = 22;

  @override
  Widget build(BuildContext context) {
    if (_missingRideId) {
      return Scaffold(
        backgroundColor: const Color(0xFFF6F5F1),
        body: SafeArea(
          child: PullEndRoom(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MoveraEmptyState(
                      drawing: RiderPlainDrawing.warning.asset,
                      title: context.l10n.cantTrackRide,
                      message: context.l10n.cantTrackRideBody,
                      actionLabel: context.l10n.retry,
                      onAction: _retryTracking,
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _cancelling ? null : _leaveUntrackedRide,
                      child: Text(
                        _cancelling
                            ? context.l10n.leaving
                            : context.l10n.goHome,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final driver = _tracking.driver ?? widget.driver;
    final eta = _tracking.eta;
    final headline = _headlineFor(eta, _tracking.status);
    final subtitle =
        (_tracking.status == RideStatus.driverWaiting && driver != null
            ? context.l10n.arrivedSubtitle(driver.displayFirstName)
            : null) ??
        eta?.subtitle(
          firstName: driver?.displayFirstName,
          status: _tracking.status,
        ) ??
        (_tracking.status.isCompletedSurface
            ? ''
            : driver == null
            ? context.l10n.driverDetailsLater
            : context.l10n.etaLeaveNowName(driver.displayFirstName));
    final media = MediaQuery.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureContent());
    _followHere();
    return PopScope(
      canPop: _leaving && !_cancelInFlight,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // RC5: an open Ride check card has to be answered first.
        if (RideCheckController.shared.blocks(_rideId)) return;
        if (_isInTrip) {
          await _openDetails();
        } else {
          // G26-back, owner 2026-11-12 "Nothing / collapse", contract
          // v0.18.73 `contract.json#riderBack` (beforePickup: back
          // lower_sheet_or_nothing, opensCancel false, cancelEntry
          // close_button; onBoard: open_trip_details; rideCheckOpen:
          // nothing; cancelInFlight: never leaves): back before pickup
          // never opens the cancel flow (the X does); it only lowers a
          // fully raised sheet.
          _lowerSheetOnBack();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F5F1),
        body: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              bottom: 0,
              // G25 step A: on native the parked map stays mounted (paused).
              child: ParkableMap(
                parked: _mapParked,
                placeholder: const ColoredBox(color: Color(0xFFF6F5F1)),
                onResumed: () => _mapKey.currentState?.resumeAfterPark(),
                // job-rider-sheet-drag: own layer; rebuilt (and reframed)
                // only when the sheet lands on another stop.
                child: RepaintBoundary(
                  child: ValueListenableBuilder<double?>(
                    valueListenable: _settledSheet,
                    builder: (context, _, _) => _WaitingRideMap(
                      key: _mapKey,
                      initialPosition: _initialPosition,
                      pickupPosition: _pickupPosition,
                      destinationPosition: _destinationPosition,
                      pickupAddress: _pickupAddress,
                      destinationAddress: _destinationAddress,
                      stops: _stops,
                      tracking: _tracking,
                      rideId: _rideId,
                      cameraBottomPadding: _cameraClearance(media),
                      cameraMiddleSheet: _mapStop(media),
                      cameraHeld: () => _sheetMoving || !_sheetAtRest,
                      sheet: _sheetController,
                      coveredBelow: () => _sheetOffset(media),
                      covers: _covers,
                      onTripRoute: (points) {
                        final rideId = _rideId?.trim();
                        if (rideId == null || rideId.isEmpty) return;
                        RideCheckController.shared.setPlannedRoute(
                          rideId,
                          points,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            if (!_isInTrip) _hereMapTouch(media),
            // M18: the banners stand 8 under the top row (the Safety Kit
            // button grows with the text), never over the button; the row
            // reports its height for them.
            Positioned(
              top: media.padding.top + (_isInTrip ? 8 : 5),
              left: 12,
              right: 12,
              child: TopRowHeightProbe(
                onHeight: (h) => _topRowHeight.value = h,
                child: PointerInterceptor(
                  // The dark map beside the button closes the sheet.
                  intercepting: _isInTrip,
                  child: Row(
                    children: [
                      // Owner 2026-11-23: no top-left ✕ on screens 2 and 3;
                      // cancelling / ending is the last red row of the ⋯ menu
                      // (always reachable, tested in every state).
                      // As on the searching screen (UI-10): the button gets
                      // the row and never pushes past the screen edge.
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SafetyKitMapButton(
                            rideId: _rideId,
                            fine: !_isInTrip,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!_isInTrip) _hereDarkMap(media),
            // v0.18.9: the confirmed route change waits for the driver.
            if (_tracking.routeChange case final change?
                when change.pending && !_leaving)
              Positioned(
                top:
                    media.padding.top +
                    (widget.realtime == null || _tracking.connectionDegraded
                        ? 130
                        : 62),
                left: 12,
                right: 12,
                child: PointerInterceptor(
                  child: RouteChangePendingCard(
                    change: change,
                    withdrawing:
                        _routeWithdrawing || RiderModeration.noRideChanges,
                    onWithdraw: () => _withdrawRouteChange(change),
                  ),
                ),
              ),
            // The recenter button rides on top of the sheet, and fades away
            // as the sheet rises over the map.
            AnimatedBuilder(
              animation: _sheetController,
              builder: (context, child) {
                final offset = _sheetOffset(media);
                final mid = _mapStop(media);
                final fade = (1 - (offset - mid) / 32).clamp(0.0, 1.0);
                final bottom = _recenterBottom(media, offset);
                if (bottom == null) return const SizedBox.shrink();
                return Positioned(
                  right: 12,
                  bottom: bottom,
                  child: IgnorePointer(
                    ignoring: fade < 0.5,
                    child: Opacity(opacity: fade, child: child),
                  ),
                );
              },
              child: PointerInterceptor(
                child: MoveraIconButton.round(
                  icon: Icons.my_location_rounded,
                  onPressed: _recenterMap,
                  label: context.l10n.recenterMap,
                ),
              ),
            ),
            NotificationListener<SheetNotification>(
              onNotification: (n) {
                if (n is SheetDragStartNotification) {
                  _sheetMoving = true;
                  _tripRising = false;
                  _settleTimer?.cancel();
                  for (final physics in [_sheetPhysics, _herePhysics]) {
                    physics.armForUserDrag(_sheetController.metrics?.offset);
                  }
                } else if (n is SheetDragEndNotification ||
                    n is SheetDragCancelNotification) {
                  // Fable NO-GO: cleared at finger-up too (a body scroll may
                  // never reach the physics); settle and measure still wait
                  // until the sheet rests on a stop.
                  _sheetMoving = false;
                  _sheetPhysics.armForRelease();
                  _herePhysics.armForRelease();
                  if (n is SheetDragEndNotification) _fitForRelease(n, media);
                  _syncSheetOverlay();
                }
                return false;
              },
              child: SheetViewport(
                child: Sheet(
                  controller: _sheetController,
                  initialOffset: SheetOffset.absolute(
                    _isInTrip ? _minSheet(media) : _collapsedSheet(media),
                  ),
                  // job-rider-sheet-drag (owner 2026-12-03): same stops, fling
                  // > 500 px/s goes to the next stop, slow release to the
                  // nearest; ~0.3 s critically damped settle, soft 18 px
                  // rubber edge, light haptic on landing.
                  physics: _isInTrip ? _sheetPhysics : _herePhysics,
                  snapGrid: MoveraSnapGrid(snaps: _snaps(media)),
                  // Owner 2026-11-23: the sheet now holds more (games row);
                  // a drag on the body moves the sheet first, then scrolls
                  // the body (as on the searching screen, N4).
                  scrollConfiguration: MoveraSheetMotion.scroll,
                  child: PointerInterceptor(
                    child: SizedBox(
                      // + white room under the content for the rubber edge.
                      height:
                          _maxSheet(media) +
                          (_isInTrip
                              ? MoveraSnapSheetPhysics.contentPad
                              : _WaitingHere.under),
                      width: double.infinity,
                      // Owner 2026-11-23: full width, 28 px top, a soft
                      // upward shadow (as on the searching screen).
                      child: DecoratedBox(
                        key: const ValueKey<String>('waiting-sheet-card'),
                        decoration: riderSheetGround(
                          shadow: !_isInTrip
                              ? HereLook.sheetShadow
                              : const [
                                  BoxShadow(
                                    color: Color(0x1F162C36),
                                    blurRadius: 24,
                                    offset: Offset(0, -6),
                                  ),
                                ],
                        ),
                        child: Material(
                          key: const ValueKey<String>('waiting-panel'),
                          color: Colors.transparent,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(RiderLook.sheetRadius),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: !_isInTrip
                              ? _hereSheet(media, driver, headline, subtitle)
                              : Stack(
                                  children: [
                                    Column(
                                      children: [
                                        const SizedBox(
                                          width: double.infinity,
                                          height: _handleHeight,
                                          child: Center(
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: RiderLook.handle,
                                                borderRadius: BorderRadius.all(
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
                                        KeyedSubtree(
                                          key: ValueKey<String>(
                                            'waiting-stage-${_tracking.status.name}',
                                          ),
                                          child: const SizedBox.shrink(),
                                        ),
                                        Expanded(
                                          child: KeyedSubtree(
                                            key: _panelKey,
                                            child: _reveal(
                                              media,
                                              start: 0.3,
                                              // job-rider-sheet-drag: the body (card
                                              // stack, pictures) in its own layer.
                                              child: RepaintBoundary(
                                                child: _panel(driver),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(
                                          height:
                                              MoveraSnapSheetPhysics.contentPad,
                                        ),
                                      ],
                                    ),
                                    _compactRow(media, driver, headline),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // M18 / ANSWERS-G 21:44: the banners are drawn over the sheet
            // (on a small phone the sheet reaches them), 8 under the top row.
            if (widget.realtime == null || _tracking.connectionDegraded)
              ValueListenableBuilder<double>(
                valueListenable: _topRowHeight,
                builder: (context, rowHeight, child) => Positioned(
                  top: media.padding.top + 8 + rowHeight + 8,
                  left: 12,
                  right: 12,
                  child: child!,
                ),
                child: PointerInterceptor(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // N10: a trip that is over has no live feed to lose;
                      // no "connection lost" over its end sheet.
                      if (widget.realtime == null && !_leaving)
                        RealtimeConnectionBanner(
                          connection: AppScope.instance.realtime,
                        ),
                      // D-015: a dead ride feed used to look exactly like a
                      // stationary driver. Say so, and offer to reconnect.
                      if (_tracking.connectionDegraded && !_leaving) ...[
                        if (widget.realtime == null) const SizedBox(height: 8),
                        LiveFeedDegradedBanner(onRetry: _retryLiveFeed),
                      ],
                    ],
                  ),
                ),
              ),
            if (_cancelling)
              Positioned.fill(
                child: PointerInterceptor(
                  child: Semantics(
                    liveRegion: true,
                    label: context.l10n.cancellingYourRideLabel,
                    child: const ColoredBox(
                      color: Color(0x66000000),
                      child: Center(child: _CancellingCard()),
                    ),
                  ),
                ),
              ),
            // RC3: the island grows into the Ride check card at the top.
            Positioned.fill(child: RideCheckLayer(rideId: _rideId)),
          ],
        ),
      ),
    );
  }
}
