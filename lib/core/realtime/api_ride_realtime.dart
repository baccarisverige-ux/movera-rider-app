import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:movera_rider/core/realtime/trip_calls_on.dart';
import 'package:movera_rider/core/realtime/leg_route_hub.dart';
import 'package:movera_rider/core/realtime/live_location_frames.dart';
import 'package:movera_rider/core/realtime/quiet_cancel.dart';
import 'package:movera_rider/core/maps/quoted_route.dart';
import 'package:movera_rider/core/realtime/call_events.dart';
import 'package:movera_rider/core/realtime/sos_availability.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/core/realtime/sse_event_parser.dart';
import 'package:movera_rider/core/realtime/stream_connected_rule.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/contracts/ride_status.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/contracts/trip_projection_wire.dart';
import 'package:movera_rider/core/contracts/trip_status.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';

part 'api_ride_realtime_poll.dart';

/// Follows each active trip and shares its events across all screen owners.
/// A screen cancelling its subscription cannot disconnect another screen.
///
/// Contract v0.18.7 `pickupWaiting.follow`: on the contract wire the trip
/// is followed on its SSE stream (`GET /trips/{tripId}/events`), read once
/// (`GET /trips/{tripId}`) when the screen opens and after a resync; the
/// projection is polled only while the stream is down, every
/// [pollInterval] (10 s, never under [minPollInterval]). The ETA tick comes
/// on the stream every 30 s as a `location` event with `eta`, so there is
/// nothing to poll for. The demo / test wire (no stream) polls.
///
/// ARCH-13, event envelope: besides the ride projection a response may
/// carry `eventId` (unique per change, replayed unchanged on reconnect),
/// `serverTime` (the server clock when it answered) and the projection's
/// `etaSeconds`. Events are deduplicated by `eventId` and ordered by the
/// projection's monotonic `version`; the transport `sequence` survives a
/// re-subscribe so it never restarts at 1 for the same ride.
class ApiRideRealtime implements RideRealtime {
  ApiRideRealtime({
    required ApiClient api,
    RealtimeConnection? connection,
    this.pollInterval = defaultPollInterval,
    this.notFoundLimit = 3,
    this.legRereadBackoff = const Duration(seconds: 1),
    this.legRereadSlow = const Duration(seconds: 30),
    this.failedAfter = 3,
    this.maxRetryWait = const Duration(seconds: 8),
    this.streamRetryWait = const Duration(seconds: 5),
    this.streamSilenceLimit = defaultStreamSilenceLimit,
    DateTime Function()? clock,
    this.onProjectionVersion,
    bool? followStream,
  }) : _api = api,
       connection = connection ?? RealtimeConnection(),
       followStream = followStream ?? api.contractWire,
       _clock = clock ?? WireTime.now {
    _live.add(this);
  }

  /// Audit app-lifecycle 2026-11-20 P8: while the app is in the background
  /// the poll (it runs only while the trip stream is down, or on a wire
  /// without a stream) slows to this pace; pushes are not touched. Resume
  /// reads the trip at once and goes back to [pollInterval].
  static const backgroundPollInterval = Duration(minutes: 1);

  static final Set<ApiRideRealtime> _live = {};

  /// Told by the app lifecycle: true on hidden / paused, false on resumed.
  static void setAppInBackground(bool background) {
    _appInBackground = background;
    for (final rt in _live.toList()) {
      rt._setBackground(background);
    }
  }

  /// The last state told, so an instance made while away starts slow.
  static bool _appInBackground = false;

  bool _background = _appInBackground;

  Duration get _pollPace => _background && backgroundPollInterval > pollInterval
      ? backgroundPollInterval
      : pollInterval;

  void _setBackground(bool background) {
    if (_disposed || _background == background) return;
    _background = background;
    for (final poll in _rides.values.toList()) {
      if (!background) _reopenSilent(poll);
      if (poll.timer == null) {
        _readAgain(poll);
        continue;
      }
      _stopPolling(poll);
      _startPolling(poll);
      if (!background) unawaited(_poll(poll, force: true));
    }
  }

  /// `pickupWaiting.follow.pollSeconds` / `minPollSeconds`.
  static const defaultPollInterval = Duration(seconds: 10);
  static const minPollInterval = Duration(seconds: 5);

  /// The server sends a heartbeat comment every 15 s (openapi
  /// `streamTripEvents`); 45 s without any line is a dropped stream.
  static const defaultStreamSilenceLimit = Duration(seconds: 45);

  /// How long the stream may stay silent before it counts as dropped.
  final Duration streamSilenceLimit;

  final ApiClient _api;
  final RealtimeConnection connection;

  /// How often `GET /trips/{tripId}` is read while the stream is down (or
  /// on a wire without a stream). The app uses [defaultPollInterval]; a
  /// value under [minPollInterval] is a test seam only.
  final Duration pollInterval;

  /// Whether the trip stream is opened at all (the contract wire); the
  /// demo mock has none and polls.
  final bool followStream;

  /// How long after the stream drops it is opened again.
  final Duration streamRetryWait;

  /// R-O2: told each accepted projection's `version` (the trip's aggregate
  /// version, never the realtime `sequence`), so the rider's next command
  /// sends what this screen last saw as `expectedVersion`.
  final void Function(String tripId, int version)? onProjectionVersion;

  /// Consecutive `404`s after which polling pauses and the connection is
  /// marked failed. The client never invents a lifecycle state for it
  /// (contract v0.3.0): the ride keeps its last server status until a
  /// resync ([reconnectAndResync]) reads the trip again.
  final int notFoundLimit;

  /// Review round 3: the first leg re-read retry waits this long, then
  /// doubles (1 s, 2 s, 4 s).
  final Duration legRereadBackoff;

  /// Fable round 4: after the three quick retries, a wanted leg version is
  /// read again this often (never abandoned).
  final Duration legRereadSlow;

  /// Consecutive failed polls (no answer, a timeout, a 5xx) before the
  /// connection is shown as failed. Until then it is "reconnecting": one
  /// slow or refused answer from a small server is not a lost ride, and
  /// the trip itself lives on the server whatever this poll sees.
  final int failedAfter;

  /// The longest pause between polls after failures. The connection's
  /// backoff doubles up to 16 s; waiting that long after the server is
  /// back left the banner up and the trip stale for most of that time.
  final Duration maxRetryWait;
  final DateTime Function() _clock;
  final Map<String, _RidePoll> _rides = {};

  /// Per-ride transport sequence, kept across subscriptions (ARCH-13).
  final Map<String, int> _sequences = {};

  /// rider-u23: the lifecycle status and driver each ride was last shown
  /// with, kept across subscriptions like [_sequences]. Every handover
  /// (Finding to Waiting, a feed retry) starts a new poll, so a drop judged
  /// by the poll's own last status was missed when the new poll's first
  /// read already said `searching`.
  final Map<String, ({RideStatus status, String? driverId})> _shown = {};

  /// The newest position of each ride: the server's time and the time it got
  /// on this phone. The same position read again keeps its phone time (see
  /// [_fixOnDevice]); kept across subscriptions like [_shown].
  final Map<String, ({DateTime server, DateTime device})> _fixes = {};
  bool _disposed = false;

  /// Whether this transport speaks the contract wire (`/trips/{tripId}`,
  /// the trip stream, `PATCH` pickup moves).
  bool get contractWire => _api.contractWire;

  /// Contract v0.5.4: on the live wire the rider's "I'm on the way" is
  /// `POST /trips/{tripId}/on-the-way`; the mock transport has no signals.
  @override
  bool get supportsRiderSignals => _api.contractWire;

