import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/finding_driver/presentation/adjust_pickup_banner.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/application/share_location_memory.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';

/// One GPS fix: the point and its accuracy (m).
typedef RideFix = ({GeoPoint point, double? accuracyMeters});

/// Whether location is allowed now. Never asks.
Future<bool> rideLocationAllowed([
  LocationRepository repo = const LocationRepository(),
]) async {
  try {
    final permission = await repo.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  } catch (_) {
    return false;
  }
}

/// The phone's fix, only when location is already allowed (this widget
/// never asks for the permission itself). Null: no fix now.
///
/// RIDER-PLACE-ACCURACY: with Precise off (iOS "Precise: Off", Android
/// "Approximate") there is no fix either: such a place can be hundreds of
/// metres off whatever accuracy it claims, so it is neither sent to the
/// driver nor offered as the pickup (rider-u114). Sharing then waits as it
/// does indoors.
Future<RideFix?> currentRideFix([
  LocationRepository repo = const LocationRepository(),
]) async {
  try {
    if (!await rideLocationAllowed(repo)) return null;
    if (await repo.isApproximateOnly()) return null;
    final at = await repo.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 6),
      ),
    );
    return (
      point: GeoPoint(at.latitude, at.longitude),
      accuracyMeters: at.accuracy,
    );
  } catch (_) {
    return null;
  }
}

/// LOC-7B (the owner's decision 2026-12-24 12:41 UTC, option B): the
/// phone's fixes while sharing is on, also with the app in the background or
/// the phone locked. iPhone: the permission stays "While using" (never
/// "Always"); background location updates with the blue indicator, so the
/// rider sees it. Android: a foreground service of type location with a
/// plain notice; no background location permission. Nothing on the web.
/// Empty when location is not allowed or Precise is off (rider-u114).
Stream<RideFix> backgroundRideFixes({
  LocationRepository repo = const LocationRepository(),
  Duration every = const Duration(seconds: 8),
}) async* {
  if (kIsWeb) return;
  if (!await rideLocationAllowed(repo)) return;
  if (await repo.isApproximateOnly()) return;
  final LocationSettings settings;
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      settings = AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    case TargetPlatform.android:
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        intervalDuration: every,
        // The owner (14:12 UTC): no new words; the notice says the switch's
        // own words, no second line.
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: L10n.current.liveShareSwitch,
          notificationText: '',
          setOngoing: true,
        ),
      );
    default:
      return;
  }
  yield* Geolocator.getPositionStream(locationSettings: settings).map(
    (at) => (
      point: GeoPoint(at.latitude, at.longitude),
      accuracyMeters: at.accuracy,
    ),
  );
}

/// Contract v0.18.144 (owner 2026-11-20; approved mockup screens 6 and 7):
/// the ride screen's adjust-pickup banner and, while the driver comes, the
/// rider's "Share my location" switch. Lives only while the ride screen is
/// open: the GPS read and the sends stop with it (server CPU, audits/load).
class RideLocationTools extends StatefulWidget {
  const RideLocationTools({
    super.key,
    required this.tripId,
    required this.phase,
    required this.pickup,
    required this.settings,
    required this.senders,
    required this.onAdjust,
    this.bookedPickup,
    this.maxMoveMeters,
    this.driverName,
    this.fix = currentRideFix,
    this.allowed = rideLocationAllowed,
    this.bannerAllowed = true,
    this.backgroundFixes = backgroundRideFixes,
  });

  /// LOC-7B: in the background, with no answer from the server for this
  /// long the ride's state is not known: sharing stops by itself (it comes
  /// back when the rider is back in front, as before).
  static const unknownRideLimit = Duration(minutes: 5);

  /// LOC-7B: the phone's fixes while sharing is on, in front and in the
  /// background ([backgroundRideFixes]). They keep the app awake on the
  /// iPhone while it is in the background.
  final Stream<RideFix> Function({LocationRepository repo, Duration every})
  backgroundFixes;

  /// False where the pickup cannot move now (the driver has arrived):
  /// no banner (contract: not at arrived).
  final bool bannerAllowed;

  final String? tripId;
  final AdjustPickupPhase phase;
  final GeoPoint pickup;
  final GeoPoint? bookedPickup;
  final int? maxMoveMeters;
  final String? driverName;
  final LiveLocationSettings settings;

  /// Makes the live sender (`liveLocationSenders(api)`).
  final LiveLocationSenders senders;

