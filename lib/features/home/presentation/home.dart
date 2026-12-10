import 'dart:async';

import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/app/router/home_history_observer.dart';
import 'package:movera_rider/core/observability/crash_breadcrumbs.dart';
import 'package:movera_rider/core/observability/restart_watch.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, SystemUiOverlayStyle;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/home/application/home_presence.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/constants/appcolors.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/core/maps/camera_mode.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/location/start_warmup.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/pickup/application/pickup_address.dart';
import 'package:movera_rider/core/maps/map_owners.dart';
import 'package:movera_rider/core/maps/map_camera_controller.dart'
    show recenterZoom;
import 'package:movera_rider/core/maps/map_camera_motion.dart' show mapViewOf;
import 'package:movera_rider/core/maps/map_lifecycle.dart';
import 'package:movera_rider/core/performance/route_transition_metrics.dart';
import 'package:movera_rider/core/debug/web_qa_hooks.dart';
import 'package:movera_rider/core/web/web_overlay.dart';
import 'package:movera_rider/features/home/application/home_controller.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/features/home/application/home_sheet_controller.dart';
import 'package:movera_rider/features/home/application/home_sheet_release.dart';
import 'package:movera_rider/features/home/presentation/home_map_style.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_map_layer.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/ride_booking/application/home_search_interrupted.dart';
import 'package:movera_rider/shared/design_system/movera_toast.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/features/reservations/presentation/home_reservation_chrono.dart';
import 'package:movera_rider/features/reservations/presentation/ride_scheduled.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_location_notice.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_edge.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_layout.dart';
import 'package:movera_rider/shared/widgets/horizontal_swipe.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/saved_places/application/quick_save.dart';
import 'package:movera_rider/features/home/presentation/widgets/saved_places_row.dart';
import 'package:movera_rider/features/destination_search/presentation/address_suggestion_list.dart';
import 'package:movera_rider/features/saved_places/presentation/saved_places_style.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/promotions/application/rider_promotion_controller.dart';
import 'package:movera_rider/features/promotions/presentation/promotion_ticket.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_route_location_badge.dart';
import 'package:movera_rider/shared/widgets/map_cars_animator.dart';
import 'package:movera_rider/shared/widgets/movera_map_markers.dart';
import 'package:movera_rider/shared/design_system/motion/movera_motion.dart';
import 'package:movera_rider/shared/design_system/motion/movera_sheet_physics.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';
import 'package:movera_rider/shared/widgets/sizedbox_extention.dart';
import 'package:smooth_sheets/smooth_sheets.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/content/presentation/content_banners.dart';
import 'package:movera_rider/features/home/presentation/address_picker_layout.dart';

part 'home_address_pickers.dart';
part 'home_collapsed_sheet.dart';
part 'home_location.dart';
part 'home_location_detect.dart';
part 'home_map_controls.dart';
part 'home_sheet_mechanics.dart';
part 'home_route_flow.dart';
part 'home_start_camera.dart';
part 'home_tab_bar.dart';
part 'home_routes.dart';

typedef _SavedPlaceData = SavedPlaceData;

/// Home's opening camera: the whole local area (about 10 km across a phone)
/// around the rider, before and after the first location fix.
const double homeOpeningZoom = 11.7;

class Home extends StatefulWidget {
  const Home({super.key});

  /// Tests only: overrides `AppScope.instance.bookLaterAvailable`.
  @visibleForTesting
  static bool? debugBookLaterAvailable;

  /// Tests only: the full stop's height in px (proves stop 3 does not
  /// depend on it).
  @visibleForTesting
  static double? debugFullSheetPixels;

  /// Owner 2026-12-10 ("make the home page sheet like down by default"):
  /// Home opens with its sheet at the LOW stop (grab line, the promotion
  /// row, "Where to?"); dragging is the same. Off: it opens at the down
  /// stop, as before (kept, Rule 21; tests of the down stop use it).
  static bool opensAtLow = opensAtLowDefault;

  /// The app's setting (tests may change [opensAtLow]).
  static const bool opensAtLowDefault = true;

  /// Owner TestFlight 2026-12-10: Home stays unpainted until the sheet is
  /// at LOW (no MIDDLE frame, no slide). False: the old visible move.
  static bool hideUntilLow = true;

  /// The longest Home stays unpainted waiting for LOW.
  static const Duration lowRevealTimeout = Duration(milliseconds: 900);

  /// Owner 2026-12-10: from LOW to MIDDLE the map moves with the sheet,
  /// frame by frame, as it does from MIDDLE to full (no camera move after
  /// the stop). Off: the camera re-pads after a settle, as before (Rule 21).
  static bool mapFollowsLow = true;

  /// Tests only: sees (and may replace) each down-stop content measure.
  @visibleForTesting
  static double Function(double contentPx)? debugDownMeasure;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  /// The selected bottom tab (Fable step 3): Home's own bar shows it. The tab
  /// pages are still pushed over Home for now.
  final ValueNotifier<int> _tab = ValueNotifier(HomeTabs.home);

  /// The tab session (leaving Home until Home shows again): Home's map stays
  /// parked until it completes.
  Completer<void>? _tabSession;

  /// True while the tab layer fully covers Home: Home's map and sheet are
  /// then offstage, without tickers and out of the semantics tree.
  final ValueNotifier<bool> _homeCovered = ValueNotifier(false);

  /// Schedule was opened from Payment or Account (Fable step 8): once its
  /// page covers Home, the rider is back on Home under it.
  bool _homeWhenCovered = false;

  /// The tab bar widget, reused while nothing in its cache key changes, so
  /// a rebuild of Home never rebuilds the bar.
  Widget? _tabBarCache;
  Object? _tabBarCacheKey;
  final SheetController _homeSheetController = SheetController();

  /// Home sheet, 3 rests (owner 2026-12-07, "Upgrade only the quality of
  /// movement"): 1:1 from the first pixel, the reference video's critically
  /// damped spring (k 827 / d 57.5), a small rubber edge (18 px, covered by
  /// a 24 px white pad) unless the rider asked for reduced motion, and
  /// Home's own stop haptic (_trackSettledSnap).
  late final MoveraSnapSheetPhysics _homeSheetPhysics = MoveraSnapSheetPhysics(
    haptics: false,
    reduceMotion: () => _motionReduced,
    settle: HomeSheetMotion.spring,
    motionThreshold: false,
  );

  /// The rider's reduce-motion setting, read each build.
  bool _motionReduced = false;