  /// Contract v0.18.13 `TripProjection.headingCheck.freeCancel`, read now
  /// with one `GET /trips/{tripId}` (the cancel sheet asks once as it
  /// opens; nothing is polled). The server changes the check on its ETA
  /// tick without a new version or a projection event (the stream only
  /// carries the tick's `location`), and a re-read of the trip is a
  /// duplicate for the event gate, so the followed trip never shows it.
  /// Null when the trip does not say or cannot be read.
  Future<bool?> readHeadingFreeCancel(
    String rideId, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (_disposed || !_api.contractWire) return null;
    try {
      final json = await _api
          .get(_api.tripPath(rideId.trim()))
          .timeout(timeout);
      final check = tripProjectionOf(json)?['headingCheck'];
      final free = check is Map ? check['freeCancel'] : null;
      return free is bool ? free : null;
    } catch (_) {
      return null;
    }
  }

  /// Whether the trip stream of [rideId] is up right now (test seam).
  bool isStreamUp(String rideId) => _rides[rideId.trim()]?.streamUp ?? false;

  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) {
    final id = rideId.trim();
    if (_disposed || id.isEmpty || id == 'ride') {
      throw StateError('A server rideId is required for realtime updates.');
    }
    final poll = _rides.putIfAbsent(id, () => _RidePoll(id));
    poll.controller ??= StreamController<RideRealtimeEvent>.broadcast(
      onListen: () {
        if (poll.timer != null || poll.streamUp) return;
        connection.state = RealtimeState.connecting;
        // The screen's first read, then the stream; the poll timer only
        // runs while the stream is down.
        unawaited(_poll(poll));
        if (followStream) {
          unawaited(_openStream(poll));
        } else {
          _startPolling(poll);
        }
      },
      onCancel: () {
        _stopFollowing(poll);
        if (identical(_rides[id], poll)) _rides.remove(id);
        final controller = poll.controller;
        if (controller != null) unawaited(controller.close());
        if (_rides.isEmpty) connection.markDisconnected();
      },
    );
    return poll.controller!.stream;
  }

  void _startPolling(_RidePoll poll) {
    poll.timer ??= Timer.periodic(_pollPace, (_) => unawaited(_poll(poll)));
  }

  void _stopPolling(_RidePoll poll) {
    poll.timer?.cancel();
    poll.timer = null;
  }

  void _stopFollowing(_RidePoll poll) {
    _stopPolling(poll);
    poll.streamRetry?.cancel();
    poll.streamRetry = null;
    poll.watchdog?.cancel();
    poll.watchdog = null;
    poll.legRetry?.cancel();
    poll.legRetry = null;
    poll.readRetry?.cancel();
    poll.readRetry = null;
    final stream = poll.stream;
    poll.stream = null;
    poll.streamUp = false;
    if (stream != null) unawaited(stream.cancelQuietly());
  }

  /// Opens `GET /trips/{tripId}/events` after the last sequence this
  /// transport accepted. While it is up the poll timer is off; when it
  /// ends or fails the poll takes over at [pollInterval] and the stream is
  /// tried again after [streamRetryWait].
  Future<void> _openStream(_RidePoll poll) async {
    if (_disposed || !identical(_rides[poll.id], poll) || poll.ended) return;
    if (poll.streamUp || poll.streamOpening) return;
    poll.streamOpening = true;
    try {
      // Rider REMINDERS row 29: a reconnect replays after what the stream
      // itself had seen, never after a sequence only a poll moved past —
      // call_* events have no projection, so a poll would skip them and a
      // call_ringing (its push opened the trip) would never come.
      final after = poll.streamCursor ?? poll.gate.lastSequence;
      poll.streamCursor = after;
      final path = _api.tripPath(poll.id, 'events');
      // v0.18.144 (contract.json#liveLocation.relay): ?live=true also
      // carries the driver's live point (`event: live_location`, no id).
      final lines = await _api.openEventStream(
        after > 0 ? '$path?live=true&after=$after' : '$path?live=true',
        lastEventId: after > 0 ? '$after' : null,
      );
      if (_disposed ||
          !identical(_rides[poll.id], poll) ||
          !(poll.controller?.hasListener ?? false)) {
        // Disposed or unsubscribed while the stream was opening: close it.
        unawaited(lines.listen((_) {}).cancelQuietly());
        return;
      }
      poll.streamUp = true;
      _stopPolling(poll);
      _readAgain(poll);
      final parser = SseEventParser();
      final openedAt = _clock();
      _armWatchdog(poll);
      poll.stream = lines.listen(
        (line) {
          _armWatchdog(poll);
          final event = parser.add(line);
          if (event != null) {
            // A stream that delivered an event is healthy again.
            poll.streamFailures = 0;
            // A live point is not a trip event (no sequence): it goes to
            // the ride screen only and is never kept.
            if (!LiveLocationHub.offer(event)) _onStreamEvent(poll, event);
          } else if (poll.streamFailures > 0 &&
              _clock().difference(openedAt) >= streamConnectedAfter) {
            poll.streamFailures = 0;
          }
        },
        onDone: () => _streamDown(poll, null),
        onError: (Object error) => _streamDown(poll, error),
        cancelOnError: true,
      );
    } catch (error) {
      _streamDown(poll, error);
    } finally {
      poll.streamOpening = false;
    }
  }

  /// Rider job J12 (§4 replay, §62 `inAppCalls`): a first open replays
  /// the whole trip, old rings included. A ring older (server clock:
  /// serverTime − occurredAt) than the longest ring the contract allows
  /// ([maxRing], ringSeconds ≤ 120) was already answered, ended or missed,
  /// so it must not open the incoming-call sheet.
  static const maxRing = Duration(seconds: 120);

  bool _staleRing(Map<String, Object?> event) {
    final at = _date(event['occurredAt']);
    final server = _date(event['serverTime']);
    if (at == null || server == null) return false;
    return server.difference(at) > maxRing;
  }

  /// Restarts the silence timer: no line (event or heartbeat) within
  /// [streamSilenceLimit] means the stream dropped without closing.
  /// Back in front: the phone's clock went on while the watchdog's timer
  /// stood still. A stream without a line for [streamSilenceLimit] is dead
  /// and opened again at once; the read that follows says whether anything
  /// was lost.
  void _reopenSilent(_RidePoll poll) {
    final last = poll.lastLineAt;
    if (!poll.streamUp ||
        last == null ||
        _clock().difference(last) < streamSilenceLimit) {
      return;
    }
    final stream = poll.stream;
    poll.stream = null;
    if (stream != null) unawaited(stream.cancelQuietly());
    _streamDown(poll, const _StreamSilent());
    if (!(poll.controller?.hasListener ?? false)) return;
    poll.streamRetry?.cancel();
    poll.streamRetry = null;
    poll.reopening = true;
    unawaited(_openStream(poll).whenComplete(() => poll.reopening = false));
  }

  void _armWatchdog(_RidePoll poll) {
    poll.lastLineAt = _clock();
    poll.watchdog?.cancel();
    poll.watchdog = Timer(streamSilenceLimit, () {
      poll.watchdog = null;
      if (!poll.streamUp) return;
      final stream = poll.stream;
      poll.stream = null;
      if (stream != null) unawaited(stream.cancelQuietly());
      _streamDown(poll, const _StreamSilent());
    });
  }

  void _streamDown(_RidePoll poll, Object? error) {
    if (poll.streamUp) {
      // Everything the gate holds now came while the stream was up.
      final gateLast = poll.gate.lastSequence;
      if (gateLast > (poll.streamCursor ?? 0)) poll.streamCursor = gateLast;
    }
    poll.watchdog?.cancel();
    poll.watchdog = null;
    poll.stream = null;
    poll.streamUp = false;
    if (_disposed || !identical(_rides[poll.id], poll)) return;
    poll.streamFailures += 1;
    AppLog.info(
      'realtime.stream_down',
      extra: {
        'rideId': poll.id,
        'error': error?.toString() ?? 'ended',
        'failures': poll.streamFailures,
      },
    );
    if (poll.ended) return;
    if (error is ApiError && error.statusCode == 404) {
      poll.notFound += 1;
      if (poll.notFound >= notFoundLimit) {
        _endNotFound(poll);
        return;
      }
    }
    // `pickupWaiting.follow`: poll only while the stream is down. The
    // stream is tried again after [streamRetryWait], doubling on each
    // failure in a row up to a minute: a server that is down is not
    // hammered on two paths at once.
    if (poll.controller?.hasListener ?? false) {
      _startPolling(poll);
      poll.streamRetry?.cancel();
      final factor = 1 << (poll.streamFailures.clamp(1, 6) - 1);
      var wait = streamRetryWait * factor;
      if (wait > const Duration(minutes: 1)) wait = const Duration(minutes: 1);
      // R3 (`realtime.connectedRule`): a 429 / 503 Retry-After is
      // honoured, never sooner (at most 60 s).
      final asked = streamRetryAfter(error);
      if (asked != null && asked > wait) wait = asked;
      poll.streamRetry = Timer(wait, () {
        poll.streamRetry = null;
        unawaited(_openStream(poll));
      });
    }
  }

  /// One `RealtimeEvent` from the stream: a kind with a projection goes
  /// through the same path as a polled projection (gate, ordering, the
  /// rider's view of the change); a `location` event carries the driver's
  /// fix and the server ETA without a version change and never replaces
  /// the cached projection.
  void _onStreamEvent(_RidePoll poll, Map<String, Object?> event) {
    if (_disposed || !identical(_rides[poll.id], poll)) return;
    final seen = _version(event['sequence']);
    final cursor = poll.streamCursor ?? 0;
    if (seen != null && seen > cursor) poll.streamCursor = seen;
    // v0.18.38 §62 (fix job 8): an in-app call event goes to the calls hub;
    // it never changes the trip.
    final wire = event['kind'];
    if (wire is String && wire.startsWith('call_')) {
      final payload = event[wire == 'call_signal' ? 'signal' : 'call'];
      // R09 N1: a call event takes a trip sequence on the server, so the
      // gate learns it (same gap rule as a message); otherwise the next
      // location event looks like a gap and forces a trip read. The call
      // itself is passed on as before, whatever the gate says.
      final sequence = _version(event['sequence']);
      if (sequence != null && sequence >= 1) {
        final eventId = _eventId(event['eventId']) ?? '${poll.id}:$sequence';
        final disposition = poll.gate.admit(
          eventId: eventId,
          tripId: poll.id,
          sequence: sequence,
          kind: RealtimeKindWire.parse(wire) ?? RealtimeKind.callSignal,
        );
        if (disposition.passes) {
          if (disposition == RealtimeDisposition.acceptedWithGap) {
            unawaited(_poll(poll, force: true));
          }
          poll.remember(eventId);
        }
      }
      if (wire == 'call_ringing' && _staleRing(event)) return;
      if (payload is Map) {
        RideCallEvents.sink?.call(
          poll.id,
          wire,
          Map<String, dynamic>.from(payload),
        );
      }
      return;
    }
    // v0.18.56 §78 `chat.stream`: a chat message goes to the trip chat (the
    // badge and the open chat); it never changes the trip.
    if (wire == 'message') {
      // The gate admits message sequences too (same seen / gap rules), so
      // a replayed message is dropped and a gap still resyncs the trip.
      final sequence = _version(event['sequence']);
      if (sequence != null && sequence >= 1) {
        final eventId = _eventId(event['eventId']) ?? '${poll.id}:$sequence';
        final disposition = poll.gate.admit(
          eventId: eventId,
          tripId: poll.id,
          sequence: sequence,
          kind: RealtimeKind.message,
        );
        if (!disposition.passes) return;
        if (disposition == RealtimeDisposition.acceptedWithGap) {
          unawaited(_poll(poll, force: true));
        }
        poll.remember(eventId);
      }
      final message = event['message'];
      if (message is Map) {
        RideMessageEvents.sink?.call(
          poll.id,
          Map<String, dynamic>.from(message),
        );
      }
      if (event['projection'] is! Map) return;
    }
    final projection = event['projection'];
    if (projection is Map) {
      _applyProjection(poll, {
        'ride': Map<String, dynamic>.from(projection),
        'eventId': event['eventId'],
        'sequence': event['sequence'],
        'version': event['version'],
        'kind': event['kind'],
        'serverTime': event['serverTime'],
        'occurredAt': event['occurredAt'],
      });
      return;
    }
    final kind = RealtimeKindWire.parse(event['kind']);
    if (kind != RealtimeKind.location) return;
    final status = poll.lastStatus;
    // No projection seen yet: the fix has no trip state to ride on; the
    // next projection carries the driver's position anyway.
    if (status == null) return;
    final sequence = _version(event['sequence']);
    if (sequence == null || sequence < 1) return;
    final eventId = _eventId(event['eventId']) ?? '${poll.id}:$sequence';
    final disposition = poll.gate.admit(
      eventId: eventId,
      tripId: poll.id,
      sequence: sequence,
      kind: RealtimeKind.location,
    );
    if (!disposition.passes) return;
    if (disposition == RealtimeDisposition.acceptedWithGap) {
      // A gap on the stream: the next read brings the whole projection.
      AppLog.info(
        'realtime.gap',
        extra: {'rideId': poll.id, 'sequence': sequence},
      );
      unawaited(_poll(poll, force: true));
    }
    final fix = event['location'];
    final lat = fix is Map && fix['lat'] is num
        ? (fix['lat'] as num).toDouble()
        : null;
    final lng = fix is Map && fix['lng'] is num
        ? (fix['lng'] as num).toDouble()
        : null;
    final measuredAt = fix is Map ? _date(fix['measuredAt']) : null;
    final serverTime = _date(event['serverTime']);
    final locationAt = measuredAt ?? _date(event['occurredAt']) ?? serverTime;
    final eta = event['eta'];
    final etaSeconds =
        _seconds(event['etaSeconds']) ??
        (eta is Map ? _seconds(eta['etaSeconds']) : null);
    // v0.18.171 (contract.json#googleRoadLines.riderEvent): the leg's
    // stored road line rides on the tick where it changed.
    // route-eta-2026-12-01 (single source): every location event carries
    // eta.legVersion; a version the app has not read re-reads the trip
    // (its TripProjection.leg), so no "sent once" line is ever missed.
    if (eta is Map && eta['legVersion'] is num) {
      final legVersion = (eta['legVersion'] as num).toInt();
      if (legVersion > 0 &&
          legVersion != poll.legVersion &&
          !status.isSearching &&
          status != RideStatus.driverWaiting &&
          !status.tripStatus.isTerminal) {
        // Review round 2: the version counts as read only when a re-read
        // brought it (TripProjection.leg); a read already on its way is
        // followed by another one.
        // Review round 3: only a NEW version starts a re-read; the same
        // version on every event never re-triggers (no GET storm).
        if (poll.wantLegVersion != legVersion) {
          poll.legRereads = 0;
          poll.legRetry?.cancel();
          poll.legRetry = null;
          poll.wantLegVersion = legVersion;
          unawaited(_poll(poll, force: true, legReread: true));
        }
      }
    }
    if (eta is Map) {
      final leg = LegRoute.tryParse(eta['legRoute']);
      if (leg != null && !status.isSearching && !status.tripStatus.isTerminal) {
        LegRouteHub.offerLeg(poll.id, leg);
      }
    }
    if (lat != null && lng != null) {
      poll.lastLat = lat;
      poll.lastLng = lng;
      poll.lastLocationAt = locationAt;
    }
    if (eventId.isNotEmpty) poll.remember(eventId);
    poll.controller?.add(
      RideRealtimeEvent(
        rideId: poll.id,
        status: status,
        sequence: sequence,
        kind: RealtimeKind.location,
        eventId: eventId,
        version: poll.version,
        serverTime: serverTime,
        latitude: lat,
        longitude: lng,
        etaSeconds: etaSeconds,
        locationAt: lat == null || lng == null
            ? _onDeviceClock(locationAt, serverNow: serverTime)
            : _fixOnDevice(poll.id, locationAt, serverTime),
        payload: {
          if (locationAt != null)
            'serverLocationAt': WireTime.format(locationAt),
          if (poll.lastWireStatus is String) 'tripStatus': poll.lastWireStatus,
          if (eta is Map) etaKey: _etaWithoutLine(eta),
        },
      ),
    );
    connection.markConnected();
  }

  /// The ETA as the screens get it: the road line goes to [LegRouteHub]
  /// only, so it can never land in a saved ride.
  static Map<String, Object?> _etaWithoutLine(Map eta) =>
      Map<String, Object?>.from(eta)..remove('legRoute');

  /// The trip's places (pickup, stops, drop-off) as one string; null when
  /// the read carries none of them.
  static String? _routeSignature(Map ride) {
    String place(Object? p) => p is Map ? '${p['lat']},${p['lng']}' : '';
    final stops = ride['stops'];
    final parts = [
      place(ride['pickup']),
      if (stops is List) ...stops.map(place),
      place(ride['dropoff']),
    ];
    return parts.every((p) => p.isEmpty) ? null : parts.join('|');
  }

  /// TripProjection.routePolyline (the on-trip fallback line).
  static void _offerTripLine(String tripId, Object? encoded) {
    if (encoded is! String || encoded.isEmpty) return;
    final points = decodeGooglePolyline(encoded);
    if (points != null) LegRouteHub.offerTripLine(tripId, points);
  }

  /// Whether a read's legRoute belongs to the trip as shown: the same
  /// driver (a new driver's line waits for the drop above), not searching,
  /// not ended.
  bool _legStillHolds(String tripId, RideStatus status, Map ride) {
    if (status.isSearching || status.tripStatus.isTerminal) return false;
    final shownDriver = _shown[tripId]?.driverId;
    final rawDriver = ride['driver'];
    final driverId = rawDriver is Map
        ? (rawDriver['driverId'] ?? rawDriver['id'])
        : null;
    return shownDriver == null || driverId == null || driverId == shownDriver;
  }

  Future<void> _poll(
    _RidePoll poll, {
    bool force = false,
    bool legReread = false,
    bool again = false,
  }) async {
    if (_disposed || !_rides.containsKey(poll.id) || poll.inFlight) return;
    if (poll.ended) return;
    // ARCH-13: after a failure, wait out the connection's backoff instead
    // of hammering the server every tick. A resync asks right away.
    final retryAt = poll.retryAt;
    if (!force && retryAt != null && _clock().isBefore(retryAt)) return;
    poll.inFlight = true;
    try {
      final json = await _api.get(_api.tripPath(poll.id));
      if (_disposed || !identical(_rides[poll.id], poll)) return;
      poll.retryAt = null;
      poll.notFound = 0;
      poll.failures = 0;
      _applyProjection(poll, json, fromRead: true);
      if (poll.resyncAsked) {
        poll.resyncAsked = false;
        connection.noteResynced();
      }
    } catch (error) {
      if (!_disposed && identical(_rides[poll.id], poll) && legReread) {
        // Fable round 4: a failed leg re-read is retried on its own clock
        // (below); it never flashes the connection banner, never counts as
        // a poll failure and never ends the ride.
        AppLog.warning(
          'realtime.leg_reread_failed',
          extra: {'rideId': poll.id, 'error': error.toString()},
        );
      } else if (!_disposed && identical(_rides[poll.id], poll)) {
        poll.failures += 1;
        poll.failedAt = _clock();
        // The connection goes down and comes back: that is said by itself.
        poll.resyncAsked = false;
        AppLog.warning(
          'realtime.poll_failed',
          extra: {
            'rideId': poll.id,
            'error': error.toString(),
            'failures': poll.failures,
          },
        );
        // Review round 3: only the regular poll counts toward notFoundLimit.
        // So does a resync; a read made again beside the stream does not.
        if (!again && error is ApiError && error.statusCode == 404) {
          poll.notFound += 1;
          if (poll.notFound >= notFoundLimit) {
            _endNotFound(poll);
            return;
          }
        }
        // The first misses are a blip to ride out (the banner says
        // "Reconnecting"); only a run of them is a problem to show. The
        // poll goes on either way: a network error never ends the search
        // on this side.
        if (poll.failures >= failedAfter) {
          connection.markFailed();
        } else {
          connection.markReconnecting();
        }
        final backoff = connection.nextBackoff();
        poll.retryAt = _clock().add(
          backoff > maxRetryWait ? maxRetryWait : backoff,
        );
      }
    } finally {
      poll.inFlight = false;
      _readAgain(poll);
      // Review round 2: a newer leg version than this read brought is read
      // again (at most 3 times per version), never dropped while in flight.
      // Fable round 5: a read that brought the wanted version or a newer
      // one satisfies it; searching / ended clears it (no endless retry).
      final have = poll.legVersion;
      if (poll.wantLegVersion != null &&
          ((have != null && have >= poll.wantLegVersion!) ||
              poll.ended ||
              poll.lastStatus?.isSearching == true ||
              poll.lastStatus == RideStatus.driverWaiting ||
              poll.lastStatus?.tripStatus.isTerminal == true)) {
        poll.wantLegVersion = null;
        poll.legRetry?.cancel();
        poll.legRetry = null;
      }
      final want = poll.wantLegVersion;
      if (want != null &&
          want != poll.legVersion &&
          !poll.ended &&
          !_disposed &&
          identical(_rides[poll.id], poll)) {
        // Review round 3: with backoff (1 s, 2 s, 4 s), never back to back.
        // Fable round 4: after those, the version is never abandoned: a
        // slower retry (every [legRereadSlow]) until a read brings it.
        poll.legRereads += 1;
        poll.legRetry?.cancel();
        poll.legRetry = Timer(
          poll.legRereads <= 3
              ? legRereadBackoff * (1 << (poll.legRereads - 1))
              : legRereadSlow,
          () {
            poll.legRetry = null;
            if (_disposed || !identical(_rides[poll.id], poll)) return;
            unawaited(_poll(poll, force: true, legReread: true));
          },
        );
      }
    }
  }

  /// A read that failed is read again at the connection's own pace until one
  /// is answered, also while the stream is up: the poll timer is off then, so
  /// "Reconnecting" stood until the trip's next event.
  void _readAgain(_RidePoll poll) {
    poll.readRetry?.cancel();
    poll.readRetry = null;
    var at = poll.retryAt;
    final failedAt = poll.failedAt;
    if (at == null ||
        failedAt == null ||
        poll.failures == 0 ||
        !poll.streamUp ||
        poll.ended) {
      return;
    }
    // `pickupWaiting.follow.minPollSeconds`: never sooner than that.
    final soonest = failedAt.add(minPollInterval);
    if (at.isBefore(soonest)) at = soonest;
    var wait = at.difference(_clock());
    if (wait.isNegative) wait = Duration.zero;
    if (_background && wait < backgroundPollInterval) {
      wait = backgroundPollInterval;
    }
    poll.readRetry = Timer(wait, () {
      poll.readRetry = null;
      if (!poll.streamUp) return;
      unawaited(_poll(poll, force: true, again: true));
    });
  }

  /// A trip projection, read by the poll or carried by a stream event:
  /// the gate, the ordering by version, and the rider's view of the change
  /// (a driver drop, an admin reassign) decide what the screens get.
  void _applyProjection(
    _RidePoll poll,
    Map<String, dynamic> json, {
    bool fromRead = false,
  }) {
    // Contract v0.3 §1: a success response is the bare TripProjection.
    // The pre-v0.3 `{code, ride}` envelope is still read during the
    // migration; only that envelope carries event fields beside `ride`.
    final projection = tripProjectionOf(json);
    if (projection == null) {
      throw const FormatException('Missing ride projection');
    }
    final ride = projection;
    // 0.18.252 inAppCalls.callsOn: read before the gate, as a same-version
    // re-read may carry it (memory only).
    TripCallsOn.observe(ride);
    final enveloped = json['ride'] is Map;
    var status = RideStatusWire.fromProjection(ride);
    if (status == null) {
      AppLog.warning(
        'realtime.unknown_status',
        extra: {'rideId': poll.id, 'status': '${ride['status']}'},
      );
      // Keep the last valid state and retry. An unknown backend status is
      // never evidence that a matched ride resumed searching.
      connection.markFailed();
      return;
    }
    // Fable round 5: searching or ended: no leg is wanted any more.
    // Fable round 6: nor once the driver has ARRIVED (waiting at the
    // pickup): the pickup leg is done and no retry may run on.
    if (status.isSearching ||
        status.tripStatus.isTerminal ||
        status == RideStatus.driverWaiting) {
      poll.wantLegVersion = null;
      poll.legRetry?.cancel();
      poll.legRetry = null;
    }
    final envelope = enveloped ? json : const <String, dynamic>{};
    final eventId = _eventId(envelope['eventId'] ?? ride['eventId']);
    if (eventId != null && poll.seenEventIds.contains(eventId)) {
      // The same server change again (a replay after reconnect).
      connection.markConnected();
      return;
    }
    final version = _version(ride['version'] ?? envelope['version']);
    final updatedAt = _date(ride['updatedAt'] ?? envelope['updatedAt']);
    // Contract v0.3.0 §4: the server's own `sequence` orders events and
    // the shared gate decides (dedupe by eventId, `sequence <= last` is a
    // duplicate, after a terminal status only payment/rating/message).
    // A projection's `sequence` is its resync cursor (minimum 0): 0 means
    // no realtime event yet, so it is ordered by `version` alone.
    final rawSequence = _version(envelope['sequence'] ?? ride['sequence']);
    final serverSequence = rawSequence != null && rawSequence > 0
        ? rawSequence
        : null;
    // A projection's own `kind` is the TripKind (live/scheduled), never an
    // event kind. Without an explicit event kind the change is read from
    // the projection: same lifecycle status, only payment or rating moved.
    final explicitKind = RealtimeKindWire.parse(
      envelope['kind'] ?? ride['eventKind'],
    );
    final kind = explicitKind ?? _projectionKind(poll, ride);
    // v0.18.170 / v0.18.171 (contract.json#googleRoadLines.rider): the
    // trip's road lines are read from EVERY trip read, before the gate and
    // the version checks: the first read after accept has no legRoute and a
    // same-version re-read (a reconnect) is dropped below, yet it may be the
    // one that carries the line. In memory only (LegRouteHub).
    // route-eta-2026-12-01 (single source): TripProjection.leg is THE leg
    // line (same for driver and admin); legRoute stays the older field.
    final legObject = ride['leg'];
    final readLeg =
        LegRoute.tryParse(legObject) ?? LegRoute.tryParse(ride['legRoute']);
    if (legObject is Map && legObject['version'] is num) {
      poll.legVersion = (legObject['version'] as num).toInt();
    }
    // Review round 3: a read that says "no usable leg" (leg null, version 0,
    // or a 2-point line the parser refuses) drops the old leg: an old line is
    // never kept as if it were this one.
    // Fable round 4: the server OMITS `leg` when there is none, so an
    // absent key (and no older legRoute) drops it too.
    // Fable round 5: only a TRIP READ (GET /trips/{id}) says "no leg" by
    // leaving the key out; a stream event's projection never carries leg
    // (server commands.ts), so there only an explicit null / version 0 does.
    final legGone =
        (fromRead || ride.containsKey('leg')) &&
        (readLeg == null || (legObject is Map && legObject['version'] == 0));
    final readVersion = _version(ride['version'] ?? envelope['version']);
    final older =
        poll.version != null &&
        readVersion != null &&
        readVersion < poll.version!;
    if (!older) {
      // A route change: the old route's lines go first, then this read's
      // own (new) lines are offered.
      final route = _routeSignature(ride);
      if (route != null) {
        if (poll.routeSignature != null && poll.routeSignature != route) {
          LegRouteHub.dropTrip(poll.id);
        }
        poll.routeSignature = route;
      }
      _offerTripLine(poll.id, ride['routePolyline']);
      LegRouteHub.offerTripSeconds(poll.id, ride['tripSeconds']);
      if (legGone) {
        LegRouteHub.dropLeg(poll.id);
      } else if (readLeg != null && _legStillHolds(poll.id, status, ride)) {
        LegRouteHub.offerLeg(poll.id, readLeg);
      }
    }
    if (serverSequence != null) {
      final disposition = poll.gate.admit(
        eventId: eventId ?? '${poll.id}:$serverSequence',
        tripId: tripIdOf(ride) ?? poll.id,
        sequence: serverSequence,
        kind: kind,
        isTerminalStatus:
            status.tripStatus.isTerminal &&
            status != RideStatus.cancelledByDriver,
      );
      if (!disposition.passes) {
        connection.markConnected();
        return;
      }
      if (disposition == RealtimeDisposition.acceptedWithGap) {
        // A whole projection is the resync; the missing events are not
        // replayed one by one.
        AppLog.info(
          'realtime.gap',
          extra: {'rideId': poll.id, 'sequence': serverSequence},
        );
      }
    }
    if (version == null && updatedAt == null) {
      throw const FormatException('Ride projection needs version or updatedAt');
    }
    if (poll.version != null && version != null && version < poll.version!) {
      connection.markConnected();
      return;
    }
    // The aggregate version wins over a clock that moves backwards. Within
    // the same version, updatedAt can still order location projections.
    if ((poll.version == null || version == null || version == poll.version) &&
        poll.updatedAt != null &&
        updatedAt != null &&
        updatedAt.isBefore(poll.updatedAt!)) {
      connection.markConnected();
      return;
    }
    if (poll.version != null && version == null) {
      // Do not replace a versioned projection with an unversioned response.
      connection.markConnected();
      return;
    }
    final rawDriver = ride['driver'];
    final driver = rawDriver is Map
        ? MatchedDriver.fromJson(Map<String, dynamic>.from(rawDriver))
        : null;
    final shown = _shown[poll.id];
    final wasMatched = shown?.status.isMatched ?? false;
    // Contract v0.3.0: a driver drop before boarding (or an admin
    // reassign) puts the trip back to `searching`. The rider keeps the
    // trip; Waiting shows the reassignment notice for it.
    final reassigned = status.isSearching && wasMatched;
    // rider-u23: the polls can also skip the `searching` step (a
    // backgrounded app, a failed poll): a different driver on a matched
    // trip is that drop too. The event keeps the new driver's status.
    final swapped =
        !reassigned &&
        wasMatched &&
        status.isMatched &&
        driver != null &&
        shown?.driverId != null &&
        driver.id != shown!.driverId;
    // Q13 / X19: an admin reassign is not a driver cancel. The rider
    // keeps the same redispatch path but is never told "driver
    // cancelled": they see searching, then the next driver assigned.
    final byAdmin =
        (reassigned || swapped) && _reassignedByAdmin(ride, explicitKind);
    final dropped = (reassigned || swapped) && !byAdmin;
    final unsure = dropped && !_cancelledByDriver(ride, explicitKind);
    if (reassigned) status = RideStatus.cancelledByDriver;
    // A driver change, back to searching or a terminal status: the leg's
    // line is no longer this trip's. A new driver's own line comes after.
    if (reassigned ||
        swapped ||
        status.isSearching ||
        status.tripStatus.isTerminal) {
      LegRouteHub.dropLeg(poll.id);
      if (readLeg != null && !status.isSearching && swapped) {
        LegRouteHub.offerLeg(poll.id, readLeg);
      }
    }
    final location = _location(ride);
    final eta = ride['eta'];
    final etaAt = eta is Map ? _date(eta['at']) : null;
    final step = ride['searchStep'];
    final stepId = step is Map && step['id'] is String
        ? step['id'] as String
        : null;
    final heading = ride['headingCheck'];
    final headingFree = heading is Map ? heading['freeCancel'] : null;
    final waiting = _waitingContent(ride);
    final rideCheck = jsonEncode(ride['rideCheck']);
    final longRide = jsonEncode(ride[longRideKey]);
    if (poll.version == version &&
        // v0.5.1: a search step fires without a version change.
        poll.lastSearchStepId == stepId &&
        poll.lastHeadingFree == headingFree &&
        poll.updatedAt == updatedAt &&
        poll.lastStatus == status &&
        poll.lastLat == location.lat &&
        poll.lastLng == location.lng &&
        // rider-u24: a stationary driver still sends fresh fixes; a newer
        // fix time with the same coordinates is news, not a repeat.
        poll.lastLocationAt == location.at &&
        // v0.18.7: the ETA tick changes `eta.at` without a version change.
        poll.lastEtaAt == etaAt &&
        // The wait paused, went on or sent an alert: no new version either.
        poll.lastWaiting == waiting &&
        // v0.18.233: the server asks "Is everything OK?" (and stores the
        // answers) without a new version or updatedAt.
        poll.lastRideCheck == rideCheck &&
        // v0.18.236: the longer-ride question and its answer, the same.
        poll.lastLongRide == longRide) {
      connection.markConnected();
      return;
    }
    poll.version = version ?? poll.version;
    if (version != null) onProjectionVersion?.call(poll.id, version);
    poll.updatedAt = updatedAt ?? poll.updatedAt;
    poll.lastStatus = status;
    poll.lastWireStatus = ride['status'];
    poll.lastPaymentStatus = ride['paymentStatus'];
    poll.lastRatingStatus = ride['ratingStatus'];
    poll.lastLat = location.lat;
    poll.lastLng = location.lng;
    poll.lastLocationAt = location.at;
    poll.lastEtaAt = etaAt;
    poll.lastSearchStepId = stepId;
    poll.lastHeadingFree = headingFree;
    poll.lastWaiting = waiting;
    poll.lastRideCheck = rideCheck;
    poll.lastLongRide = longRide;
    _shown[poll.id] = (
      status: status,
      // A matched projection without a driver keeps the one shown.
      driverId: driver?.id ?? (status.isMatched ? shown?.driverId : null),
    );
    if (eventId != null) poll.remember(eventId);
    // The server's sequence (0 = no realtime event yet), else its
    // version. Only a legacy server that sends neither gets a local
    // counter (compatibility, one release).
    final sequence = rawSequence ?? version ?? _nextSequence(poll.id);
    final serverLocationAt = location.at;
    final said = _date(envelope['serverTime'] ?? ride['serverTime']);
    final serverNow = said ?? updatedAt;
    // How old the car's place is: a plain read names no time of its own, and
    // `updatedAt` stands still while the car's place grows old. The server's
    // clock then ([ServerClock], the Date header of the answer), never
    // behind `updatedAt`. rider-r4-9: an answer without one leaves
    // `updatedAt`, never the phone's clock alone.
    var placeNow = serverNow;
    if (fromRead && said == null && ServerClock.known) {
      final clock = _clock().add(ServerClock.offset);
      if (placeNow == null || clock.isAfter(placeNow)) placeNow = clock;
    }
    if (kind == RealtimeKind.paymentUpdated) RidePaymentEvents.notify(poll.id);
    poll.controller?.add(
      RideRealtimeEvent(
        rideId: poll.id,
        status: status,
        sequence: sequence,
        kind: dropped ? RealtimeKind.driverCancelled : kind,
        eventId: eventId,
        version: version,
        serverTime: serverNow,
        driver: driver,
        latitude: location.lat,
        longitude: location.lng,
        etaSeconds:
            _seconds(ride['etaSeconds']) ??
            (eta is Map ? _seconds(eta['etaSeconds']) : null),
        locationAt: _fixOnDevice(poll.id, serverLocationAt, placeNow),
        payload: {
          if (serverLocationAt != null)
            'serverLocationAt': WireTime.format(serverLocationAt),
          if (ride['status'] is String) 'tripStatus': ride['status'],
          // Owner, live test 2026-10-26 (N9): the fare the projection carries
          // (the server's final fare once the trip ends, below the booked
          // one when it ended early) travels with the status, so the
          // summary and the receipt show what the rider pays.
          if (ride['fare'] is Map) ...{
            fareKey: ride['fare'],
            tripPriceKey: {
              for (final field in tripPriceFields)
                if (ride[field] case final Object value) field: value,
            },
          },
          // Plan job 3: what the card pays of that fare.
          if (ride['cardPart'] is Map)
            cardPriceKey: {
              for (final field in cardPriceFields)
                if (ride[field] case final Object value) field: value,
            },
          // G33 (v0.18.78 `finish.payInCarLine`): what the rider pays the
          // driver in the car, and whether the trip ended early.
          if (ride['finish'] case {'cashToCollect': final Map cash})
            cashToCollectKey: cash,
          if (ride['finish'] case {'endedEarly': true}) finishedEarlyKey: true,
          // Lane B job 1 (v0.18.209 `TripProjection.moveraCredit`), and the
          // projection's own `cashToCollect` (the rider's view carries it
          // beside `walletApplied`): the server's pay-in-car amount.
          if (ride['moveraCredit'] is Map)
            moveraCreditKey: ride['moveraCredit'],
          if (ride['cashToCollect'] is Map)
            tripCashToCollectKey: ride['cashToCollect'],
          if (ride['paymentMethod'] is String)
            ridePaymentKey: {
              for (final key in const [
                'paymentMethod',
                'paymentMethodId',
                'appPaymentMethod',
              ])
                if (ride[key] is String) key: ride[key],
              // L-METHOD-NEWS-CASH (H): the news keeps its version, so the
              // ride's method can refuse an older one.
              'version': ?version,
              // Decision 122 (0.18.252): the server's own change of a booked
              // card ride to pay in the car comes with its state.
              if (ride['cardRenewal'] is Map)
                'cardRenewal': ride['cardRenewal'],
              // The version is the ride's own: Search again starts another.
              'tripId': poll.id,
            },
          // Contract v0.4.0: when the driver accepted (Q12) and when the
          // waiting clock started (Q42), as the server stamped them.
          if (ride['acceptedAt'] is String) acceptedAtKey: ride['acceptedAt'],
          if (_waiting(ride, 'arrivedAt') case final String at)
            waitingArrivedAtKey: at,
          if (_waiting(ride, 'freeUntil') case final String at)
            waitingFreeUntilKey: at,
          if (_waiting(ride, 'noShowAt') case final String at)
            waitingNoShowAtKey: at,
          // v0.18.93 (contract.json#autoArrive): the stopped clock.
          if (ride['waiting'] case {'away': {'since': final String at}})
            waitingAwaySinceKey: at,
          // v0.18.108 (contract.json#autoArrive.stops): the open stop's
          // stopped wait (a left stop keeps away only as a record).
          if (_openStopAway(ride)) stopAwayKey: true,
          // v0.18.51 §73: a booked ride's waiting runs from waitFrom (the
          // later of Arrived and the pickup time); the booked pickup time
          // is its fallback from an older server.
          if (_waiting(ride, 'waitFrom') case final String at)
            waitingWaitFromKey: at,
          if (ride['kind'] == 'scheduled' && ride['scheduledAt'] is String)
            bookedPickupAtKey: ride['scheduledAt'],
          // v0.18.7: the server ETA, the trip's terms, the waiting cost so
          // far, the cancel fee and kind, and the pickup (a move).
          if (eta is Map) etaKey: _etaWithoutLine(eta),
          if (ride['terms'] is Map) termsKey: ride['terms'],
          // v0.18.92 (BQ-M22): the server's cancel preview; a whole
          // projection says so, so a missing preview clears the old one.
          wholeProjectionKey: true,
          if (ride['cancelPreview'] is Map)
            cancelPreviewKey: ride['cancelPreview'],
          if (ride['chain'] is Map) chainKey: ride['chain'],
          if (_waitingField(ride, 'chargedSoFar') case final Map charged)
            waitingChargedSoFarKey: charged,
          if (_waitingField(ride, 'chargedSecondsNow') case final num seconds)
            waitingChargedSecondsNowKey: seconds,
          if (ride['cancellation'] is Map)
            cancellationKey: ride['cancellation'],
          if (ride['pickup'] is Map) pickupKey: ride['pickup'],
          // v0.18.8: rider PIN and waiting island messages.
          if (ride['pinRequired'] is bool) pinRequiredKey: ride['pinRequired'],
          if (ride['pickupPin'] is String) pickupPinKey: ride['pickupPin'],
          if (ride['pinVerified'] is bool) pinVerifiedKey: ride['pinVerified'],
          if (_waitingField(ride, 'alerts') case final List alerts)
            waitingAlertsKey: alerts,
          // v0.18.9: the server's ride check and the route change.
          if (ride['rideCheck'] is Map) rideCheckKey: ride['rideCheck'],
          if (ride['routeChange'] is Map) routeChangeKey: ride['routeChange'],
          // v0.18.236: the ride gets much longer than booked.
          if (ride[longRideKey] is Map) longRideKey: ride[longRideKey],
          // v0.18.13: the smart late rule (a free cancel the server grants).
          if (ride['headingCheck'] is Map)
            headingCheckKey: ride['headingCheck'],
          // v0.5.1: the admin's search step (its message and keep_waiting).
          if (ride['searchStep'] is Map) searchStepKey: ride['searchStep'],
          if (dropped) 'kind': 'driver_cancelled',
          if (_cancelledByDriver(ride, explicitKind)) driverCancelSaidKey: true,
          if (unsure) driverChangeUnsureKey: true,
          if (byAdmin) reassignedByKey: reassignedByAdmin,
        },
      ),
    );
    // v0.18.10: SOS only while the server takes one (G8 Q4).
    SosAvailability.record(poll.id, ride['sosAvailable']);
    connection.markConnected();
  }

  /// `TripProjection.waiting.<field>` (arrivedAt, freeUntil, noShowAt),
  /// when the projection has it.
  static String? _waiting(Map<String, dynamic> ride, String field) {
    final at = _waitingField(ride, field);
    return at is String ? at : null;
  }

  /// v0.18.108 (`contract.json#autoArrive.stops.projection`, job C9b): the
  /// open stop (arrivedAt, no leftAt) carries `away` — its wait stands
  /// still. `stops[i]` is canonical; `stopVisits[]` is the mirror, read only
  /// when the projection has no stops list.
  static bool _openStopAway(Map<String, dynamic> ride) {
    final visits = ride['stops'] is List ? ride['stops'] : ride['stopVisits'];
    if (visits is! List) return false;
    for (final visit in visits) {
      if (visit is Map &&
          visit['arrivedAt'] is String &&
          visit['leftAt'] == null &&
          visit['away'] is Map) {
        return true;
      }
    }
    return false;
  }

  /// The parts of `waiting` the server changes without a new trip version: a
  /// change in one of them is news. The open stop's `away` counts too
  /// ([_openStopAway]). The other parts are left out on purpose: each is
  /// named, with the reason, in test/active_ride/waiting_news_test.dart.
  @visibleForTesting
  static const waitingCompared = ['away', 'freeUntil', 'noShowAt', 'alerts'];

  static String _waitingContent(Map<String, dynamic> ride) => jsonEncode([
    for (final field in waitingCompared) _waitingField(ride, field),
    _openStopAway(ride),
  ]);

  static Object? _waitingField(Map<String, dynamic> ride, String field) {
    final waiting = ride['waiting'];
    return waiting is Map ? waiting[field] : null;
  }

  /// Whether a matched trip that went back to `searching` was moved by an
  /// admin: the projection's `cancellation.actor` says so, or the server
  /// named the change with a kind other than `driver_cancelled` (a driver
  /// drop always carries that kind).
  ///
  /// rider-u26: the kind is the newest event's. It names the change that
  /// ended the match only while the trip still sits where that change put
  /// it (`searching`). Once dispatch has moved on (re-offered, another
  /// driver accepted) within one poll, the kind is that later step's, so
  /// without an actor nobody is named ([_cancelledByDriver]).
  static bool _reassignedByAdmin(
    Map<String, dynamic> ride,
    RealtimeKind? explicitKind,
  ) {
    final cancellation = ride['cancellation'];
    if (cancellation is Map) {
      final actor = cancellation['actor'];
      if (actor == 'admin') return true;
      if (actor == 'driver') return false;
    }
    if (ride['status'] != TripStatus.searching.wireName) return false;
    return explicitKind != null && explicitKind != RealtimeKind.driverCancelled;
  }

  /// Whether the server itself says the driver cancelled: the event's kind
  /// or `cancellation.actor`. A plain read has neither.
  static bool _cancelledByDriver(
    Map<String, dynamic> ride,
    RealtimeKind? explicitKind,
  ) {
    final cancellation = ride['cancellation'];
    return explicitKind == RealtimeKind.driverCancelled ||
        (cancellation is Map && cancellation['actor'] == 'driver');
  }

  /// The event kind of a polled projection that names none. After a
  /// terminal status the gate lets only payment/rating changes through, so
  /// a projection whose lifecycle status is unchanged and whose payment or
  /// rating status moved is that update (RC-01); anything else is a
  /// `trip_projection`.
  RealtimeKind _projectionKind(_RidePoll poll, Map<String, dynamic> ride) {
    if (poll.lastWireStatus == null || ride['status'] != poll.lastWireStatus) {
      return RealtimeKind.tripProjection;
    }
    if (ride['paymentStatus'] != poll.lastPaymentStatus) {
      return RealtimeKind.paymentUpdated;
    }
    if (ride['ratingStatus'] != poll.lastRatingStatus) {
      return RealtimeKind.ratingUpdated;
    }
    return RealtimeKind.tripProjection;
  }

  /// The driver position: the contract `driverLocation` GeoFix, else the
  /// legacy flat `driverLat`/`driverLng` (pre-v0.3 wire).
  ({double? lat, double? lng, DateTime? at}) _location(
    Map<String, dynamic> ride,
  ) {
    final fix = ride['driverLocation'];
    if (fix is Map && fix['lat'] is num && fix['lng'] is num) {
      return (
        lat: (fix['lat'] as num).toDouble(),
        lng: (fix['lng'] as num).toDouble(),
        at:
            _date(fix['measuredAt']) ??
            _date(ride['locationAt'] ?? ride['driverLocationAt']),
      );
    }
    return (
      lat: (ride['driverLat'] as num?)?.toDouble(),
      lng: (ride['driverLng'] as num?)?.toDouble(),
      at: _date(ride['locationAt'] ?? ride['driverLocationAt']),
    );
  }

  int _nextSequence(String rideId) =>
      _sequences[rideId] = (_sequences[rideId] ?? 0) + 1;

  /// The server no longer knows the ride. Following pauses and the
  /// connection shows a problem; no status is made up on the client
  /// (contract v0.3.0, audit B5). [reconnectAndResync] asks again.
  void _endNotFound(_RidePoll poll) {
    poll.ended = true;
    _stopFollowing(poll);
    AppLog.warning('realtime.ride_not_found', extra: {'rideId': poll.id});
    connection.markFailed();
  }

  /// [_onDeviceClock] for a position of ride [rideId]. The same position read
  /// again never gets newer: without a `serverTime` its age is measured
  /// against an `updatedAt` that stands still, so each read made it look
  /// fresh, and a car last seen at a red light looked like it still stood
  /// there (contract 0.18.233, `long_stop`).
  DateTime? _fixOnDevice(String rideId, DateTime? at, DateTime? serverNow) {
    final device = _onDeviceClock(at, serverNow: serverNow);
    if (at == null || device == null) return device;
    final known = _fixes[rideId];
    final kept =
        known != null && known.server == at && known.device.isBefore(device)
        ? known.device
        : device;
    _fixes[rideId] = (server: at, device: kept);
    return kept;
  }

  /// ARCH-13: [locationAt] is server time; staleness is judged against the
  /// device clock. With the server's own clock at answer time the age is
  /// `serverNow - locationAt`, which is moved onto the device clock so a
  /// phone whose clock runs fast or slow does not see a fresh fix as stale.
  /// Without a `serverTime` the projection's `updatedAt` stands in for it
  /// (rider-r4-9), never the device clock.
  DateTime? _onDeviceClock(DateTime? locationAt, {DateTime? serverNow}) {
    if (locationAt == null || serverNow == null) return locationAt;
    final age = serverNow.difference(locationAt);
    return _clock().subtract(age.isNegative ? Duration.zero : age);
  }

  String? _eventId(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }

  int? _seconds(Object? raw) => raw is num && raw >= 0 ? raw.round() : null;

  int? _version(Object? raw) =>
      raw is int ? raw : (raw is String ? int.tryParse(raw) : null);

  DateTime? _date(Object? raw) => WireTime.tryParse(raw);

  @override
  Future<void> reconnectAndResync(String rideId) async {
    final poll = _rides[rideId.trim()];
    if (poll == null) return;
    _reopenSilent(poll);
    // The stream is up: nothing is lost. Only a read that fails says so.
    if (!poll.streamUp && !poll.reopening) connection.markReconnecting();
    // Nobody saw it go down, so the answer is told by itself.
    poll.resyncAsked = connection.state == RealtimeState.connected;
    if (poll.ended) {
      // An explicit resync after the not-found pause reads the trip once
      // more; a further 404 pauses again.
      poll.ended = false;
      poll.notFound = poll.notFound > 0 ? notFoundLimit - 1 : 0;
    }
    await _poll(poll, force: true);
    // rider-23: the pause cancelled the periodic poll, and onListen never
    // runs again for the listener still attached. Without this a resync
    // that reads the trip left it frozen while the banner said connected.
    if (!_disposed &&
        identical(_rides[poll.id], poll) &&
        !poll.ended &&
        (poll.controller?.hasListener ?? false)) {
      if (followStream && !poll.streamUp) {
        poll.streamRetry?.cancel();
        poll.streamRetry = null;
        unawaited(_openStream(poll));
      }
      if (!poll.streamUp) _startPolling(poll);
    }
  }

  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {
    if (!_api.contractWire) {
      throw UnsupportedError(
        'Rider signals are not available on the polling transport.',
      );
    }
    switch (signal) {
      case RideRealtimeSignal.riderOnTheWay:
        // The driver hears it as a rider_on_the_way event on the trip's
        // stream (contract v0.5.4). No body; the key makes a retry safe.
        await _api.post(
          '/api/v1/trips/${Uri.encodeComponent(rideId)}/on-the-way',
          body: const <String, dynamic>{},
          idempotencyKey:
              'on-the-way-$rideId-${_clock().millisecondsSinceEpoch ~/ 10000}',
        );
      case RideRealtimeSignal.driverArrived:
        throw UnsupportedError('Only the driver says they have arrived.');
    }
  }

  @override
  void unsubscribe() {
    // Legacy callers also cancel their own StreamSubscription. Closing every
    // stream here would disconnect other screens that still own this ride.
  }

  @override
  void cancelRide() {
    for (final poll in _rides.values.toList()) {
      _stopFollowing(poll);
      final controller = poll.controller;
      if (controller != null) unawaited(controller.close());
    }
    _rides.clear();
    connection.markDisconnected();
  }

  /// rider-26: what a ride was last shown with before this transport saw
  /// any of its projections. A reload between a driver drop and the next
  /// accept restores Waiting with the dropped driver from the device copy;
  /// without this the first poll's `searching` was a plain search status
  /// (no drop to judge against) and Waiting kept showing that driver. Only
  /// fills a gap: a ride this transport already followed keeps its own
  /// record.
  void primeShown({
    required String rideId,
    required RideStatus status,
    String? driverId,
  }) {
    final id = rideId.trim();
    if (id.isEmpty || !status.isMatched) return;
    _shown.putIfAbsent(id, () => (status: status, driverId: driverId));
  }

  @override
  void researchAfterDriverCancel() {
    for (final poll in _rides.values) {
      unawaited(_poll(poll));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _live.remove(this);
    cancelRide();
  }
}
