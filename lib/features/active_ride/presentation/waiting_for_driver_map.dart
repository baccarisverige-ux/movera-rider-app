part of 'waiting_for_driver.dart';

class _WaitingRideMap extends StatefulWidget {
  const _WaitingRideMap({
    super.key,
    required this.initialPosition,
    required this.pickupPosition,
    required this.destinationPosition,
    required this.pickupAddress,
    required this.destinationAddress,
    this.stops = const <RouteStop>[],
    required this.tracking,
    this.cameraBottomPadding = 140,
    this.cameraMiddleSheet = double.infinity,
    this.onTripRoute,
    this.rideId,
    this.cameraHeld,
    this.sheet = kAlwaysDismissedAnimation,
    this.coveredBelow,
    this.covers,
  });

  /// Point 18: the sheet over the map, and how high it stands now: the
  /// Google logo stands on it.
  final Listenable sheet;
  final double Function()? coveredBelow;
  final MapCovers? covers;

  /// Owner 2026-12-04 (trip camera audit): true while a finger holds the
  /// sheet or the sheet is still gliding to a stop. A driver fix then does
  /// not move the camera; the map re-fits once the sheet rests.
  final bool Function()? cameraHeld;

  /// The trip whose stored road line ([LegRouteHub]) this map draws.
  final String? rideId;

  final CameraPosition initialPosition;
  final LatLng pickupPosition;
  final LatLng destinationPosition;
  final String pickupAddress;
  final String destinationAddress;
  final List<RouteStop> stops;
  final DriverTrackingController tracking;

  /// The height of the stop the sheet rests on (only the camera fit uses
  /// it; the map widget's own padding stays zero). Rider job 3: the full
  /// stop is framed as the middle one ([cameraMiddleSheet]).
  final double cameraBottomPadding;

  /// The middle stop's height: the framing never goes above it.
  final double cameraMiddleSheet;

  /// The real road route of the trip, once the map has it (Ride check
  /// measures "off the route" against it).
  final ValueChanged<List<GeoPoint>>? onTripRoute;

  @override
  State<_WaitingRideMap> createState() => _WaitingRideMapState();
}

/// v0.18.171 test seam: the trip map alone (Waiting for driver and the
/// on-trip map), so its line choice can be pinned without the whole screen.
@visibleForTesting
Widget debugWaitingRideMap({
  Key? key,
  required DriverTrackingController tracking,
  required String? rideId,
  required LatLng pickup,
  required LatLng destination,
  List<RouteStop> stops = const <RouteStop>[],
  ValueChanged<List<GeoPoint>>? onTripRoute,
}) => _WaitingRideMap(
  key: key,
  initialPosition: CameraPosition(target: pickup, zoom: 13),
  pickupPosition: pickup,
  destinationPosition: destination,
  pickupAddress: 'pickup',
  destinationAddress: 'destination',
  stops: stops,
  tracking: tracking,
  rideId: rideId,
  onTripRoute: onTripRoute,
);

/// G5 live test: the "1 min" ETA bubble over the pickup is the driver's
/// way there; once the driver has arrived it is gone (the plain pickup pin).
@visibleForTesting
bool pickupEtaPinShown(RideStatus status) => status != RideStatus.driverWaiting;