  /// Where the last finger went down on the sheet (global y), see
  /// _onHomeSheetNotification.
  double? _pointerDownY;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final HomeSheetController _sheetCtl = HomeSheetController(
    controller: _homeSheetController,
    minPixels: () => _sheetMinPixels,
    midPixels: () => _sheetMidPixels,
    mid2Pixels: () => _sheetMid2Pixels,
    fullPixels: () => _sheetFullPixels,
    lowPixels: () => _sheetLowPixels,
    // A programmatic move during a held glide wins (Fable, final read).
    beforeMove: () => _glideCaught = false,
    reduceMotion: () => _motionReduced,
  );
  late final HomeLocationController _locationCtl = HomeLocationController(
    location: AppScope.instance.location,
    geocoding: AppScope.instance.geocoding,
    motion: AppScope.instance.motion,
  );
  late final HomePlacesController _places = HomePlacesController();

  /// Live test 2026-10-30 (contract v0.18.4 `driverHome.ridersOnline`): a
  /// rider on Home is counted online in his zone by the server.
  /// Owner 2026-12-10 (map cars): the free cars on Home's map, moved by
  /// the presence ping's answers (no request of their own).
  final MapCarsAnimator _homeCars = MapCarsAnimator(idPrefix: 'home-car-');

  late final HomePresence _presence = HomePresence(
    ping: HomePresence.nearbyCars(
      AppScope.instance.api,
      onCars: (cars) {
        if (mounted) _homeCars.feed(cars);
      },
    ),
    position: () {
      final at = _currentLatLng;
      return at == null ? null : GeoPoint(at.latitude, at.longitude);
    },
    signedIn: _riderSignedIn,
  );

  /// Only a live build: the demo has no server to count riders.
  void _startPresence() {
    if (AppEnv.current.authRequired) _presence.start();
  }

  /// A live build with a session; the demo never asks the server.
  static Future<bool> _riderSignedIn() async {
    if (!AppEnv.current.authRequired) return false;
    final access = await AppScope.instance.tokens.readAccess();
    return access != null && access.isNotEmpty;
  }

  StreamSubscription<void>? _savedPlacesSubscription;
  bool _showRecenterButton = true;

  /// The rider's pin, one bitmap per camera tilt bucket
  /// ([MoveraRiderPuckMarker.tiltBucket]); 0 is the flat dot.
  final Map<int, BitmapDescriptor> _pins = {};

  /// The grey halo under the pin ([RiderAccuracyHalo]).
  BitmapDescriptor? _halo;
  bool _tiltPinsStarted = false;
  int? _paintedPinBucket;

  // The search card ends around 113 logical px from the top of the sheet.
  // Leave space for the floating navigation bar below it at the collapsed snap.
  // Owner 2026-12-03: 8 more so the whole card clears the content fade
  // above the floating pill on small phones too.
  // Home sheet v3e step 2 (owner-approved 2026-12-04): the collapsed sheet
  // is 31.4 design px shorter with the tight 23 pt gap (sheet top 659.6 at 402 x 874).
  static const double _sheetMinHeight = 190.6;
  static const double _sheetMaxHeight = 294;

  bool _destinationSheetOpen = false;
  set _locationHeading(double value) => _locationCtl.heading = value;
  set _hasCompassHeading(bool value) => _locationCtl.hasCompassHeading = value;
  set _lastMapZoom(double value) => _locationCtl.lastMapZoom = value;
  set _lastMapTarget(LatLng value) => _locationCtl.lastMapTarget = value;
  String? get _pickupAddress => _places.pickupAddress;
  set _pickupAddress(String? value) {
    _places.pickupAddress = value;
    _livePickup.value = _placeOrNull(value);
  }

  /// Owner 2026-11-17: an open Where to? fills From when the current
  /// address is found after it opened.
  final ValueNotifier<String?> _livePickup = ValueNotifier<String?>(null);

  /// Owner 2026-11-17: the Where to? bar, so the rising panel can start
  /// with its bar exactly where Home shows it.
  final GlobalKey _whereToCardKey = GlobalKey();

  /// How far the Where to? bar sits below the sheet's top, in pixels.
  double _barInset() {
    final screen = MediaQuery.sizeOf(context).height;
    final box = _whereToCardKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return 0;
    final top = box.localToGlobal(Offset.zero).dy;
    return (top - _barTopFraction() * screen).clamp(0.0, screen);
  }

  /// Where the bar's top sits (fraction of the screen height): Where to?
  /// slides up from there and back into it.
  double _barTopFraction() {
    final screen = MediaQuery.sizeOf(context).height;
    if (screen <= 0) return 1;
    final sheet = _homeSheetController.hasClient
        ? (_homeSheetController.metrics?.offset ?? _sheetMinPixels)
        : _sheetMinPixels;
    return ((screen - sheet) / screen).clamp(0.0, 1.0);
  }

  String? get _destinationAddress => _places.destinationAddress;
  set _destinationAddress(String? value) => _places.destinationAddress = value;
  String? get _homeAddress => _places.homeAddress;
  String? get _workAddress => _places.workAddress;
  List<String> get _routeStops => _places.routeStops;

  /// rider-r5-37: the confirmed points of the last route's destination and
  /// stops, with the labels they belong to. Where to? opens with them while
  /// those labels are still the route, so they are not located again.
  ({String address, GeoPoint point})? _destinationFix;
  ({List<String> stops, List<GeoPoint?> points})? _stopFixes;

  GeoPoint? get _routeDestinationPoint {
    final fix = _destinationFix;
    return fix != null && fix.address == _destinationAddress ? fix.point : null;
  }

  List<GeoPoint?> get _routeStopPoints {
    final fixes = _stopFixes;
    return fixes != null && listEquals(fixes.stops, _routeStops)
        ? fixes.points
        : const <GeoPoint?>[];
  }

  set _routeStops(List<String> value) => _places.routeStops = value;
  LatLng? get _currentLatLng => _places.currentLatLng;
  set _currentLatLng(LatLng? value) => _places.currentLatLng = value;

  /// rider-u114: the GPS point a pickup may start from. Null while only
  /// approximate location is allowed: that fix centres the map and draws
  /// the puck, but the rider sets the pickup pin themselves.
  LatLng? get _gpsPickup =>
      _locationCtl.preciseLocationOff || _roughFix ? null : _currentLatLng;

  /// Owner round 1: [_currentLatLng] is only the quick first position (the
  /// OS's cached fix or a coarse one). It draws the puck and centres the
  /// camera, but it is never the pickup and is not the first fix: retries
  /// and an app resume still wait for the accurate one.
  bool _roughFix = false;

  /// Whether the accurate first fix has landed.
  bool get _hasFix => _currentLatLng != null && !_roughFix;

  /// Where a quick position last put the camera; an accurate fix within
  /// [HomeLocationController.quickFixRefineMeters] of it leaves it there.
  LatLng? _quickCameraAt;

