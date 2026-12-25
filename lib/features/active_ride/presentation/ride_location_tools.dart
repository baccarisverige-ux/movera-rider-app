import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/adjust_pickup.dart';
import 'package:movera_rider/features/active_ride/application/live_location_share.dart';
import 'package:movera_rider/features/active_ride/application/ride_fix_watch.dart';
import 'package:movera_rider/features/finding_driver/presentation/adjust_pickup_banner.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/ride_booking/application/share_location_memory.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';

export 'package:movera_rider/features/active_ride/application/ride_fix_watch.dart'
    show RideFix;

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

/// The phone's own question for the location, when it can still be asked.
/// True: allowed now.
Future<bool> requestRideLocation([
  LocationRepository repo = const LocationRepository(),
]) async {
  try {
    if (await rideLocationAllowed(repo)) return true;
    final answer = await repo.requestPermission();
    return answer == LocationPermission.always ||
        answer == LocationPermission.whileInUse;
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

/// Contract v0.18.144 (owner 2026-11-20; approved mockup screens 6 and 7):
/// the ride screen's adjust-pickup banner and, while the driver comes, the
/// rider's "Share my location" switch. Lives only while the ride screen is
/// open: the GPS read and the sends stop with it (server CPU, audits/load).
///
/// Owner 2026-12-24 ("Ask user only once then it's allways on !"): with a yes
/// ([ask], once) sharing is on by itself on every ride while the driver
/// comes, and with a [watch] it goes on with the phone locked or another app
/// in front. Off by hand is off for that ride.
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
    this.watch,
    this.ask,
    this.request,
    this.stillComing,
    this.preciseOff,
  });

  /// Whether the phone gives only an approximate place: nothing is sent then,
  /// and the card says why. It starts by itself once Precise is on.
  final Future<bool> Function()? preciseOff;

  /// The phone's place that goes on with the app away; null (a browser):
  /// sharing pauses while the app is away and comes back (decision 274).
  final RideFixWatch? Function()? watch;

  /// Asks "Share your location", once for all rides. True / false: the
  /// rider's answer. Null: it could not be asked now; it is tried again.
  final Future<ShareAnswer> Function()? ask;

  /// The phone's own permission question; true: allowed.
  final Future<bool> Function()? request;

  /// Whether this ride, read NOW, still has its driver on the way to an own,
  /// not blocked rider. Nothing is drawn while the app is away, so the
  /// widget's own [phase] can be old then. False: sharing stops.
  final bool Function()? stillComing;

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

  /// Decision 274: the ride he switched sharing on for ([ShareLocationMemory]);
  /// null: not on, or switched off. While the app is away sharing is off, and
  /// it starts again from here.
  String? _wantedFor;

  /// The answer to the once-only question ([ShareLocationMemory.answer]).
  bool? _answer;
  bool _memoryRead = false;
  bool _asking = false;
  Timer? _askAgain;

  /// The ride it was switched off for by hand.
  String? _offFor;

  /// The ride the server ended sharing for: not started again by itself.
  String? _endedFor;

  /// The ride whose question he closed without a button.
  String? _askedFor;

  late final RideFixWatch? _watch = widget.watch?.call();
  bool get _watching => _watch?.running ?? false;

  /// The one place in the app that shares: never two rides at once.
  static RideLocationToolsState? _sharer;

  /// Every switch on the phone, the newest last: when the one that shares
  /// goes, a waiting one takes over.
  static final List<RideLocationToolsState> _all = [];

  static void _letAnotherShare(RideLocationToolsState gone) {
    for (final other in _all.reversed.toList()) {
      if (other == gone) continue;
      scheduleMicrotask(() {
        if (other.mounted) other._comeBack();
      });
    }
  }

  /// "Not active" from the server while this phone still sees the driver
  /// coming (another driver took the ride, or one side is a moment ahead):
  /// tried again. With the app away only [_refusalsAway] times in a row, so
  /// the phone's stream never outlives the ride.
  Timer? _tryAgain;
  int _refusals = 0;
  static const _refusalsAway = 3;

  @visibleForTesting
  static const tryAgainAfter = Duration(seconds: 10);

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
  Duration? get _readEvery => _away && !_watching
      ? null
      : _sharing
      ? _every
      : _away
      ? null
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
    _all.add(this);
    _away = _isAway(WidgetsBinding.instance.lifecycleState);
    _arm();
    // Killed and opened again: the choice for this ride is on the phone.
    GuestNames.instance.addListener(_onTripRead);
    unawaited(_readMemory());
  }

  Future<void> _readMemory() async {
    final id = await ShareLocationMemory.tripId();
    final off = await ShareLocationMemory.offTripId();
    final answer = await ShareLocationMemory.answer();
    final asked = await ShareLocationMemory.askedTripId();
    if (!mounted) return;
    _memoryRead = true;
    _answer ??= answer;
    _askedFor ??= asked;
    if (!_switched) {
      _wantedFor = id;
      _offFor = off;
    }
    if (_shownOn) setState(() {});
    _comeBack();
  }

  /// The trip was read back from the server: now it is known whose ride it is.
  void _onTripRead() {
    if (mounted) _comeBack();
  }

  bool get _stillComing => widget.stillComing?.call() ?? true;

  /// Whether sharing may be on for the ride on the screen, apart from what
  /// the rider chose.
  bool get _possible =>
      widget.tripId != null &&
      !_away &&
      !_zoneOff &&
      widget.settings.share &&
      widget.phase == AdjustPickupPhase.driverComing &&
      _stillComing;

  /// The question, once in this rider's life on this phone: when a driver
  /// comes to an own ride, in a zone that shares.
  Future<void> _maybeAsk() async {
    final ask = widget.ask;
    if (ask == null ||
        _asking ||
        !_memoryRead ||
        _answer != null ||
        _askedFor == widget.tripId ||
        !_possible ||
        !GuestNames.instance.ownRideKnown(widget.tripId)) {
      return;
    }
    _askAgain?.cancel();
    _asking = true;
    final id = widget.tripId;
    var result = ShareAnswer.later;
    try {
      // Never in the middle of a build (this may come from didUpdateWidget).
      await Future<void>.value();
      if (mounted && _possible) result = await ask();
    } finally {
      _asking = false;
    }
    if (result == ShareAnswer.later) {
      // Another sheet or page is open, or the driver arrived meanwhile.
      if (mounted) {
        _askAgain = Timer(askAgainAfter, () => unawaited(_maybeAsk()));
      }
      return;
    }
    if (result == ShareAnswer.closed) {
      _askedFor = id;
      if (id != null) await ShareLocationMemory.rememberAsked(id);
      return;
    }
    final answer = result == ShareAnswer.yes;
    if (mounted) setState(() => _answer = answer);
    await ShareLocationMemory.rememberAnswer(answer);
    if (!mounted) return;
    if (!answer) {
      // Switched on just before the question came: the no is the newer word.
      if (_wantedFor == widget.tripId) _switch(false);
      return;
    }
    await widget.request?.call();
    if (!mounted) return;
    _comeBack();
  }

  @visibleForTesting
  static const askAgainAfter = Duration(seconds: 2);

  static bool _isAway(AppLifecycleState? state) =>
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.detached;

  /// Starts sharing again on the ride he had it on for, when all of it still
  /// holds: this ride, the driver comes, the zone allows it, the app is in
  /// front.
  ///
  /// With the once-only yes: on every ride he did not switch it off for.
  /// [front]: the app has just come back (location may be allowed again).
  void _comeBack({bool front = false}) {
    unawaited(_maybeAsk());
    if (_sharing || _starting || !_possible) return;
    final id = widget.tripId;
    final byHand = _wantedFor == id;
    final byYes =
        _yesHolds &&
        (front || !_notAllowed) &&
        GuestNames.instance.ownRideKnown(id);
    if (!byHand && !byYes) return;
    if (_mustWait) return;
    unawaited(_setSharing(true));
  }

  /// His yes counts for the ride on the screen: not switched off for it, and
  /// the server did not end it.
  bool get _yesHolds =>
      _memoryRead &&
      (_answer ?? false) &&
      !_asking &&
      _offFor != widget.tripId &&
      _endedFor != widget.tripId;

  /// Another switch of this phone shares already: this one waits. Not when
  /// it is an older page of the same ride: the page on top takes over.
  bool get _mustWait {
    final other = _sharer;
    if (other == null || other == this) return false;
    if (!other._sharing && !other._starting) return false;
    return other.widget.tripId != widget.tripId ||
        _all.indexOf(other) > _all.indexOf(this);
  }

  /// What the switch shows. With his yes: on also while the phone still looks
  /// for its first place or the trip is still being read (nothing goes out
  /// until then).
  bool get _shownOn =>
      _sharing || (!_notAllowed && _possible && !_mustWait && _yesHolds);

  /// Sharing does not come back by itself any more.
  void _forget() {
    _switched = true;
    _tryAgain?.cancel();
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
      _offFor = null;
      _endedFor = null;
      unawaited(ShareLocationMemory.remember(id));
      unawaited(_askPhoneThenShare());
    } else {
      _switched = true;
      _wantedFor = null;
      setState(() => _offFor = id);
      unawaited(ShareLocationMemory.rememberOff(id));
      unawaited(_setSharing(false));
    }
  }

  /// A tap on the switch: the phone's own question when it is still open.
  Future<void> _askPhoneThenShare() async {
    final request = widget.request;
    if (request != null) {
      _starting = true;
      await request();
      if (!mounted) return;
      _starting = false;
      if (_wantedFor != widget.tripId) return;
    }
    await _setSharing(true);
  }

  /// Hidden or paused with a running [RideFixWatch]: sharing goes on (owner
  /// 2026-12-24), the banner's reads stop. Without one (a browser): no GPS
  /// read and no send; sharing turns off. Back in front: the banner's reads
  /// start again, and sharing if he had it on for this ride (decision 274).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = _isAway(state);
    if (away == _away && state != AppLifecycleState.resumed) return;
    _away = away;
    if (away && _sharing && !_watching) {
      unawaited(_setSharing(false));
    } else {
      _arm();
      if (!away) {
        _watch?.back();
        // Opened again: what the server refused before is tried once more.
        _endedFor = null;
        if (_zoneOff) _tryAgain?.cancel();
        _zoneOff = false;
        _refusals = 0;
        _comeBack(front: true);
      }
    }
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
      // Another ride: off, and on again only with the once-only yes.
      unawaited(
        _setSharing(false).then((_) {
          if (mounted) _comeBack();
        }),
      );
    } else {
      // The zone's settings or the ride's id came later.
      _comeBack();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GuestNames.instance.removeListener(_onTripRead);
    _timer?.cancel();
    _askAgain?.cancel();
    _tryAgain?.cancel();
    _all.remove(this);
    if (_sharer == this) _sharer = null;
    _letAnotherShare(this);
    // Ride screen closed (pickup, ride end, cancel): sharing stops.
    _watch?.stop();
    unawaited(_sender?.stop());
    super.dispose();
  }

  /// The running watch's place, else one read of the phone.
  Future<RideFix?> _place() async =>
      (_watching ? await _watch?.latest() : null) ?? await widget.fix();

  /// The ride is not coming any more (read now): sharing stops, also while
  /// nothing is drawn. True: stopped.
  bool _stoppedByRide() {
    if (!_sharing || _stillComing) return false;
    _forget();
    unawaited(_setSharing(false));
    return true;
  }

  Future<void> _read() async {
    if (_stoppedByRide()) return;
    final fix = await _place();
    if (!mounted) return;
    if (fix == null) {
      if (_watching && _sharing && !await widget.allowed()) {
        // The permission was taken away: off, and the card says why.
        if (!mounted || !_sharing) return;
        await _setSharing(true);
        return;
      }
      final vague = _sharing && (await widget.preciseOff?.call() ?? false);
      if (!mounted) return;
      _preciseOff = vague;
      // setState: a banner built on the old fix hides.
      setState(() => _lastReadFailed = true);
      return;
    }
    final was = _lastReadFailed;
    setState(() {
      _fix = fix;
      _fixAt = DateTime.now();
      _lastReadFailed = false;
      _preciseOff = false;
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

  /// The last turn-on found location not allowed: the card says so.
  bool _notAllowed = false;

  /// Sharing is on, but Precise Location is off on the phone.
  bool _preciseOff = false;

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
      // Never two rides at once: the other one stops first.
      final other = _sharer;
      _sharer = this;
      if (other != null && other != this) await other._setSharing(false);
      if (gen != _shareGen || !mounted) return;
      // The watch starts now, while the app is in front: the phone can be
      // locked before the first fix is there.
      final watch = _watch;
      if (watch != null && !watch.running && !_away) {
        final may = await widget.allowed();
        if (gen != _shareGen || !mounted) return;
        if (may && !_away) watch.start();
      }
      final first = await _place();
      if (gen != _shareGen || !mounted) return;
      // Indoors the first read can take too long: with the permission there it
      // stays on and tries again with every read; nothing is sent until then.
      final allowed = first != null || await widget.allowed();
      if (gen != _shareGen || !mounted) return;
      // The screen moved past "driver coming", the app went away, or no
      // location permission: the switch stays off.
      final gone = _away && !_watching;
      if (gone ||
          widget.phase != AdjustPickupPhase.driverComing ||
          !_stillComing ||
          !allowed) {
        _starting = false;
        _watch?.stop();
        if (!allowed && !gone) _forget();
        final old = _sender;
        _sender = null;
        await old?.stop();
        if (gen != _shareGen || !mounted) return;
        setState(() {
          _sharing = false;
          // The switch jumped back: say why (only for the permission).
          _notAllowed = !allowed && !gone;
        });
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
      if (_away && !_watching) {
        _starting = false;
        return;
      }
      setState(() {
        _notAllowed = false;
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
        // And never once the driver has picked him up, the ride is over or
        // the account is blocked, also while nothing is drawn.
        position: () async =>
            _stillComing && GuestNames.instance.ownRideKnown(id)
            ? freshPoint
            : null,
        // Read with the point (no await between): the same fix.
        accuracyMeters: () => _fix?.accuracyMeters,
        onStopped: (why) {
          if (_goesOnAfter(why)) return;
          _watch?.stop();
          if (!mounted) return;
          _forget();
          final zone = why == LiveShareStop.zoneOff;
          if (!zone) _endedFor = id;
          setState(() {
            _sharing = false;
            if (zone) _zoneOff = true;
          });
          if (zone) _askZoneAgain(_sender);
          _arm();
        },
      )..start();
      _starting = false;
    } else {
      final sender = _sender;
      _sender = null;
      _watch?.stop();
      if (_sharer == this) _sharer = null;
      // Off from now, also while the server is still told: he may be back
      // before that is done.
      _sharing = false;
      if (sender != null) _stopping = sender.stop();
      await _stopping;
      if (gen != _shareGen) return;
      _letAnotherShare(this);
    }
    if (mounted) setState(() => _sharing = on);
    _arm();
  }

  /// The zone's switch was off: the server is asked again at the normal pace
  /// while the app is in front, without a place and without the GPS. On
  /// again: sharing goes on by itself.
  void _askZoneAgain(LiveLocationSender? sender) {
    if (sender == null || !_yesHolds) return;
    _tryAgain?.cancel();
    _tryAgain = Timer(tryAgainAfter, () async {
      if (!mounted || !_zoneOff || !_stillComing) return;
      final allowed = !_away && await sender.zoneAllows();
      if (!mounted || !_zoneOff) return;
      if (!allowed) return _askZoneAgain(sender);
      setState(() => _zoneOff = false);
      _comeBack();
    });
  }

  /// The sender stopped on [why], but the driver still comes as far as this
  /// phone knows: it starts again in a moment. True: it does.
  bool _goesOnAfter(LiveShareStop why) {
    if (why != LiveShareStop.rideOver ||
        !mounted ||
        !_stillComing ||
        !_yesHolds) {
      return false;
    }
    if (_away && ++_refusals >= _refusalsAway) return false;
    final stopped = _sender;
    _tryAgain?.cancel();
    _tryAgain = Timer(tryAgainAfter, () {
      if (!mounted || !_sharing || _sender != stopped) return;
      if (_stoppedByRide()) return;
      stopped?.start();
      // Not refused again: the count starts anew.
      _tryAgain = Timer(tryAgainAfter, () => _refusals = 0);
    });
    return true;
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
            on: _shownOn,
            driverName: widget.driverName,
            notAllowed: _notAllowed && !_sharing,
            preciseOff: _preciseOff && _sharing,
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
    this.notAllowed = false,
    this.preciseOff = false,
  });

  /// On, but the phone gives only an approximate place: one line says so.
  final bool preciseOff;

  final bool on;
  final String? driverName;

  /// A turn-on found location not allowed: one line says so.
  final bool notAllowed;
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
                if (notAllowed || preciseOff)
                  Text(
                    notAllowed ? l10n.locOffTitle : l10n.locPreciseOffTitle,
                    key: Key(
                      notAllowed
                          ? 'share-location-not-allowed'
                          : 'share-location-precise-off',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: MoveraTokens.ink,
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
