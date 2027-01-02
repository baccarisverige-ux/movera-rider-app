part of 'api_ride_realtime.dart';

/// What [ApiRideRealtime] keeps of one followed trip (Rule 25 split).
class _RidePoll {
  _RidePoll(this.id);
  final String id;
  StreamController<RideRealtimeEvent>? controller;
  Timer? timer;
  bool inFlight = false;
  bool ended = false;
  int notFound = 0;

  /// Consecutive polls that failed since the last good answer.
  int failures = 0;
  DateTime? retryAt;
  DateTime? failedAt;

  /// The next read after a failed one, while the stream is up.
  Timer? readRetry;

  /// A resync was asked for on a healthy line and is not answered yet.
  bool resyncAsked = false;

  /// The trip stream (`pickupWaiting.follow`), while it is up.
  StreamSubscription<String>? stream;
  bool streamUp = false;
  bool streamOpening = false;
  int streamFailures = 0;
  Timer? streamRetry;
  Timer? watchdog;

  /// When the stream last brought a line, on the phone's clock.
  DateTime? lastLineAt;

  /// A silent stream is being opened again after the phone was locked.
  bool reopening = false;

  /// The last sequence the stream (not a poll) has delivered or caught up
  /// to: the replay cursor of the next stream open.
  int? streamCursor;

  /// The contract realtime gate for this trip.
  final RealtimeGate gate = RealtimeGate();

  /// Recent server event ids, newest last, for dedupe on replay.
  final List<String> seenEventIds = [];

  void remember(String eventId) {
    seenEventIds.add(eventId);
    if (seenEventIds.length > 64) seenEventIds.removeAt(0);
  }

  int? version;
  DateTime? updatedAt;
  RideStatus? lastStatus;
  Object? lastWireStatus;
  Object? lastPaymentStatus;
  Object? lastRatingStatus;
  double? lastLat;
  double? lastLng;
  DateTime? lastLocationAt;

  /// route-eta-2026-12-01: the TripProjection.leg version last read.
  int? legVersion;

  /// Review round 2: the newest eta.legVersion seen, and the re-reads made
  /// for it.
  int? wantLegVersion;
  int legRereads = 0;

  /// Review round 3: the next leg re-read, waiting out its backoff.
  Timer? legRetry;
  DateTime? lastEtaAt;

  /// The admin search step last passed on (it fires without a version).
  String? lastSearchStepId;

  /// v0.18.171: the trip's places last read (a change drops the lines).
  String? routeSignature;

  /// `headingCheck.freeCancel` last passed on (no version change either).
  Object? lastHeadingFree;

  /// The wait's own news last passed on (no version change either).
  String? lastWaiting;

  /// `rideCheck` last passed on, as JSON (no version change either).
  String? lastRideCheck;

  /// `longRide` last passed on, as JSON (no version change either).
  String? lastLongRide;
}

/// The trip stream went silent past its heartbeat.
class _StreamSilent implements Exception {
  const _StreamSilent();

  @override
  String toString() => 'stream silent';
}