  /// Completes when the running detection has its accurate point (before
  /// the address), so the booking flow need not wait for the geocode.
  Completer<void>? _locatedSignal;
  LatLng? get _tripPickupLatLng => _places.tripPickupLatLng;
  set _tripPickupLatLng(LatLng? value) => _places.tripPickupLatLng = value;
  List<String> get _recentAddresses => _places.recentAddresses;
  List<_SavedPlaceData> get _savedPlaces => _places.savedPlaces;

  static const int _maxCustomPlaces = HomePlacesController.maxCustom;

  /// Shown at the owner's request while the app is being built. Stops are not
  /// yet carried by the quote, booking or driver app (see LATER_JOB.md, B1).
  static const bool _stopsSupported = true;

  final ValueNotifier<bool> _mapParked = ValueNotifier(false);
  final MapParkingGuard _mapParkingGuard = MapParkingGuard();

  /// NAV-3: Home's own route, and whether an opaque page fully covers it.
  /// The map stays parked while anything is above Home, not only for the
  /// flows Home opens itself (a page can replace the parked one, or be
  /// pushed by a widget that does not go through [_withParkedHomeMap]).
  ModalRoute<Object?>? _homeRoute;
  bool _homeHidden = false;
  bool get _homeIsCurrent => _homeRoute?.isCurrent ?? true;

  /// RIDE-9: one route flow (Where to, Schedule, a saved place, a tab) at a
  /// time, so a double tap cannot open two pickers.
  bool _routeFlowOpen = false;

  /// Owner video 16:35 (B10): the booking flow over Home scheduled a ride
  /// (Book later → Your ride is scheduled), so Home starts the next booking
  /// from "Where to?" as after a ride-now trip.
  bool _scheduledInFlow = false;

  /// Where Home's map opens; null while the first position is found
  /// (see home_start_camera.dart).
  CameraPosition? _startCamera;

  /// The target of the camera the current map was born with.
  LatLng? _mapBornAt;

  /// The zone default: where the map opens when no position is known in
  /// time (never with a flight to the rider).
  static const CameraPosition _initialPosition = CameraPosition(
    target: LatLng(59.3293, 18.0686),
    zoom: homeOpeningZoom,
  );