class _WaitingRideMapState extends State<_WaitingRideMap>
    with SingleTickerProviderStateMixin {
  // U7: the markers live in a notifier so the moving driver only updates the
  // map's marker set. It used to setState + drop the cached map leaf on
  // every animation tick, rebuilding the whole map subtree each frame.
  final ValueNotifier<Set<Marker>> _markerSet = ValueNotifier<Set<Marker>>(
    const <Marker>{},
  );
  Set<Marker> get _markers => _markerSet.value;
  set _markers(Set<Marker> next) => _markerSet.value = next;
  Set<Polyline> _polylines = const <Polyline>{};

  /// Green pickup pin (the rider waits there).
  BitmapDescriptor? _riderPuck;
  BitmapDescriptor? _destinationPin;
  BitmapDescriptor? _driverCar;
  // Pins that carry times: "N min" over the pickup, "Arrive by HH:MM" over
  // the destination. Rebuilt only when the minute changes.
  BitmapDescriptor? _pickupTimePin;
  bool _etaPinShown = true;
  BitmapDescriptor? _destinationTimePin;
  String? _timePinKey;
  DateTime? _lastPaint;
  Timer? _pendingRepaint;
  DateTime? _lastRouteRefresh;
  bool _mapReady = false;
  String? _routeKey;
  Widget? _leaf;
  bool _approximateRoute = false;

  /// G25 step A: kept mounted under a covering screen (native). No camera
  /// fit (it would move the covering screen's map), no marker easing, no
  /// route reads until [resumeAfterPark].
  bool _paused = false;
  GoogleMapController? _controller;

  /// G25 step B: this screen's place in the one trip map. At "driver found"
  /// Finding hands its map over, and this screen draws on that map instead
  /// of building a new one.
  final RideStageSeat _mapSeat = RideStageSeat(startsMap: false);

  void pauseWhileParked() {
    _paused = true;
    _pendingRepaint?.cancel();
    _driverAnim.stop();
  }

  /// Shown again: take the map back and catch up with the live trip.
  void resumeAfterPark() {
    if (!_paused) return;
    _paused = false;
    final controller = _controller;
    if (controller != null) {
      AppScope.instance.maps.attach(controller, owner: MapOwners.waiting);
    }
    _lastFitKey = null;
    _lastPaint = null;
    paintIfDue();
    if (_mapReady) unawaited(_refreshRoadRoute(force: true));
  }

  // M-01/M-02: the driver marker used to teleport to each new fix. Ease
  // between the last displayed position/heading and the new one instead.
  //
  // D-016: the ease used to be a fixed 900 ms while fixes arrive every ~2–3 s,
  // so the car moved for under a second and then stood still. The duration
  // now follows the observed interval between fixes (see driverEaseDuration).
  late final AnimationController _driverAnim =
      AnimationController(vsync: this, duration: driverEaseDuration(null))
        ..addListener(() {
          if (!mounted) return;
          // The ease now spans most of each fix interval, so cap marker updates
          // at ~20 fps rather than on every frame for that whole time.
          final now = DateTime.now();
          final last = _lastAnimRebuild;
          if (_driverAnim.isAnimating &&
              last != null &&
              now.difference(last) < const Duration(milliseconds: 50)) {
            return;
          }
          _lastAnimRebuild = now;
          // U7: markers only; the map leaf and the rest of the stack stay put.
          _markers = _buildMarkers();
        });
  DateTime? _lastAnimRebuild;
  DateTime? _lastFixArrivedAt;
  LatLng? _driverAnimFrom;
  LatLng? _driverAnimTo;

  /// Whose car [_driverAnimTo] is.
  String? _driverAnimOf;
  double _driverHeadingFrom = 0;
  double _driverHeadingTo = 0;

  /// Owner 2026-12-10 (map cars): between two fixes the car drives the
  /// stored route line (legRoute) from where it is drawn to the new fix
  /// projected on it, corners rounded, heading along the road; null when
  /// no line is known or the fix is off it (then a straight ease, as before).
  ({CarPath road, MeterFrame frame, double to})? _driverRoad;

  /// A fix this far from the route line is not on it.
  static const double _driverOffRouteMeters = 40;

  // M-08: last point the camera was fit to, so a fix that hasn't moved the
  // driver meaningfully doesn't re-trigger animateCamera every paint.
  /// Rider job 3: the framing last flown (driver point, leg, framed sheet);
  /// the same framing is never flown twice.
  String? _lastFitKey;

  /// A fit skipped while the sheet moved (see [_WaitingRideMap.cameraHeld]).
  bool _fitPending = false;

  /// The sheet rests again: the fit held back meanwhile runs now, once.
  void fitHeldCamera() {
    if (!_fitPending || !_mapReady) return;
    _maybeFitCamera();
  }

  bool get _inTrip => DriverEta.isInTrip(widget.tracking.status);

  @override
  void initState() {
    super.initState();
    // rider-u59: a map rebuilt mid-ride (after a route change) starts from
    // the driver's last known fix instead of waiting for the next one,
    // which a driver standing at the pickup may not send for a while.
    _updateDriverAnimation();
    _markers = _buildMarkers();
    _lastLegInTrip = _inTrip;
    LegRouteHub.changes.addListener(_onStoredLine);
    unawaited(_prepareMapVisuals());
  }

  /// v0.18.171: a new stored line for this trip (a read or a location
  /// event): redraw now, no route request.
  void _onStoredLine() {
    if (!mounted || !_mapReady || _paused) return;
    unawaited(_refreshRoadRoute(force: true));
  }

  String? get _tripId {
    final id = widget.rideId?.trim();
    return id == null || id.isEmpty ? null : id;
  }

  bool _lastLegInTrip = false;

  /// v0.18.171 (contract.json#googleRoadLines.rider): the stored line of
  /// this screen's leg, cut from the point nearest the car: on the way to
  /// the pickup the pickup legRoute; on trip the drop-off legRoute, else
  /// TripProjection.routePolyline. Null (the old path) when there is none
  /// or the car is more than 200 m from it.
  List<LatLng>? _storedLine(GeoPoint car) {
    final id = _tripId;
    if (id == null) return null;
    final leg = LegRouteHub.legOf(id);
    if (_lastLegInTrip != _inTrip) {
      // Leg switch: the other leg's line is gone.
      _lastLegInTrip = _inTrip;
      if (leg != null && leg.toPickup == _inTrip) LegRouteHub.dropLeg(id);
    }
    final current = LegRouteHub.legOf(id);
    final legLine =
        current != null &&
            current.toPickup != _inTrip &&
            _endsAtTarget(current.points)
        ? current.points
        : null;
    if (legLine != null) {
      final cut = cutLineAtCar(legLine, car);
      if (cut != null) return cut;
    }
    if (!_inTrip) return null;
    final tripLine = LegRouteHub.tripLineOf(id);
    if (tripLine == null || !_endsAtTarget(tripLine)) return null;
    return cutLineAtCar(tripLine, car);
  }

  /// A stored line is this route's only when it ends at the screen's
  /// target (the pickup, or on trip the destination); after a route
  /// change the old route's line is never drawn.
  bool _endsAtTarget(List<LatLng> line) {
    final target = _inTrip ? widget.destinationPosition : widget.pickupPosition;
    final end = line.last;
    return GeoDistance.metersBetween(
          end.latitude,
          end.longitude,
          target.latitude,
          target.longitude,
        ) <=
        legRouteMaxOffMeters;
  }

  @override
  void didUpdateWidget(covariant _WaitingRideMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.cameraBottomPadding - widget.cameraBottomPadding).abs() >
        1) {
      // The sheet came to rest at another stop: reframe for it, unless the
      // release already flew this framing (rider job 3).
      if (_mapReady) _maybeFitCamera();
    }
    if (oldWidget.pickupPosition == widget.pickupPosition &&
        oldWidget.destinationPosition == widget.destinationPosition &&
        oldWidget.pickupAddress == widget.pickupAddress &&
        oldWidget.destinationAddress == widget.destinationAddress &&
        _sameStops(oldWidget.stops, widget.stops) &&
        identical(oldWidget.tracking, widget.tracking) &&
        oldWidget.rideId == widget.rideId) {
      return;
    }
    final oldId = oldWidget.rideId?.trim();
    if (oldId != null && oldId.isNotEmpty) {
      if (oldId != _tripId) {
        // A different trip: the old trip's line is not this one's.
        LegRouteHub.dropTrip(oldId);
      }
      // A route change drops nothing here: a line that does not end at
      // this screen's target is never drawn ([_storedLine]), and the trip
      // reads drop the old route's lines (ApiRideRealtime), so a line
      // received for the new route right before this rebuild is kept.
    }
    _markers = _buildMarkers();
    _polylines = const <Polyline>{};
    _routeKey = null;
    _leaf = null;
    if (_mapReady) {
      unawaited(_refreshRoadRoute(force: true));
    }
  }

  @override
  void dispose() {
    LegRouteHub.changes.removeListener(_onStoredLine);
    _pendingRepaint?.cancel();
    _driverAnim.dispose();
    _markerSet.dispose();
    _mapSeat.dispose();
    super.dispose();
  }

  void paintIfDue() {
    if (_paused) return;
    final now = DateTime.now();
    if (_lastPaint != null &&
        now.difference(_lastPaint!) < const Duration(milliseconds: 400)) {
      // M-03: a fix arriving inside the throttle window used to be dropped
      // until the next unrelated event happened to call paintIfDue again.
      // Schedule one for the remainder of this window instead.
      final remaining =
          const Duration(milliseconds: 400) - now.difference(_lastPaint!);
      _pendingRepaint?.cancel();
      _pendingRepaint = Timer(remaining, () {
        if (mounted) paintIfDue();
      });
      return;
    }
    _lastPaint = now;
    _updateDriverAnimation();
    _syncTimePins();

    final next = _buildMarkers();
    // The pickup pin's look changes on arrival, not its place.
    final pinShown = pickupEtaPinShown(widget.tracking.status);
    final pinChanged = pinShown != _etaPinShown;
    _etaPinShown = pinShown;
    final markersChanged = pinChanged || !_sameMarkers(_markers, next);
    if (markersChanged && mounted) {
      // U7: no setState, no new map leaf; the marker listener updates it.
      _markers = next;
    }
    _maybeFitCamera();

    if (_mapReady &&
        (_lastRouteRefresh == null ||
            now.difference(_lastRouteRefresh!) >=
                const Duration(seconds: 10))) {
      unawaited(_refreshRoadRoute());
    }
  }

  /// Feeds a new fix into the from/to pair the animation eases between.
  /// The very first fix snaps (there is nothing to ease from yet).
  void _updateDriverAnimation() {
    final eta = widget.tracking.eta;
    final lat = eta?.latitude;
    final lng = eta?.longitude;
    final driverId = widget.tracking.driver?.id;
    if (driverId != null && driverId != _driverAnimOf) {
      // Another driver's car never starts where the first one stood.
      if (_driverAnimOf != null) {
        _driverAnim.stop();
        _driverAnimFrom = null;
        _driverAnimTo = null;
        _driverRoad = null;
        _lastFixArrivedAt = null;
      }
      _driverAnimOf = driverId;
    }
    if (lat == null || lng == null) return;
    final next = LatLng(lat, lng);
    final previousTo = _driverAnimTo;
    if (previousTo != null &&
        previousTo.latitude == next.latitude &&
        previousTo.longitude == next.longitude) {
      return;
    }
    final arrivedAt = DateTime.now();
    final previousArrival = _lastFixArrivedAt;
    _lastFixArrivedAt = arrivedAt;
    if (previousTo == null) {
      // First fix: nothing to animate from.
      _driverAnimFrom = next;
      _driverAnimTo = next;
      _driverHeadingFrom = 0;
      _driverHeadingTo = 0;
      return;
    }
    if (!driverMarkerEases) {
      // rider-u58: one marker update per fix, no in-between positions.
      final heading = _bearingDegrees(previousTo, next) ?? _driverHeadingTo;
      _driverAnim.stop();
      _driverAnimFrom = next;
      _driverAnimTo = next;
      _driverHeadingFrom = heading;
      _driverHeadingTo = heading;
      return;
    }
    final from = _currentDriverPosition() ?? previousTo;
    _driverHeadingFrom = _currentDriverHeading();
    _driverRoad = _roadBetween(from, next);
    _driverAnimFrom = from;
    _driverAnimTo = next;
    final road = _driverRoad;
    _driverHeadingTo = road != null
        ? road.road.at(road.to).heading
        : _bearingDegrees(previousTo, next) ?? _driverHeadingFrom;
    _driverAnim
      ..stop()
      ..duration = driverEaseDuration(
        previousArrival == null ? null : arrivedAt.difference(previousArrival),
      )
      ..forward(from: 0);
  }

  /// The stored route line from [from] to the fix [next] projected on it,
  /// or null (no line, or the fix is off it).
  ({CarPath road, MeterFrame frame, double to})? _roadBetween(
    LatLng from,
    LatLng next,
  ) {
    final line = _storedLine(GeoPoint(from.latitude, from.longitude));
    if (line == null || line.length < 2) return null;
    final frame = MeterFrame(GeoPoint(from.latitude, from.longitude));
    final road = CarPath([
      frame.toMeters(GeoPoint(from.latitude, from.longitude)),
      for (final p in line) frame.toMeters(GeoPoint(p.latitude, p.longitude)),
    ]);
    final fix = frame.toMeters(GeoPoint(next.latitude, next.longitude));
    final to = road.project(fix);
    if ((road.at(to).point - fix).length > _driverOffRouteMeters) return null;
    if (to <= 0.5) return null;
    return (road: road, frame: frame, to: to);
  }

  LatLng? _currentDriverPosition() {
    final from = _driverAnimFrom;
    final to = _driverAnimTo;
    if (from == null || to == null) return to;
    final t = _driverAnim.value;
    final road = _driverRoad;
    if (road != null) {
      // Along the road: slower through the turns, steady on straights.
      final s = road.road.distanceAtTimeFraction(0, road.to, t);
      final p = road.frame.toGeo(road.road.at(s).point);
      return LatLng(p.latitude, p.longitude);
    }
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  double _currentDriverHeading() {
    if (_driverAnimFrom == null) return _driverHeadingTo;
    final road = _driverRoad;
    if (road != null) {
      final s = road.road.distanceAtTimeFraction(0, road.to, _driverAnim.value);
      return road.road.at(s).heading;
    }
    return lerpHeading(_driverHeadingFrom, _driverHeadingTo, _driverAnim.value);
  }

  /// Initial bearing from [from] to [to] in degrees, or null when the two
  /// points coincide (no direction to point).
  double? _bearingDegrees(LatLng from, LatLng to) {
    if (from.latitude == to.latitude && from.longitude == to.longitude) {
      return null;
    }
    final lat1 = from.latitude * math.pi / 180;
    final lat2 = to.latitude * math.pi / 180;
    final dLng = (to.longitude - from.longitude) * math.pi / 180;
    final y = math.sin(dLng) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    return normalizeHeading(math.atan2(y, x) * 180 / math.pi);
  }

  void _maybeFitCamera() {
    if (_paused) return;
    final driver = _currentDriverPosition();
    if (driver == null) return;
    if (widget.cameraHeld?.call() ?? false) {
      _fitPending = true;
      return;
    }
    _fitPending = false;
    // A follow update: it leaves a map the rider is holding or has just
    // moved alone (the camera never moves under a finger).
    _fitFor(driver, widget.cameraBottomPadding, follow: true);
  }

  /// Rider job 3 (Fable 2d): the sheet was released toward [sheet] (its
  /// target stop's height): the camera leaves now for that stop's framing,
  /// with the sheet's duration and curve. Not held back by
  /// [_WaitingRideMap.cameraHeld] (that is for driver fixes only).
  void fitForSheet(double sheet) {
    if (_paused || !_mapReady) return;
    final driver = _currentDriverPosition();
    if (driver == null) return;
    _fitFor(
      driver,
      sheet,
      duration: MoveraMotion.of(context, MoveraDurations.large),
      curve: MoveraCurves.snap,
    );
  }

  void _fitFor(
    LatLng driver,
    double sheet, {
    bool follow = false,
    Duration? duration,
    Curve? curve,
  }) {
    final framed = math.min(sheet, widget.cameraMiddleSheet);
    final key =
        '${driver.latitude},${driver.longitude}|$_inTrip|${framed.round()}';
    if (key == _lastFitKey) return;
    _lastFitKey = key;
    final target = _inTrip ? widget.destinationPosition : widget.pickupPosition;
    final media = MediaQuery.maybeOf(context);
    // Over a high sheet the map box stands up by [lift]: the same place on
    // the screen.
    final lift = LogoOverSheet.lift(framed, media?.size.height ?? 800);
    final fit = waitingSheetFit(
      driver: GeoPoint(driver.latitude, driver.longitude),
      target: GeoPoint(target.latitude, target.longitude),
      viewport: media?.size ?? const Size(390, 800),
      topInset: (media?.padding.top ?? 0) + lift,
      sheet: framed - lift,
      middle: widget.cameraMiddleSheet,
    );
    unawaited(
      AppScope.instance.maps.fitBounds(
        fit.southwest,
        fit.northeast,
        padding: fit.padding,
        follow: follow,
        duration: duration,
        curve: curve,
      ),
    );
  }

  bool _sameMarkers(Set<Marker> current, Set<Marker> next) {
    if (identical(current, next)) return true;
    if (current.length != next.length) return false;
    final byId = <String, LatLng>{
      for (final marker in current) marker.markerId.value: marker.position,
    };
    for (final marker in next) {
      final position = byId[marker.markerId.value];
      if (position == null || position != marker.position) return false;
    }
    return true;
  }

  /// Labels for the time pins from the live ETA; new icons only when the
  /// label changes (minute granularity), never on every animation tick.
  void _syncTimePins() {
    final eta = widget.tracking.eta;
    final seconds = eta?.seconds;
    // Fable round 4: a stale ETA (no fresh driver position for 2 min) puts
    // no minutes on the map pins, as every other screen says "stale".
    // Without any place (another driver, none of his own yet) neither.
    if (eta == null || eta.stale) {
      if (_pickupTimePin != null || _destinationTimePin != null) {
        _pickupTimePin = null;
        _destinationTimePin = null;
        _timePinKey = null;
        _markers = _buildMarkers();
      }
      return;
    }
    if (seconds == null) return;
    final inTrip = _inTrip;
    final now = DateTime.now();
    final toPickupMin = (seconds / 60).ceil().clamp(1, 999);
    // route-eta-2026-12-01 (one arrive-by formula): on trip the server ETA
    // (at + seconds; [seconds] is already aged); coming to the pickup the
    // pickup ETA + the booked trip time from the server
    // (TripProjection.tripSeconds). No local estimate: without the trip
    // time there is no arrival label yet.
    final tripSeconds = _tripId == null
        ? null
        : LegRouteHub.tripSecondsOf(_tripId!);
    final arrive = waitingArrivalAt(
      inTrip: inTrip,
      seconds: seconds,
      tripSeconds: tripSeconds,
      now: now,
    );
    final pickupLabel = context.l10n.minLineBreak('$toPickupMin');
    // route-eta-2026-12-01 (Fable review): no trip time = the plain
    // destination pin, never an empty bubble.
    final arriveLabel = arrive == null
        ? null
        : context.l10n.arriveBy(clockTime(arrive));
    final shown = pickupEtaPinShown(widget.tracking.status);
    final key = '$inTrip|$shown|$pickupLabel|$arriveLabel';
    if (key == _timePinKey) return;
    _timePinKey = key;
    unawaited(() async {
      final pins = await Future.wait([
        RouteTimeMarker.createIcon(pickup: true, label: pickupLabel),
        if (arriveLabel != null)
          RouteTimeMarker.createIcon(pickup: false, label: arriveLabel),
      ]);
      if (!mounted || key != _timePinKey) return;
      _pickupTimePin = pins[0];
      _destinationTimePin = arriveLabel == null ? null : pins[1];
      _markers = _buildMarkers();
    }());
  }

  static bool _sameStops(List<RouteStop> a, List<RouteStop> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// How close to the drop-off a road line must end to be the trip's route.
  static const double rideCheckRouteEndMeters = 150;

  /// Fable round 4: the ride check takes a road line only when it ends at
  /// the drop-off (a leg to a stop is not the trip's route); each new one
  /// replaces the last (the monitor accepts route updates).
  void _feedRideCheck(List<LatLng> points) {
    if (points.length < 3) return;
    final end = points.last;
    final to = widget.destinationPosition;
    final meters = GeoDistance.metersBetween(
      end.latitude,
      end.longitude,
      to.latitude,
      to.longitude,
    );
    if (meters > rideCheckRouteEndMeters) return;
    widget.onTripRoute?.call([
      for (final point in points) GeoPoint(point.latitude, point.longitude),
    ]);
  }

  Set<Marker> _buildMarkers() {
    final driverPosition = _currentDriverPosition();
    final timePin = pickupEtaPinShown(widget.tracking.status)
        ? _pickupTimePin
        : null;
    final pickupIcon = timePin ?? _riderPuck;
    final destinationIcon = _destinationTimePin ?? _destinationPin;
    return {
      if (!_inTrip && pickupIcon != null)
        Marker(
          markerId: const MarkerId('pickup'),
          position: widget.pickupPosition,
          infoWindow: InfoWindow(title: shortPickupPlace(widget.pickupAddress)),
          icon: pickupIcon,
          anchor: timePin != null
              ? RouteTimeMarker.anchor
              : const Offset(0.5, 0.5),
        ),
      ...routeStopMarkers(widget.stops),
      Marker(
        markerId: const MarkerId('destination'),
        position: widget.destinationPosition,
        infoWindow: InfoWindow(
          title: shortPickupPlace(widget.destinationAddress),
        ),
        icon:
            destinationIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        anchor: _destinationTimePin != null
            ? RouteTimeMarker.anchor
            : const Offset(0.5, 0.5),
      ),
      if (driverPosition != null) _driverMarker(driverPosition),
    };
  }

  /// rider-u61: on the web the car bitmap comes turned (the plugin ignores
  /// rotation there).
  Marker _driverMarker(LatLng position) {
    final look = MoveraVehicleMarker.look(
      _driverCar,
      _currentDriverHeading(),
      onReady: () {
        if (mounted) setState(() {});
      },
    );
    return Marker(
      markerId: const MarkerId('driver'),
      position: position,
      rotation: look.rotation,
      flat: true,
      anchor: const Offset(0.5, 0.5),
      icon:
          look.icon ??
          BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet),
    );
  }

  Future<void> _prepareMapVisuals() async {
    final icons = await Future.wait<BitmapDescriptor>([
      RouteEndpointMarker.createIcon(pickup: true),
      MoveraVehicleMarker.createIcon(),
      RouteEndpointMarker.createIcon(pickup: false),
    ]);
    if (!mounted) return;
    setState(() {
      _riderPuck = icons[0];
      _destinationPin = icons[2];
      _driverCar = icons[1];
      _markers = _buildMarkers();
      _leaf = null;
    });
  }

  /// rider-u62/u63: how many of the trip's stops, in order, the car has
  /// reached (come within [_stopReachedMeters] of). The route from the
  /// driver goes through the rest.
  int _stopsReached = 0;
  static const double _stopReachedMeters = 80;

  void _noteStopsReached(GeoPoint driverPoint) {
    final stops = widget.stops;
    var reached = _stopsReached;
    while (reached < stops.length) {
      final stop = stops[reached];
      final meters = GeoDistance.metersBetween(
        driverPoint.latitude,
        driverPoint.longitude,
        stop.latitude,
        stop.longitude,
      );
      if (meters > _stopReachedMeters) break;
      reached += 1;
    }
    if (reached != _stopsReached) {
      _stopsReached = reached;
      _routeKey = null; // The next refresh draws the remaining legs.
    }
  }

  /// The stops still ahead of the car, in order.
  List<GeoPoint> _remainingStops() {
    final stops = widget.stops;
    final reached = _stopsReached.clamp(0, stops.length);
    return [
      for (final stop in stops.sublist(reached))
        GeoPoint(stop.latitude, stop.longitude),
    ];
  }

  ({GeoPoint from, List<GeoPoint> via, GeoPoint to})? _routeEndpoints() {
    final eta = widget.tracking.eta;
    final driverPoint = eta?.latitude != null && eta?.longitude != null
        ? GeoPoint(eta!.latitude!, eta.longitude!)
        : null;

    if (_inTrip) {
      if (driverPoint != null) _noteStopsReached(driverPoint);
      return (
        from:
            driverPoint ??
            GeoPoint(
              widget.pickupPosition.latitude,
              widget.pickupPosition.longitude,
            ),
        // rider-u62/u63: through the stops still ahead, never straight to
        // the destination past them.
        via: _remainingStops(),
        to: GeoPoint(
          widget.destinationPosition.latitude,
          widget.destinationPosition.longitude,
        ),
      );
    }

    if (driverPoint == null) return null;
    return (
      from: driverPoint,
      via: const <GeoPoint>[],
      to: GeoPoint(
        widget.pickupPosition.latitude,
        widget.pickupPosition.longitude,
      ),
    );
  }

  Future<void> _refreshRoadRoute({bool force = false}) async {
    if (!_mapReady || _paused) return;
    final endpoints = _routeEndpoints();
    if (endpoints == null) return;

    String keyFor(GeoPoint point) =>
        '${point.latitude.toStringAsFixed(4)},${point.longitude.toStringAsFixed(4)}';
    final requestKey =
        '${_inTrip ? 'trip' : 'pickup'}:${keyFor(endpoints.from)}>'
        '${endpoints.via.map(keyFor).join('>')}>${keyFor(endpoints.to)}';
    if (!force && requestKey == _routeKey) return;

    _routeKey = requestKey;
    _lastRouteRefresh = DateTime.now();
    final stored = widget.tracking.eta?.latitude != null
        ? _storedLine(endpoints.from)
        : null;
    if (stored != null) {
      // The stored Google line: no POST /routes, not approximate. A POST
      // /routes answer still on its way is for an older key and is
      // dropped when it lands (it must never replace the Google line).
      _routeKey = 'stored:$requestKey';
      if (_inTrip) _feedRideCheck(stored);
      setState(() {
        _polylines = _moveraLine(
          resolvedRoutePolyline(
            id: 'active-road-route',
            points: stored,
            color: RiderRouteStyle.moveraGreen,
          ),
        );
        _approximateRoute = false;
        _leaf = null;
      });
      return;
    }
    // route-eta-2026-12-01 (Fable review): no stored leg = NO line. The
    // POST /routes fallback is gone: the screen waits for the server's leg
    // (TripProjection.leg, re-read on every new eta.legVersion).
    if (!mounted || _routeKey != requestKey) return;
    // Review round 3: the ride check still gets the trip's server road line
    // (TripProjection.routePolyline) while no leg is stored.
    final tripId = widget.rideId?.trim();
    final tripLine = _inTrip && tripId != null && tripId.isNotEmpty
        ? LegRouteHub.tripLineOf(tripId)
        : null;
    if (tripLine != null && tripLine.length > 2) _feedRideCheck(tripLine);
    setState(() {
      _polylines = const <Polyline>{};
      _approximateRoute = false;
      _leaf = null;
    });
  }

  /// v0.18.171 (contract.json#googleRoadLines.rider): Movera colours only
  /// (#12201C edge, #2FBF5B line), never blue.
  static Set<Polyline> _moveraLine(Polyline route) => styledRoute(
    route,
    casing: RiderRouteStyle.moveraInk,
    colorAt: RiderRouteStyle.moveraAt,
  );

  /// The map is ready on this screen: its owner, then the trip's road.
  void _takeMap(GoogleMapController controller) {
    _mapReady = true;
    _controller = controller;
    AppScope.instance.maps.attach(controller, owner: MapOwners.waiting);
    unawaited(_refreshRoadRoute(force: true));
  }

  Widget _buildMap(Set<Marker> markers) {
    return RideStageMapSlot(
      seat: _mapSeat,
      placeholder: const ColoredBox(color: Color(0xFFF6F5F1)),
      // Finding's map, taken over: no onMapCreated comes for it.
      onAdopted: (controller) {
        if (_paused) {
          _controller = controller;
          _mapReady = true;
          return;
        }
        _takeMap(controller);
      },
      builder: (context, sharedKey) => _buildOwnMap(markers, sharedKey),
    );
  }

  Widget _buildOwnMap(Set<Marker> markers, Key? sharedKey) {
    return LogoOverSheet(
      height: MediaQuery.sizeOf(context).height,
      sheet: widget.sheet,
      covers: widget.covers,
      covered: () => widget.coveredBelow?.call() ?? 0,
      builder: (context, padding) => CustomGoogleMap(
        key: sharedKey ?? const ValueKey('waiting-map'),
        livePadding: padding,
        // Owner, live test 2026-10-26 (N6): the booking and trip maps stay
        // flat; the route is read from above, never along a tilted horizon.
        tiltWithZoom: false,
        initialPosition: widget.initialPosition,
        markers: markers,
        polylines: _polylines,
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
          _mapSeat.noteCreated(controller);
          _takeMap(controller);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: _leaf ??= RepaintBoundary(
            child: ValueListenableBuilder<Set<Marker>>(
              valueListenable: _markerSet,
              builder: (context, markers, _) => _buildMap(markers),
            ),
          ),
        ),
        if (_approximateRoute)
          Positioned(
            left: 12,
            bottom: 12,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  context.l10n.approximateRoute,
                  style: TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