  /// Moves the pickup to the point (the screen's own path: the v0.18.143
  /// route change while searching, `PATCH { pickup }` after accept). True
  /// when it moved.
  final Future<bool> Function(GeoPoint to) onAdjust;
  final Future<RideFix?> Function() fix;

  /// Whether location is allowed: without a fix this tells "try again" from
  /// "off".
  final Future<bool> Function() allowed;

  @override
  State<RideLocationTools> createState() => RideLocationToolsState();
}

@visibleForTesting
class RideLocationToolsState extends State<RideLocationTools>
    with WidgetsBindingObserver {
  Timer? _timer;
  RideFix? _fix;
  DateTime? _fixAt;
  bool _lastReadFailed = false;
  bool _away = false;

  /// The pickup (as lat,lng text) the banner was closed or used for.
  String? _closedFor;
  String get _pickupKey =>
      '${widget.pickup.latitude},${widget.pickup.longitude}';
  bool _busy = false;
  bool _sharing = false;
  bool _zoneOff = false;
  LiveLocationSender? _sender;

  /// LOC-7B: the phone's fixes while sharing is on (also in the background).
  StreamSubscription<RideFix>? _fixes;

  void _watchFixes() {
    unawaited(_fixes?.cancel());
    _fixes = widget
        .backgroundFixes(every: _every)
        .listen(
          (fix) {
            if (!mounted) return;
            setState(() {
              _fix = fix;
              _fixAt = DateTime.now();
              _lastReadFailed = false;
            });
          },
          // No plugin (tests, web) or the phone said no: the timed reads go
          // on as before.
          onError: (Object _) {},
          cancelOnError: true,
        );
  }

  void _unwatchFixes() {
    unawaited(_fixes?.cancel());
    _fixes = null;
  }

  /// Decision 274: the ride he switched sharing on for ([ShareLocationMemory]);
  /// null: not on, or switched off. While the app is away sharing is off, and
  /// it starts again from here.
  String? _wantedFor;

  /// He used the switch: the saved choice, read later, is old.
  bool _switched = false;

  /// An on that still waits for its first fix.
  bool _starting = false;

  /// The last "sharing off" on its way to the server.
  Future<void>? _stopping;

  Duration get _every => Duration(seconds: widget.settings.sendEverySeconds);

  /// Whether the banner can show at all (0 m = off in the zone).
  bool get _bannerPossible =>
      widget.bannerAllowed && widget.settings.adjustPickupMeters > 0;

  /// Battery: the GPS is read every [_every] while sharing (the sender
  /// reuses that one fix), every 30 s while only the banner can show, and
  /// not at all when neither can.
  Duration? get _readEvery => _away
      // LOC-7B: sharing goes on in the background; nothing else reads.
      ? (_sharing ? _every : null)
      : _sharing
      ? _every
      : _bannerPossible
      ? bannerReadEvery
      : null;

  @visibleForTesting
  static const bannerReadEvery = Duration(seconds: 30);

  Duration? _armedFor;

  void _arm() {
    final every = _readEvery;
    if (every == _armedFor && (_timer != null || every == null)) return;
    _timer?.cancel();
    _timer = null;
    _armedFor = every;
    if (every == null) return;
    unawaited(_read());
    _timer = Timer.periodic(every, (_) => unawaited(_read()));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _away = _isAway(WidgetsBinding.instance.lifecycleState);
    _arm();
    // Killed and opened again: the choice for this ride is on the phone.
    unawaited(
      ShareLocationMemory.tripId().then((id) {
        if (!mounted || _switched) return;
        _wantedFor = id;
        _comeBack();
      }),
    );
  }

  static bool _isAway(AppLifecycleState? state) =>
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.detached;

  /// Starts sharing again on the ride he had it on for, when all of it still
  /// holds: this ride, the driver comes, the zone allows it, the app is in
  /// front.
  void _comeBack() {
    if (_wantedFor == null ||
        _wantedFor != widget.tripId ||
        _sharing ||
        _starting ||
        _away ||
        _zoneOff ||
        !widget.settings.share ||
        widget.phase != AdjustPickupPhase.driverComing) {
      return;
    }
    unawaited(_setSharing(true));
  }

  /// Sharing does not come back by itself any more.
  void _forget() {
    _switched = true;
    if (_wantedFor == null) return;
    _wantedFor = null;
    unawaited(ShareLocationMemory.forget());
  }

  /// The switch, by hand.
  void _switch(bool on) {
    final id = widget.tripId;
    if (id == null) return;
    if (on) {
      _switched = true;
      _wantedFor = id;
      unawaited(ShareLocationMemory.remember(id));
    } else {
      _forget();
    }
    unawaited(_setSharing(on));
  }

  /// Hidden or paused: no GPS read and no send; sharing turns off. Back in
  /// front: the banner's reads start again, and sharing if he had it on for
  /// this ride (decision 274).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = _isAway(state);
    if (away == _away && state != AppLifecycleState.resumed) return;
    _away = away;
    // LOC-7B (owner 12:41, replaces decision 274's "no GPS, no sending"):
    // sharing goes on in the background; only the banner's reads stop.
    _arm();
    if (!away) _comeBack();
  }

  /// The last fix when it is fresh enough for the banner (30 s reads: at
  /// most 2 x 30 s old, and the last read did not fail).
  RideFix? get freshFixForBanner {
    final at = _fixAt;
    if (_lastReadFailed || at == null) return null;
    final every = _readEvery ?? bannerReadEvery;
    return DateTime.now().difference(at) > every * 2 ? null : _fix;
  }

  /// The fix the sender may use: a successful read at most 2 × the send
  /// interval old; else null (then nothing is sent).
  GeoPoint? get freshPoint {
    final at = _fixAt;
    if (_lastReadFailed || at == null) return null;
    if (DateTime.now().difference(at) > _every * 2) return null;
    return _fix?.point;
  }

  @override
  void didUpdateWidget(covariant RideLocationTools oldWidget) {
    super.didUpdateWidget(oldWidget);
    _arm();
    // Sharing is only while the driver comes (accept until pickup).
    if (widget.phase != AdjustPickupPhase.driverComing) {
      if (oldWidget.phase == AdjustPickupPhase.driverComing) _forget();
      if (_sharing) unawaited(_setSharing(false));
    } else if (oldWidget.tripId != widget.tripId && _sharing) {
      // Another ride: never on by itself.
      unawaited(_setSharing(false));
    } else {
      // The zone's settings or the ride's id came later.
      _comeBack();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_fixes?.cancel());
    // Ride screen closed (pickup, ride end, cancel): sharing stops.
    unawaited(_sender?.stop());
    super.dispose();
  }

  Future<void> _read() async {
    // LOC-7B: in the background with no answer for too long, the ride's
    // state is not known: sharing stops (not forgotten: back in front it
    // comes back).
    final sender = _sender;
    if (_away &&
        _sharing &&
        sender != null &&
        _every * sender.unanswered >= RideLocationTools.unknownRideLimit) {
      unawaited(_setSharing(false));
      return;
    }
    final fix = await widget.fix();
    if (!mounted) return;
    if (fix == null) {
      // setState: a banner built on the old fix hides.
      setState(() => _lastReadFailed = true);
      return;
    }
    final was = _lastReadFailed;
    setState(() {
      _fix = fix;
      _fixAt = DateTime.now();
      _lastReadFailed = false;
    });
    // Indoors a read can fail for a while: the first good one goes out now.
    if (was) unawaited(_sender?.tick());
  }

  int? get _meters {
    // The banner follows the same freshness rule as the sender.
    final fix = freshFixForBanner;
    if (fix == null || !_bannerPossible || _closedFor == _pickupKey) {
      return null;
    }
    return AdjustPickup.metersToShow(
      phase: widget.phase,
      gps: fix.point,
      accuracyMeters: fix.accuracyMeters,
      pickup: widget.pickup,
      thresholdMeters: widget.settings.adjustPickupMeters,
      bookedPickup: widget.bookedPickup,
      maxMoveMeters: widget.maxMoveMeters,
    );
  }

  Future<void> _adjust() async {
    final fix = freshFixForBanner;
    if (fix == null || _busy) return;
    setState(() => _busy = true);
    final moved = await widget.onAdjust(fix.point);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (moved) _closedFor = _pickupKey;
    });
    if (moved) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.liveAdjustPickupDone)),
        );
    }
  }

  /// Each _setSharing call takes a new number; a call that finds a newer
  /// one after an await gives up, so overlapping taps leave one sender.
  int _shareGen = 0;

  /// The live sender (tests).
  @visibleForTesting
  LiveLocationSender? get sender => _sender;

  /// The switch as a tap sets it (tests: an off while an on still waits
  /// for the GPS, which a tap cannot do while the switch shows off).
  @visibleForTesting
  Future<void> debugSetSharing(bool on) => _setSharing(on);

  Future<void> _setSharing(bool on) async {
    final id = widget.tripId;
    if (id == null) return;
    final gen = ++_shareGen;
    _starting = on;
    if (on) {
      final first = await widget.fix();
      if (gen != _shareGen || !mounted) return;
      // Indoors the first read can take too long: with the permission there it
      // stays on and tries again with every read; nothing is sent until then.
      final allowed = first != null || await widget.allowed();
      if (gen != _shareGen || !mounted) return;
      // The screen moved past "driver coming", the app went away, or no
      // location permission: the switch stays off.
      if (_away || widget.phase != AdjustPickupPhase.driverComing || !allowed) {
        _starting = false;
        if (!allowed && !_away) _forget();
        final old = _sender;
        _sender = null;
        await old?.stop();
        if (gen != _shareGen || !mounted) return;
        setState(() => _sharing = false);
        _arm();
        return;
      }
      // The older sender (a double tap) stops right before the new one.
      final old = _sender;
      _sender = null;
      await old?.stop(tellServer: false);
      // Back very soon: the "off" of the going away lands first.
      await _stopping?.timeout(const Duration(seconds: 3), onTimeout: () {});
      if (gen != _shareGen || !mounted) return;
      if (_away) {
        _starting = false;
        return;
      }
      setState(() {
        if (first != null) {
          _fix = first;
          _fixAt = DateTime.now();
        }
        _lastReadFailed = first == null;
      });
      _sender = widget.senders(
        tripId: id,
        every: _every,
        // LOC-6c: nothing goes out until the trip was read back from the
        // server (after a restart the phone does not know yet whether it
        // is a guest's ride), and never for a guest's ride.
        position: () async =>
            GuestNames.instance.ownRideKnown(id) ? freshPoint : null,
        // Read with the point (no await between): the same fix.
        accuracyMeters: () => _fix?.accuracyMeters,
        onStopped: (why) {
          if (!mounted) return;
          _unwatchFixes();
          _forget();
          setState(() {
            _sharing = false;
            if (why == LiveShareStop.zoneOff) _zoneOff = true;
          });
          _arm();
        },
      )..start();
      _watchFixes();
      _starting = false;
    } else {
      _unwatchFixes();
      final sender = _sender;
      _sender = null;
      // Off from now, also while the server is still told: he may be back
      // before that is done.
      _sharing = false;
      if (sender != null) _stopping = sender.stop();
      await _stopping;
      if (gen != _shareGen) return;
    }
    if (mounted) setState(() => _sharing = on);
    _arm();
  }

  @override
  Widget build(BuildContext context) {
    final meters = _meters;
    final showShare =
        widget.settings.share &&
        !_zoneOff &&
        widget.tripId != null &&
        widget.phase == AdjustPickupPhase.driverComing;
    if (meters == null && !showShare) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (meters != null) ...[
          AdjustPickupBanner(
            meters: meters,
            busy: _busy,
            onAdjust: _adjust,
            onClose: () => setState(() => _closedFor = _pickupKey),
          ),
          const SizedBox(height: 12),
        ],
        if (showShare) ...[
          ShareLocationCard(
            on: _sharing,
            driverName: widget.driverName,
            onChanged: _switch,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// The rider's "Share my location" switch (approved mockup screen 7).
class ShareLocationCard extends StatelessWidget {
  const ShareLocationCard({
    super.key,
    required this.on,
    required this.onChanged,
    this.driverName,
  });

  final bool on;
  final String? driverName;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = (driverName ?? '').trim();
    return Container(
      key: const Key('share-location-card'),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MoveraTokens.line),
      ),
      child: Row(
        children: [
          const Icon(Icons.my_location_rounded, color: MoveraTokens.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.liveShareSwitch,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: MoveraTokens.ink,
                  ),
                ),
                if (name.isNotEmpty)
                  Text(
                    l10n.liveRiderShareBody(name),
                    style: const TextStyle(color: MoveraTokens.muted),
                  ),
                Text(
                  l10n.livePrivacyNote,
                  style: const TextStyle(
                    fontSize: 12,
                    color: MoveraTokens.subtle,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('share-location-switch'),
            value: on,
            activeTrackColor: MoveraTokens.accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