  static const Color _premiumInk = Color(0xFF1D252C);
  static const Color _premiumMuted = Color(0xFF5C656C);
  static const Color _premiumAccent = Color(0xFF2D5878);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_hiddenUntilLow) {
      _lowRevealTimer = Timer(Home.lowRevealTimeout, _revealAtLow);
    }
    _initStartCamera();
    reportHomeBuilt();
    _homeSheetController.addListener(_syncHomeSheetState);
    AppScope.instance.promotion.addListener(_onPromotionChanged);
    NativeGlassTabBar.barTop.addListener(_onBarTopChanged);
    NativeGlassTabBar.measuredBarHeight.addListener(_onBarTopChanged);
    unawaited(AppScope.instance.promotion.refresh());
    _loadMarkers();
    _savedPlacesSubscription = _places.changes.listen((_) async {
      await _places.load();
      if (mounted) setState(() {});
    });
    _restoreAddressData();
    _startHeadingTracking();
    _announceInterruptedSearch();
    _startPresence();
  }

  /// A reload during Finding Driver drops the search. Landing on an empty Home
  /// with no explanation reads as though the ride was never requested, so say
  /// what happened.
  void _announceInterruptedSearch() {
    // rider-u117: a ride that is still stored (and about to be resumed) was
    // not interrupted; see takeHomeSearchInterrupted.
    final interrupted = takeHomeSearchInterrupted();
    if (interrupted is bool) {
      if (interrupted) _showSearchInterrupted();
      return;
    }
    unawaited(
      interrupted.then((value) {
        if (!value || !mounted) return;
        _showSearchInterrupted();
        WidgetsBinding.instance.ensureVisualUpdate();
      }),
    );
  }

  void _showSearchInterrupted() {
    // Let the first frame settle so the messenger has a Scaffold to put this
    // in, and leave it up long enough to actually be read.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      MoveraToast.show(
        context,
        context.l10n.homeSearchInterrupted,
        duration: const Duration(seconds: 8),
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _homeRoute = ModalRoute.of(context);
    // A route over Home ends a held glide (Fable, final read).
    if (_homeRoute?.isCurrent == false) _endHold();
    final hidden = !TickerMode.valuesOf(context).enabled;
    final changed = hidden != _homeHidden;
    _homeHidden = hidden;
    if (hidden && changed && _homeWhenCovered) {
      // Schedule's page now covers Home: select Home under it (the tab
      // session ends; the Schedule flow keeps its own park on the map).
      _homeWhenCovered = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectTab(HomeTabs.home);
      });
    }
    // Parked while covered: resume once Home is the current route again.
    if (changed || (_mapParked.value && _homeIsCurrent)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncRouteParking());
    }
  }

  void _syncRouteParking() {
    if (!mounted || _mapParkingGuard.isParked) return;
    if (_homeHidden && !_mapParked.value) {
      _parkHomeMap();
    } else if (_homeIsCurrent && _mapParked.value) {
      if (_routeFlowOpen) {
        // Plan your ride has just closed and its flow is still deciding
        // (normalising the route, the pickup street): within a frame or so
        // it opens the categories screen and parks Home again. Creating a
        // Google map for that moment cost a whole map per booking (on the
        // web every map lives on in the plugin's registry), so Home waits a
        // little; a slow lookup still gets its map back.
        _routeFlowResumeTimer ??= Timer(routeFlowResumeGrace, () {
          _routeFlowResumeTimer = null;
          if (!mounted || _mapParkingGuard.isParked) return;
          if (_homeIsCurrent && _mapParked.value) _resumeHomeMap();
        });
        return;
      }
      _resumeHomeMap();
    }
  }

  /// How long Home, back on top with its map parked while a route flow is
  /// still running, waits for that flow to open the next screen before it
  /// shows a map again (see [_syncRouteParking]).
  @visibleForTesting
  static Duration routeFlowResumeGrace = const Duration(milliseconds: 1500);
  Timer? _routeFlowResumeTimer;

  void _parkHomeMap() {
    _routeFlowResumeTimer?.cancel();
    _routeFlowResumeTimer = null;
    if (_mapParked.value) return;
    setWebOverlayOpen(false);
    _webOverlayCovering = null;
    _mapParked.value = true;
    _presence.stop();
    _locationCtl.pauseLiveUpdates();
    AppScope.instance.mapLifecycle.park();
    AppScope.instance.maps.detach(owner: MapOwners.home);
  }

  void _resumeHomeMap() {
    if (!_mapParked.value) return;
    AppScope.instance.mapLifecycle.resume();
    _locationCtl.resumeLiveUpdates();
    _mapParked.value = false;
    _startPresence();
    // The sheet may rest open over the map again without moving.
    final offset = _homeSheetController.hasClient
        ? _homeSheetController.metrics?.offset
        : null;
    if (offset != null) _syncWebOverlay(offset);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _endHold();
      _locationCtl.pauseLiveUpdates();
      _presence.stop();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    // RIDE-14: a parked Home (a ride or another page above it) stays paused;
    // it resumes when the map is unparked.
    if (_mapParked.value) return;
    _locationCtl.resumeLiveUpdates();
    _startPresence();
    // rider-u118: no first fix was ever bound (it failed or is still
    // pending): run the whole first-fix path (puck, label, stream, camera).
    // Restarting only the stream tracked GPS but never drew the puck.
    if (!_hasFix) {
      // rider-43: a resume never prompts again; a rider who allowed
      // location in Settings meanwhile still gets the fix.
      unawaited(_detectCurrentAddress(askPermission: false));
      return;
    }
    // rider-u114: precise location may have been turned on or off in
    // Settings meanwhile.
    unawaited(_recheckPrecision());
    if (_locationCtl.state == HomeLocationState.temporarilyUnavailable) {
      _locationCtl.recoverLiveLocation(
        isMounted: () => mounted,
        onFix: (latLng, heading) {
          _currentLatLng = latLng;
          _locationHeading = heading;
          _updateLocationVisuals();
          _refreshPickupLabelIfMoved(latLng);
          _checkKeptMapOnFix(latLng);
        },
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppScope.instance.promotion.removeListener(_onPromotionChanged);
    NativeGlassTabBar.barTop.removeListener(_onBarTopChanged);
    NativeGlassTabBar.measuredBarHeight.removeListener(_onBarTopChanged);
    _tab.dispose();
    _homeCovered.dispose();
    final session = _tabSession;
    if (session != null && !session.isCompleted) session.complete();
    _settleTimer?.cancel();
    _lowRevealTimer?.cancel();
    _routeFlowResumeTimer?.cancel();
    _detectRetryTimer?.cancel();
    _savedPlacesSubscription?.cancel();
    _presence.dispose();
    _homeCars.dispose();
    _sheetCtl.dispose();
    _locationCtl.dispose();
    _mapParked.dispose();
    _livePickup.dispose();
    AppScope.instance.maps.detach(owner: MapOwners.home);
    setWebOverlayOpen(false);
    _homeSheetController
      ..removeListener(_syncHomeSheetState)
      ..dispose();
    super.dispose();
  }

  Future<void> _restoreAddressData() async {
    unawaited(_centerCameraOnQuickFix());
    await _places.load();
    if (mounted) setState(() {});
    await _detectCurrentAddress();
  }

  /// Coarse camera hint from [HomeLocationController.quickCameraFix].
  LatLng? _cameraHint;

  Future<void>? _detectInFlight;

  /// rider-u119: a first fix that failed for a transient reason (the
  /// 16 s timeout of a cold GPS, a platform error) is tried again with
  /// backoff while Home has no fix, instead of waiting for an app resume.
  Timer? _detectRetryTimer;
  int _detectRetries = 0;

  /// RIDE-10: the next booking starts from the rider's current location,
  /// not from the last flow's pickup street.
  int _pickupLabelGeneration = 0;
  LatLng? _pickupLabelAt;

  /// N7: when the pickup label was last asked of the geocoder, so an unnamed
  /// pickup is retried on the live fixes no more than every few seconds.
  DateTime? _pickupLabelAskedAt;

  /// A fresh draw each time (no shared in-flight future, so a draw that
  /// never finished cannot hold every later attempt).
  static Future<BitmapDescriptor> _drawPin(int tilt, double ratio) async {
    final visual = await MoveraRiderPuckMarker.createVisual(
      tilt: tilt.toDouble(),
      pixelRatio: ratio,
    );
    visual.image.dispose();
    return visual.icon;
  }

  /// Paints the rider's pin: a screen-fixed bitmap, the same size at every
  /// zoom ("Blue must be same in all zoom steps"). It is round, so the
  /// heading does not turn it (no cone).
  void _updateLocationVisuals() {
    final target = _currentLatLng;
    var bucket = _pinBucket;
    if (_pins[bucket] == null) bucket = 0;
    final icon = _pins[bucket];
    if (!mounted || target == null || icon == null) return;
    _paintedPinBucket = bucket;
    _locationCtl.paintUserPuck(
      target: target,
      icon: icon,
      heading: 0,
      anchor: MoveraRiderPuckMarker.anchorFor(bucket.toDouble()),
      haloIcon: _halo,
    );
  }

  void _onHomeMapCreated(GoogleMapController controller) {
    AppScope.instance.maps.attach(controller, owner: MapOwners.home);
    final view = mapViewOf(controller);
    _locationCtl.mapBusy = () => view.touching || view.easing;
    AppScope.instance.mapLifecycle.created();
    final target = _currentLatLng ?? _cameraHint;
    if (target == null) return;
    if (!_hasFix) _quickCameraAt = target;
    // Owner decision "Home map start": the map is born on its target, so
    // there is no flight; a target that moved meanwhile is placed at once.
    _placeNewMapOn(target, _mapBornAt ?? target);
  }

  /// G25 step A (native): the map kept under a covering page is Home's
  /// again. The live location resumes with [_resumeHomeMap]; the camera is
  /// placed back on the rider when they are far from what it shows
  /// ([_placeKeptMapOnRider]).
  void _onHomeMapResumed(GoogleMapController controller) {
    AppScope.instance.maps.attach(controller, owner: MapOwners.home);
    AppScope.instance.mapLifecycle.created();
    _updateLocationVisuals();
    // The first fix after the cover (U2 asks for one on resume) may show
    // the rider somewhere else (a trip).
    _keptMapAwaitsFix = true;
    final at = _currentLatLng;
    if (at != null) _placeKeptMapOnRider(at);
  }

  /// Whether the first fix after a kept map was shown again is still due.
  bool _keptMapAwaitsFix = false;

  /// G25 (supervisor NO-GO 2026-11-12, finding 1): a trip ends with
  /// popUntil back to this Home, whose kept map still shows the camera from
  /// before booking; a new map used to be born on the rider (owner decision
  /// "Home map start"). Placed at once (no flight), at the opening zoom,
  /// when [at] is farther than [homeKeptMapRecentreMeters] from the map's
  /// camera. Only on Home's own map (rider-44: never the screen on top).
  void _placeKeptMapOnRider(LatLng at) {
    final maps = AppScope.instance.maps;
    if (!mounted || _mapParked.value || maps.activeOwner != MapOwners.home) {
      return;
    }
    final map = maps.controller;
    final shown =
        (map == null ? null : mapViewOf(map).pose?.target) ??
        _locationCtl.lastMapTarget;
    final apart = AppScope.instance.location.distanceBetween(
      shown.latitude,
      shown.longitude,
      at.latitude,
      at.longitude,
    );
    if (apart <= homeKeptMapRecentreMeters) return;
    _lastMapTarget = at;
    unawaited(
      maps.moveCamera(
        GeoPoint(at.latitude, at.longitude),
        zoom: homeOpeningZoom,
      ),
    );
  }

  /// A live fix: the first one after a kept map came back checks its camera.
  void _checkKeptMapOnFix(LatLng at) {
    if (!_keptMapAwaitsFix) return;
    if (_mapParked.value ||
        AppScope.instance.maps.activeOwner != MapOwners.home) {
      return;
    }
    _keptMapAwaitsFix = false;
    _placeKeptMapOnRider(at);
  }

  void _handleMapCameraMove(CameraPosition camera) {
    _lastMapZoom = camera.zoom;
    _lastMapTarget = camera.target;
    _locationCtl.noteCameraMove(bearing: camera.bearing, tilt: camera.tilt);
    if (_paintedPinBucket != null && _paintedPinBucket != _pinBucket) {
      _updateLocationVisuals();
    }
    final user = _currentLatLng;
    if (user == null) return;
    final shouldShow = AppScope.instance.camera.followOrFree(
      zoom: camera.zoom,
      cameraTarget: GeoPoint(camera.target.latitude, camera.target.longitude),
      user: GeoPoint(user.latitude, user.longitude),
    );
    if (shouldShow != _showRecenterButton && mounted) {
      setState(() => _showRecenterButton = shouldShow);
    }
  }

  Future<void> _recenterOnUser() async {
    unawaited(_startHeadingTracking(fromTap: true));
    AppScope.instance.maps.mode = CameraMode.followUser;
    final known = _currentLatLng;
    // Like the driver app: the camera leaves at once, a smooth glide to
    // street zoom leaning with the tilt of that zoom (tiltForZoom), to the
    // position the live stream already has. It used to wait for a fresh
    // high-accuracy fix first (up to latestFixTimeout, 9 s) before moving.
    final flight = known == null ? null : _flyToUser(known, follow: false);
    LatLng? fresh;
    try {
      fresh = await _locationCtl.latestFix();
      if (fresh != null && mounted) {
        _currentLatLng = fresh;
        _locationHeading = _locationCtl.heading;
        _updateLocationVisuals();
      }
    } catch (_) {
      // No fresh fix: the glide to the known position stands.
    }
    if (!mounted) return;
    if (fresh != null &&
        (known == null ||
            AppScope.instance.location.distanceBetween(
                  known.latitude,
                  known.longitude,
                  fresh.latitude,
                  fresh.longitude,
                ) >
                _recenterRefineMeters)) {
      // The fresh fix is somewhere else: steer there. Before it the camera
      // had nowhere to go; after the first glide it is only a correction,
      // which leaves a map the rider has taken back by hand alone.
      await _flyToUser(fresh, follow: known != null);
    } else {
      await flight;
    }
    if (!mounted) return;
    // rider-47: the glide may have been cut short by a finger on the map,
    // or refused because the rider holds it. Hide the button only when the
    // camera is where a recentre puts it; else the rider has no way back.
    final user = _currentLatLng;
    final target = _locationCtl.lastMapTarget;
    final offRider =
        user != null &&
        AppScope.instance.camera.showRecenter(
          zoom: _locationCtl.lastMapZoom,
          metersFromUser: AppScope.instance.location.distanceBetween(
            target.latitude,
            target.longitude,
            user.latitude,
            user.longitude,
          ),
        );
    setState(() => _showRecenterButton = offRider);
  }

  /// A fresh fix closer than this to the known position does not steer a
  /// running recenter.
  static const double _recenterRefineMeters = 15;

  /// The rider's active promotion, shown as a ticket on top of the sheet.
  /// It is applied only while the sheet rests low, so a promotion arriving
  /// mid-gesture never changes the snaps under the rider's finger.
  RiderPromotion? _promotion;
  Timer? _settleTimer;

  double? _lastSettledSnap;

  /// The full stop's height (the viewport less the top inset), set each
  /// build.
  double _sheetFullPixels = 0;

  /// The low stop as of the last build (APPLEBAR 1.1: a sheet resting there
  /// is re-seated when the bar top changes).
  double _lowSeen = 0;
  double? _lowStopSeen;

  /// v3e step 4: how far the page's picture and journey cards shrink to
  /// fit at full (0 largest, 1 smallest), whether the banner row is left out
  /// so nothing scrolls at normal text size, and whether the page cannot
  /// fit at all (large text).
  double _fitShrink = 0;

  /// Fable fix 1: px taken off the plan-ahead picture so the whole card
  /// fits at the down stop under the 65 % cap (0 when it fits).
  double _downPictureCut = 0;

  /// The cut seen on the last frame, applied only when the next frame at
  /// the down stop asks for the same.
  double? _downCutPending;

  /// Owner "Hide card on small phones": the down stop ends with Home/Work/
  /// Add (the card cannot fit whole under the cap).
  bool _downShort = false;
  bool? _downShortPending;

  /// Frames left to look again for the down stop while a re-seat lands.
  int _downRetries = 10;
  bool _hideBanners = false;
  bool _contentOverflows = false;
  bool _fitScheduled = false;

  /// True while the sheet rests at full (set when it settles).
  bool _restingAtFull = false;

  /// The content scrolls only when it cannot fit and the sheet rests at
  /// full; below full it never scrolls.
  bool get _sheetScrolls => _contentOverflows && _restingAtFull;
  final GlobalKey _sheetContentKey = GlobalKey();
  final GlobalKey _fitSavedKey = GlobalKey();
  final GlobalKey _fitDetailKey = GlobalKey();

  /// APPLEBAR 1.3: the content column and the Plan ahead card, to size the
  /// down stop from the laid-out content.
  final GlobalKey _fitColumnKey = GlobalKey();
  final GlobalKey _planAheadKey = GlobalKey();

  /// The content column's top to the Plan ahead card's bottom, in px, as
  /// laid out at the down stop; null until the first measure.
  double? _downContentPx;

  /// HOME-LOW-STOP-TUCK: the column top to the "Where to?" bottom (LOW), and
  /// the stop the map padding was last settled for.
  double? _lowContentPx;
  double? _mapPadStop;

  /// Home has made its one move to LOW on opening ([Home.opensAtLow]).
  bool _openedAtLow = false;

  /// Owner TestFlight 2026-12-10: Home opened at MIDDLE and then slid to
  /// LOW. Until the sheet stands at LOW, Home's map and sheet are not
  /// painted (opacity 0, the screen's own colour shows); then they show at
  /// once, already at LOW: no frame at MIDDLE, no slide.
  late bool _hiddenUntilLow = Home.opensAtLow && Home.hideUntilLow;

  /// Shows Home anyway if LOW cannot be reached by then.
  Timer? _lowRevealTimer;
  int _measureQuiet = 0;
  ModalRoute<Object?>? _flowRoute;

  /// Home sheet v3e step 1: the stop the current gesture began at. Set on
  /// SheetDragStartNotification when the sheet rests on a stop; a finger
  /// that catches a gliding sheet keeps the stop that glide started from.
  /// Cleared once the sheet rests on a stop again.
  double? _gestureOrigin;

  /// v3e step 4: a finger is on the sheet. A pause on a stop mid-drag is
  /// not a rest: the gesture keeps its origin and nothing swaps under the
  /// finger.
  bool _sheetFingerDown = false;

  /// Fingers on the sheet now (Fable item 7: no re-seat under a finger).
  int _pointersOnSheet = 0;

  /// The low stop a re-seat held back by a finger started from.
  (double, double?)? _reseatDeferredFrom;

  bool _hadFirstSeat = false;

  /// v3e step 4: the content has no scroll view, so a finger landing on a
  /// gliding sheet would not stop it (smooth_sheets holds only through a
  /// scrollable). Home holds it here: the sheet stops under the finger; a
  /// drag then takes over, and a release without a drag snaps by the
  /// one-stop rule from the stop the glide started at.
  bool _glideCaught = false;
  double? _heldAt;
  bool _dragDuringHold = false;

  int? _holdPointer;

  /// What [setWebOverlayOpen] was last told; null after the map was parked.
  bool? _webOverlayCovering;

  /// Book for later: the same Where to as Book now, then the date and time,
  /// then the categories in scheduled mode (Set pickup comes after Schedule).
  /// Unused since ACTIVITY-TAB (only _openScheduleFromBar), kept by Rule 21.
  ///
  /// Schedule's tab-bar gate: with Book later off it shows the same notice
  /// as [_openSchedule] and the glass does not move; while a route flow is
  /// already open it quietly does nothing.
  // ignore: unused_element
  bool _scheduleCanOpen() {
    final available =
        Home.debugBookLaterAvailable ?? AppScope.instance.bookLaterAvailable;
    if (!available) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.resErrUnavailable)));
      return false;
    }
    return !_routeFlowOpen;
  }

  /// ACTIVITY-TAB: "Book a ride" on the Activity tab runs the menu's flow
  /// for Rides' startBookingResult (Home, then Where to): Home shows again
  /// first, then the picker opens.
  void _startBookingFromActivity() {
    _selectTab(HomeTabs.home);
    unawaited(() async {
      await Future<void>.delayed(HomeTabLayer.fade);
      if (!mounted) return;
      await _homeUncovered();
      if (!mounted) return;
      await _handleDestinationTap();
    }());
  }

  Future<void> _openSchedule() async {
    // rider-u124: switched off in this build: say so before the rider
    // picks a destination, a date, a category and a pickup for nothing.
    // ACTIVITY-TAB: the same test switch as the old Schedule tab's gate.
    if (!(Home.debugBookLaterAvailable ??
        AppScope.instance.bookLaterAvailable)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.resErrUnavailable)));
      return;
    }
    await _runRouteFlow(
      // Owner 2026-11-18: Later opens with the same two-part slide as
      // Where to? (out of the bar), from Home's chip and the menu.
      () => _showRouteAddressPicker(
        fromBar: true,
        initialField: 'destination',
        scheduled: true,
      ),
    );
  }

  /// The full-screen menu, with Home's map parked underneath like the
  /// other full-screen pages.
  void _openMenu() {
    unawaited(() async {
      // NAV-6: the menu's Where to / Later leave the menu first; Home runs
      // the chosen flow only after the menu's park scope has finished, so
      // its cleanup cannot close the sheet the flow just opened.
      Future<void> Function()? then;
      await _withParkedHomeMap(() {
        return RiderMenuPage.open(
          context,
          onStartBooking: () => then = _handleDestinationTap,
          onSchedule: () => then = _openSchedule,
        );
      });
      if (!mounted) return;
      // Where to? now slides up at once (owner 2026-11-17): let the menu
      // finish sliding away first, so the two never move together.
      if (then != null) await _homeUncovered();
      if (!mounted) return;
      await then?.call();
    }());
  }

  /// Completes once the menu (its exit is [MoveraDurations.micro]) has
  /// left the screen above Home.
  Future<void> _homeUncovered() async {
    await Future<void>.delayed(MoveraDurations.micro);
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
  }

  /// The layout the map was sized for, see [_stableMapHeight].
  Size? _mapLayout;

  @override
  Widget build(BuildContext context) {
    final viewportHeight = MediaQuery.of(context).size.height;
    final mapHeight = _stableMapHeight(MediaQuery.of(context).size);
    // Home sheet v3e step 3: full is the whole screen (a plain white page
    // behind the status bar); stop 3 keeps its own formula.
    final fullSheetPixels = Home.debugFullSheetPixels ?? viewportHeight;
    _sheetFullPixels = fullSheetPixels;
    _lowSeen = _sheetMinPixels;
    _lowStopSeen = _sheetLowPixels;
    // APPLEBAR 1.3: Home rebuilt (saved places, promotion, text size...):
    // the down stop is measured again after this frame.
    _scheduleSheetFit();
    _motionReduced = MediaQuery.disableAnimationsOf(context);

    return ValueListenableBuilder<int>(
      valueListenable: _tab,
      builder: (context, tab, scaffold) => PopScope(
        // Back on a tab goes Home (no route to pop).
        canPop: !_destinationSheetOpen && tab == HomeTabs.home,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_tab.value != HomeTabs.home) {
            _selectTab(HomeTabs.home);
          } else if (_destinationSheetOpen) {
            _closeDestinationSheet();
          }
        },
        child: scaffold!,
      ),
      // v3e step 3: dark status bar icons on Home (white page at full).
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          key: _scaffoldKey,
          backgroundColor: const Color(0xFFEEF1E8),
          extendBody: true,
          // Home has no text field of its own; the tab pages (their own
          // Scaffolds) resize for the keyboard themselves.
          resizeToAvoidBottomInset: false,
          body: FocusTraversalGroup(
            child: Stack(
              children: [
                // Keeps the Stack the screen's size while Home is offstage
                // (the tab layer and the bar are positioned in it).
                SizedBox(height: viewportHeight, width: double.infinity),
                // Home (map and sheet), always in the same place in the tree
                // so the map is never re-created; offstage, without tickers
                // and out of semantics while the tab layer covers it.
                ValueListenableBuilder<bool>(
                  valueListenable: _homeCovered,
                  builder: (context, covered, home) => Offstage(
                    offstage: covered,
                    child: TickerMode(
                      enabled: !covered,
                      child: ExcludeSemantics(
                        excluding: covered,
                        // Not painted until the sheet stands at LOW.
                        child: Opacity(
                          key: const ValueKey('home-until-low'),
                          opacity: _hiddenUntilLow ? 0 : 1,
                          child: home,
                        ),
                      ),
                    ),
                  ),
                  child: Stack(
                    children: [
                      SizedBox(
                        height: viewportHeight,
                        width: double.infinity,
                        child: Stack(
                          children: [
                            Positioned(
                              // Taller at the top by how much lower the map
                              // sits at LOW ([_mapLowExtra]).
                              top: -_mapLowExtra,
                              left: 0,
                              right: 0,
                              height: mapHeight + _mapLowExtra,
                              // Owner round 3: the map rises a little (a third of
                              // the way) as the sheet goes up, like the other ride
                              // apps, so the rider's spot stays above the sheet.
                              child: AnimatedBuilder(
                                animation: _homeSheetController,
                                builder: (context, map) => Transform.translate(
                                  offset: Offset(0, -_mapLift(mapHeight)),
                                  child: map,
                                ),
                                child: RepaintBoundary(
                                  child: _startCamera == null
                                      // The extra top part (see
                                      // [_mapLowExtra]) in the same colour,
                                      // the surface itself where it was.
                                      ? ColoredBox(
                                          color: const Color(0xFFEEF1E8),
                                          child: Padding(
                                            padding: EdgeInsets.only(
                                              top: _mapLowExtra,
                                            ),
                                            child: _locatingSurface(context),
                                          ),
                                        )
                                      : HomeMapLayer(
                                          key: const ValueKey('home-map-layer'),
                                          location: _locationCtl,
                                          parked: _mapParked,
                                          padding: EdgeInsets.only(
                                            top: _mapLowExtra,
                                            bottom: _mapPadBottom,
                                          ),
                                          initialPosition: _startCamera!,
                                          birthCamera: () {
                                            final camera = _mapBirthCamera;
                                            _mapBornAt = camera.target;
                                            return camera;
                                          },
                                          mapStyle: homeMapStyle,
                                          onCameraMove: _handleMapCameraMove,
                                          onMapCreated: _onHomeMapCreated,
                                          onMapResumed: _onHomeMapResumed,
                                          cars: _homeCars.markers,
                                        ),
                                ),
                              ),
                            ),
                            if (_showRecenterButton && _currentLatLng != null)
                              _followSheet(
                                (bottom) => Positioned(
                                  right: ResSize.w * 18,
                                  bottom: bottom + ResSize.h * 14,
                                  child: PointerInterceptor(
                                    child: Tooltip(
                                      message: context.l10n.homeRecenterMap,
                                      child: Semantics(
                                        button: true,
                                        label: context.l10n.homeRecenterMap,
                                        child: Material(
                                          color: Colors.white,
                                          shape: const CircleBorder(),
                                          elevation: 8,
                                          shadowColor: Colors.black26,
                                          child: InkWell(
                                            onTap: _recenterOnUser,
                                            customBorder: const CircleBorder(),
                                            child: const SizedBox(
                                              width: 48,
                                              height: 48,
                                              child: Icon(
                                                Icons.near_me_outlined,
                                                color: _premiumInk,
                                                size: 22,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            _followSheet(
                              (bottom) => HomeLocationNotice(
                                location: _locationCtl,
                                bottom: bottom,
                                onRetry: _detectCurrentAddress,
                                onPrecise: _turnOnPreciseLocation,
                              ),
                            ),
                            if (_destinationSheetOpen)
                              Positioned.fill(
                                // UI-13: a plain 5% white wash. The 1.4 sigma
                                // backdrop blur over the platform map was costly
                                // (web, low-end Android) and almost invisible.
                                child: IgnorePointer(
                                  key: const ValueKey('home-sheet-open-wash'),
                                  child: ColoredBox(
                                    color: AppColor.white.withValues(
                                      alpha: 0.05,
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              left: screenHorizPadding,
                              top: ResSize.h * 60,
                              child: HomeReservationChrono(
                                onRebook: () => unawaited(_openSchedule()),
                                openRoute: _withParkedHomeMap,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SheetViewport(
                        child: Builder(
                          builder: (context) {
                            // These four pieces never depend on the drag animation
                            // itself - only on state that changes via setState (the
                            // destination/saved-places data, not the sheet offset).
                            // Building them once per real rebuild, instead of inside
                            // the AnimatedBuilder's per-frame builder below, avoids
                            // reconstructing this subtree on every drag tick.
                            // v3e step 2: its own node (it sits on the sheet's
                            // Stack now, not in the scroll view).
                            // v3e step 3: its semantics (the way down for a
                            // screen reader at full) are set where it is
                            // placed, _premiumCollapsedSheet.
                            final premiumToggleHandle = Semantics(
                              child: Tooltip(
                                message: context.l10n.homeTogglePanel,
                                child: InkWell(
                                  onTap: _toggleHomeSheet,
                                  borderRadius: BorderRadius.circular(14),
                                  // UI-4: 48 x 44 target (was 48 x 32). It starts
                                  // 6 px higher and the gap below is 6 px shorter,
                                  // so the bar and the content stay where they were.
                                  child: SizedBox(
                                    width: 48,
                                    height: 44,
                                    child: Center(
                                      child: Container(
                                        width: ResSize.w * 42,
                                        height: ResSize.h * 4,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFCED4D8),
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                            final premiumWhereToCard = WhereToCard(
                              key: _whereToCardKey,
                              destinationAddress: _destinationAddress,
                              onDestinationTap: _handleDestinationTap,
                              onOpenSchedule: _openSchedule,
                            );
                            // Owner round 1: one gap between every section of
                            // the expanded sheet (HomeSheetLayout).
                            Widget premiumSavedPlacesContent(
                              double reveal,
                            ) => Column(
                              children: [
                                SizedBox(height: HomeSheetLayout.sectionGap),
                                SavedPlacesRow(
                                  homeAddress: _placeOrNull(_homeAddress),
                                  workAddress: _placeOrNull(_workAddress),
                                  savedPlaces: _savedPlaces,
                                  reveal: reveal,
                                  onUseSavedPlace: _useSavedPlaceAsDestination,
                                  onEditSavedPlace: _editSavedPlace,
                                  onEditCustomPlace: _editCustomPlace,
                                  onAddPlace: _openAddPlacePicker,
                                ),
                              ],
                            );
                            final premiumDetailContent = Column(
                              children: [
                                // v0.10.0: the admin's rider banners (Content).
                                // v3e step 4: left out when they would make
                                // the full page scroll at normal text size.
                                if (!_hideBanners)
                                  ContentBanners(
                                    controller: AppScope.instance.content,
                                  ),
                                AdvanceBookingCard(
                                  key: _planAheadKey,
                                  onOpenSchedule: _openSchedule,
                                ),
                                SizedBox(height: HomeSheetLayout.sectionGap),
                                HomeJourneySection(
                                  onDestinationTap: _handleDestinationTap,
                                  onOpenSchedule: _openSchedule,
                                  onRideTypeTap: (rideId) =>
                                      _handleDestinationTap(
                                        initialRideId: rideId,
                                      ),
                                ),
                              ],
                            );
                            return NotificationListener<SheetNotification>(
                              onNotification: _onHomeSheetNotification,
                              child: Sheet(
                                controller: _homeSheetController,
                                // Launch at the low stop, as before.
                                initialOffset: SheetOffset.absolute(
                                  _sheetMinPixels,
                                ),
                                physics: _homeSheetPhysics,
                                // 3 rests (owner 2026-12-07): low, the
                                // 312 stop and full, one rest per gesture.
                                snapGrid: _homeSnapGrid,
                                scrollConfiguration:
                                    const SheetScrollConfiguration(),
                                child: Listener(
                                  behavior: HitTestBehavior.translucent,
                                  onPointerDown: (e) {
                                    _pointersOnSheet++;
                                    _pointerDownY = e.position.dy;
                                    _catchGlide(e.pointer);
                                  },
                                  onPointerUp: (e) {
                                    _pointersOnSheet = math.max(
                                      0,
                                      _pointersOnSheet - 1,
                                    );
                                    _releaseCaught(e.pointer);
                                    _sheetPointerGone();
                                  },
                                  onPointerCancel: (e) {
                                    _pointersOnSheet = math.max(
                                      0,
                                      _pointersOnSheet - 1,
                                    );
                                    _releaseCaught(e.pointer);
                                    _sheetPointerGone();
                                  },
                                  child: PointerInterceptor(
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        SizedBox(
                                          height: fullSheetPixels,
                                          width: double.infinity,
                                          child: AnimatedBuilder(
                                            animation: _homeSheetController,
                                            builder: (context, child) {
                                              final sheetHeight =
                                                  _homeSheetController.hasClient
                                                  ? (_homeSheetController
                                                            .metrics
                                                            ?.offset ??
                                                        _sheetMinPixels)
                                                  : _sheetMinPixels;
                                              // APPLEBAR 1.3 (owner, 2 stops):
                                              // the chips and the Plan ahead
                                              // card are fully shown from the
                                              // down stop (they no longer fade
                                              // in on the way up).
                                              const sheetProgress = 1.0;
                                              const detailProgress = 1.0;
                                              // 0 at the down stop, 1 at full.
                                              final toFull =
                                                  ((sheetHeight -
                                                              _sheetMinPixels) /
                                                          math.max(
                                                            1.0,
                                                            fullSheetPixels -
                                                                _sheetMinPixels,
                                                          ))
                                                      .clamp(0.0, 1.0);
                                              _scheduleSheetFit();
                                              return _premiumCollapsedSheet(
                                                sheetProgress,
                                                detailProgress,
                                                sheetHeight,
                                                toFull: toFull,
                                                handleLabel: context
                                                    .l10n
                                                    .homeTogglePanel,
                                                toggleHandle:
                                                    premiumToggleHandle,
                                                whereToCard: premiumWhereToCard,
                                                savedPlacesContent:
                                                    premiumSavedPlacesContent,
                                                detailContent:
                                                    premiumDetailContent,
                                              );
                                            },
                                          ),
                                        ),
                                        // Rubber edge: white room under the
                                        // page for the rubber edge at full
                                        // (painted below the sheet's box).
                                        Positioned(
                                          left: 0,
                                          right: 0,
                                          top: fullSheetPixels,
                                          height:
                                              MoveraSnapSheetPhysics.contentPad,
                                          child: const IgnorePointer(
                                            child: ColoredBox(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      // Home sheet v3e step 3: the menu + places capsule
                      // floats above the sheet (it stays over the white page
                      // at full), still inside Home's group that goes
                      // offstage under a tab. Same position as before.
                      Positioned(
                        top: ResSize.h * PremiumTopActions.topDesign,
                        right: screenHorizPadding,
                        child: PointerInterceptor(
                          child: PremiumTopActions(
                            onMenuTap: _openMenu,
                            onPlacesTap: _openPlaces,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // APPLEBAR 1.4 (owner 2026-12-08): solid white from the bar's
                // visible top line down to the screen bottom, full width, in
                // the sheet's own white, behind the bar (the 12 pt gap above
                // it is the sheet's own white too). Only on Home while the
                // sheet is there: the tab pages cover it on Payment and
                // Account, and it is not built there or during a route flow
                // (a bare map). It takes every touch, so the hidden part of
                // the sheet never reacts; only inside the bar's own slot a
                // vertical drag still reaches the sheet (condition L: a drag
                // from the bar moves the sheet; the content there is clipped
                // above the bar, so only the sheet itself can react).
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ValueListenableBuilder<int>(
                    valueListenable: _tab,
                    builder: (context, tab, _) =>
                        ValueListenableBuilder<double?>(
                          valueListenable: NativeGlassTabBar.barTop,
                          builder: (context, _, _) {
                            if (tab != HomeTabs.home || _routeFlowOpen) {
                              return const SizedBox.shrink();
                            }
                            final inset = MediaQuery.paddingOf(context).bottom;
                            final whiteTop =
                                MediaQuery.sizeOf(context).height -
                                HomeSheetScroll.barTopFromBottom(inset);
                            return _WhiteBelowBar(
                              key: const ValueKey('home-bar-white'),
                              side: ResSize.w * 30,
                              barBottom: HomeSheetScroll.barGap(inset),
                              glass: NativeGlassTabBar.glassRect.value?.shift(
                                Offset(0, -whiteTop),
                              ),
                              child: SizedBox(
                                width: double.infinity,
                                height: HomeSheetScroll.barTopFromBottom(inset),
                                child: const ColoredBox(color: Colors.white),
                              ),
                            );
                          },
                        ),
                  ),
                ),
                HomeTabLayer(
                  tab: _tab,
                  onSelect: _selectTab,
                  onCovering: (covering) => _homeCovered.value = covering,
                  pageFor: (tab) => switch (tab) {
                    HomeTabs.payment => walletAndPaymentsScreen(initialTab: 1),
                    // ACTIVITY-TAB (owner 2026-12-08): Rides as a tab, on
                    // Completed, no back arrow.
                    HomeTabs.activity => rideHistoryScreen(
                      initialTab: 1,
                      showBackButton: false,
                      onStartBooking: _startBookingFromActivity,
                      // RIDES-EXPAND (owner approved 2026-12-10).
                      expandableCards: true,
                      onRebook: _rebookFromActivity,
                    ),
                    _ => const AccountHomePage(),
                  },
                ),
                _tabBar(context),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
