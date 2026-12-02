import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/leg_route_hub.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';

import 'leg_route_171_fixtures.dart';

/// v0.18.170 / v0.18.171 (contract.json#googleRoadLines.rider): the rider
/// gets the leg's stored road line from every trip read (even one the
/// gate drops as not newer) and from TripEta.legRoute on the location
/// events; in memory only; dropped on a driver change, back to searching
/// and a terminal status.
void main() {
  const live = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://x.invalid',
  );
  final t0 = DateTime.utc(2026, 11, 28, 9);

  Map<String, Object?> projection({
    int version = 1,
    int sequence = 1,
    String status = 'driver_to_pickup',
    String driverId = 'drv_1',
    Map<String, Object?>? legRoute,
    double dropoffLat = 59.3143,
    Map<String, Object?>? leg,
  }) => {
    'tripId': 'trp_171',
    'status': status,
    'version': version,
    'sequence': sequence,
    'updatedAt': t0.add(Duration(seconds: version)).toIso8601String(),
    'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
    'dropoff': {
      'address': 'Medborgarplatsen',
      'lat': dropoffLat,
      'lng': 18.0735,
    },
    'driver': {'driverId': driverId, 'firstName': 'Ali'},
    'driverLocation': {
      'lat': 59.34,
      'lng': 18.05,
      'measuredAt': t0.toIso8601String(),
    },
    'legRoute': ?legRoute,
    'leg': ?leg,
  };

  Map<String, Object?> locationEvent(
    int sequence, {
    Object? legRoute,
    int? legVersion,
  }) => {
    'eventId': 'ev-$sequence',
    'tripId': 'trp_171',
    'sequence': sequence,
    'version': 1,
    'kind': 'location',
    'occurredAt': t0.add(Duration(seconds: sequence)).toIso8601String(),
    'serverTime': t0.add(Duration(seconds: sequence)).toIso8601String(),
    'location': {
      'lat': 59.339,
      'lng': 18.052,
      'measuredAt': t0.add(Duration(seconds: sequence)).toIso8601String(),
    },
    'eta': {
      'etaSeconds': 200,
      'target': 'pickup',
      'at': t0.add(Duration(seconds: sequence)).toIso8601String(),
      'legRoute': ?legRoute,
      'legVersion': ?legVersion,
    },
  };

  String sse(Map<String, Object?> event) =>
      'id: ${event['sequence']}\ndata: ${jsonEncode(event)}\n\n';

  setUp(LegRouteHub.clear);
  tearDown(LegRouteHub.clear);

  /// A contract-wire transport whose reads answer [read] and whose stream
  /// is [lines] (a new controller per open).
  ({ApiRideRealtime rt, List<StreamController<List<int>>> streams}) follow({
    required Map<String, Object?> Function() read,
    Duration poll = const Duration(milliseconds: 20),
    int Function()? status,
  }) {
    final streams = <StreamController<List<int>>>[];
    final rt = ApiRideRealtime(
      api: ApiClient(
        env: live,
        client: MockClient.streaming((request, _) async {
          if (request.url.path.endsWith('/events')) {
            final lines = StreamController<List<int>>();
            streams.add(lines);
            return http.StreamedResponse(lines.stream, 200);
          }
          final code = status?.call() ?? 200;
          if (code != 200) {
            return http.StreamedResponse(
              Stream.value(utf8.encode('{"code":"TRIP_NOT_FOUND"}')),
              code,
            );
          }
          return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode(read()))),
            200,
          );
        }),
      ),
      pollInterval: poll,
      streamRetryWait: const Duration(milliseconds: 40),
    );
    addTearDown(() async {
      rt.dispose();
      for (final s in streams) {
        await s.close();
      }
    });
    return (rt: rt, streams: streams);
  }

  Future<void> settle([int ms = 80]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test('no legRoute at the first read, then present after the location '
      'event; the screens get the ETA without it', () async {
    final f = follow(read: () => projection());
    final events = <RideRealtimeEvent>[];
    final sub = f.rt.subscribe('trp_171').listen(events.add);
    addTearDown(sub.cancel);
    await settle();
    expect(LegRouteHub.legOf('trp_171'), isNull, reason: 'first read: none');

    f.streams.single.add(
      utf8.encode(sse(locationEvent(2, legRoute: pickupLegJson()))),
    );
    await settle();
    final leg = LegRouteHub.legOf('trp_171');
    expect(leg, isNotNull);
    expect(leg!.target, 'pickup');
    expect(leg.points, hasLength(pickupLegPoints.length));
    expect(events.last.kind, RealtimeKind.location);
    final eta = events.last.payload[etaKey];
    expect(eta, isA<Map>());
    expect((eta as Map).containsKey('legRoute'), isFalse);
  });

  test('a same-version re-read (dropped by the gate) still updates the '
      'legRoute', () async {
    var withLine = false;
    final f = follow(
      read: () => projection(legRoute: withLine ? pickupLegJson() : null),
    );
    final events = <RideRealtimeEvent>[];
    final sub = f.rt.subscribe('trp_171').listen(events.add);
    addTearDown(sub.cancel);
    await settle();
    expect(events, hasLength(1));
    withLine = true;
    // The stream drops: the poll reads the same version again.
    await f.streams.single.close();
    await settle();
    expect(events, hasLength(1), reason: 'the projection itself is dropped');
    expect(LegRouteHub.legOf('trp_171')?.target, 'pickup');
  });

  test('stream down during the event: the reconnect read restores the '
      'line', () async {
    var serverHasLine = false;
    final f = follow(
      read: () => projection(legRoute: serverHasLine ? pickupLegJson() : null),
    );
    final sub = f.rt.subscribe('trp_171').listen((_) {});
    addTearDown(sub.cancel);
    await settle();
    expect(LegRouteHub.legOf('trp_171'), isNull);
    // The stream dies; the location event with the line is never seen.
    serverHasLine = true;
    await f.streams.first.close();
    await settle(150);
    expect(LegRouteHub.legOf('trp_171')?.target, 'pickup');
  });

  test(
    'a driver change drops it; the new driver\'s line comes after',
    () async {
      var driver = 'drv_1';
      var version = 1;
      final f = follow(
        read: () => projection(
          version: version,
          sequence: version,
          driverId: driver,
          legRoute: driver == 'drv_1' ? pickupLegJson() : null,
        ),
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      addTearDown(sub.cancel);
      await settle();
      expect(LegRouteHub.legOf('trp_171'), isNotNull);
      driver = 'drv_2';
      version = 2;
      f.streams.single.add(
        utf8.encode(
          sse({
            'eventId': 'ev-swap',
            'tripId': 'trp_171',
            'sequence': 2,
            'version': 2,
            'kind': 'trip_projection',
            'projection': projection(
              version: 2,
              sequence: 2,
              driverId: 'drv_2',
            ),
          }),
        ),
      );
      await settle();
      expect(LegRouteHub.legOf('trp_171'), isNull);
    },
  );

  test('back to searching and a terminal status drop it', () async {
    for (final status in ['searching', 'completed']) {
      LegRouteHub.clear();
      final f = follow(read: () => projection(legRoute: pickupLegJson()));
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      await settle();
      expect(LegRouteHub.legOf('trp_171'), isNotNull, reason: status);
      f.streams.single.add(
        utf8.encode(
          sse({
            'eventId': 'ev-$status',
            'tripId': 'trp_171',
            'sequence': 2,
            'version': 2,
            'kind': 'trip_projection',
            'projection': projection(
              version: 2,
              sequence: 2,
              status: status,
              legRoute: pickupLegJson(),
            ),
          }),
        ),
      );
      await settle();
      expect(LegRouteHub.legOf('trp_171'), isNull, reason: status);
      await sub.cancel();
    }
  });

  test('a route change drops the old route\'s line and keeps the new one '
      'the same read carries', () async {
    final f = follow(read: () => projection(legRoute: pickupLegJson()));
    final sub = f.rt.subscribe('trp_171').listen((_) {});
    addTearDown(sub.cancel);
    await settle();
    final old = LegRouteHub.legOf('trp_171');
    expect(old, isNotNull);
    void send(int seq, Map<String, Object?>? leg) => f.streams.single.add(
      utf8.encode(
        sse({
          'eventId': 'ev-route-$seq',
          'tripId': 'trp_171',
          'sequence': seq,
          'version': seq,
          'kind': 'trip_projection',
          'projection': projection(
            version: seq,
            sequence: seq,
            dropoffLat: 59.30 + seq / 1000,
            legRoute: leg,
          ),
        }),
      ),
    );
    send(2, null);
    await settle();
    expect(LegRouteHub.legOf('trp_171'), isNull, reason: 'old route dropped');
    send(3, dropoffLegJson());
    await settle();
    expect(LegRouteHub.legOf('trp_171')?.target, 'dropoff', reason: 'kept');
  });

  test('a legRoute with fewer than 2 points or a bad string is ignored', () {
    expect(
      LegRoute.tryParse({
        'target': 'pickup',
        'polyline': encodeLine(const [LatLng(59.33, 18.06)]),
      }),
      isNull,
    );
    expect(LegRoute.tryParse({'target': 'pickup', 'polyline': '~'}), isNull);
    expect(LegRoute.tryParse({'target': 'pickup', 'polyline': ''}), isNull);
    expect(LegRoute.tryParse({'target': 'moon', 'polyline': 'abc'}), isNull);
    expect(LegRoute.tryParse(pickupLegJson()), isNotNull);
  });

  test('an invalid legRoute on the event keeps the line shown', () async {
    final f = follow(read: () => projection(legRoute: pickupLegJson()));
    final sub = f.rt.subscribe('trp_171').listen((_) {});
    addTearDown(sub.cancel);
    await settle();
    final before = LegRouteHub.legOf('trp_171');
    f.streams.single.add(
      utf8.encode(
        sse(locationEvent(2, legRoute: {'target': 'pickup', 'polyline': '?'})),
      ),
    );
    await settle();
    expect(LegRouteHub.legOf('trp_171'), same(before));
  });

  // route-eta-2026-12-01 (single source; Fable review: fake time, exact
  // read count): TripProjection.leg is read as the leg line; a location
  // event with a NEW legVersion re-reads the trip exactly once, the same
  // version never again.
  test('a newer eta.legVersion re-reads the trip once and takes its leg', () {
    fakeAsync((async) {
      var reads = 0;
      var withLeg = false;
      final f = follow(
        poll: const Duration(hours: 1),
        read: () {
          reads++;
          return projection(
            leg: withLeg
                ? {...pickupLegJson(), 'version': 1764583200, 'legId': 'x'}
                : null,
          );
        },
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      expect(LegRouteHub.legOf('trp_171'), isNull);
      final before = reads;
      withLeg = true;
      f.streams.single.add(
        utf8.encode(sse(locationEvent(2, legVersion: 1764583200))),
      );
      async.elapse(const Duration(milliseconds: 100));
      expect(reads, before + 1, reason: 'one re-read for the new version');
      expect(LegRouteHub.legOf('trp_171')?.target, 'pickup');
      f.streams.single.add(
        utf8.encode(sse(locationEvent(3, legVersion: 1764583200))),
      );
      async.elapse(const Duration(milliseconds: 100));
      expect(reads, before + 1, reason: 'the same version: no read');
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Review round 2: the version counts as read only when a read brought it;
  // a read that did not is followed by a few more (bounded), never dropped.
  test('a re-read that misses the new leg: 1 s, 2 s, 4 s, then every 30 s', () {
    fakeAsync((async) {
      var reads = 0;
      final f = follow(
        poll: const Duration(hours: 1),
        read: () {
          reads++;
          return projection();
        },
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      final before = reads;
      f.streams.single.add(
        utf8.encode(sse(locationEvent(2, legVersion: 1764583200))),
      );
      // Review round 3: the retries wait 1 s, 2 s, 4 s (never back to back),
      // and the same version on later events starts nothing new.
      async.elapse(const Duration(milliseconds: 900));
      expect(reads, before + 1, reason: 'the first retry waits 1 s');
      async.elapse(const Duration(milliseconds: 200));
      expect(reads, before + 2);
      async.elapse(const Duration(seconds: 2));
      expect(reads, before + 3, reason: 'then 2 s');
      for (var i = 3; i < 13; i++) {
        f.streams.single.add(
          utf8.encode(sse(locationEvent(i, legVersion: 1764583200))),
        );
      }
      // Fable round 4: the 4 s step, exactly (retries at 1 s, 3 s, 7 s).
      async.elapse(const Duration(milliseconds: 3800));
      expect(reads, before + 3, reason: 'the third retry waits 4 s');
      async.elapse(const Duration(milliseconds: 200));
      expect(reads, before + 4, reason: 'the 4 s step');
      // Fable round 4: never abandoned: then a slower retry every 30 s
      // (the same version on more events starts nothing extra).
      async.elapse(const Duration(seconds: 29));
      expect(reads, before + 4);
      async.elapse(const Duration(seconds: 2));
      expect(reads, before + 5, reason: 'the slow retry');
      async.elapse(const Duration(seconds: 30));
      expect(reads, before + 6);
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Review round 3: a 404 on a leg re-read is a blip; it never ends the ride.
  test('404s on the leg re-reads never end the ride', () {
    fakeAsync((async) {
      var notFound = false;
      var goodReads = 0;
      final f = follow(
        poll: const Duration(hours: 1),
        read: () {
          goodReads++;
          return projection(
            leg: {...pickupLegJson(), 'version': 9, 'legId': 'x'},
          );
        },
        status: () => notFound ? 404 : 200,
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      notFound = true;
      f.streams.single.add(
        utf8.encode(sse(locationEvent(2, legVersion: 1764583200))),
      );
      async.elapse(const Duration(seconds: 30));
      // The trip is back: a newer version is still read (the ride was not
      // ended by the 404s).
      notFound = false;
      final before = goodReads;
      f.streams.last.add(utf8.encode(sse(locationEvent(20, legVersion: 9))));
      async.elapse(const Duration(seconds: 1));
      expect(goodReads, before + 1, reason: 'still followed after 404s');
      expect(LegRouteHub.legOf('trp_171')?.target, 'pickup');
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Review round 3: a read with no usable leg (null, version 0, a 2-point
  // line) drops the old leg; an old line is never kept.
  for (final gone in <String, Map<String, Object?>? Function()>{
    'leg null': () => null,
    'version 0': () => {...pickupLegJson(), 'version': 0, 'legId': 'x'},
    'a 2-point line': () => {
      ...pickupLegJson(),
      'polyline': encodeLine(const [carPoint, pickupPoint]),
      'version': 7,
      'legId': 'x',
    },
  }.entries) {
    test('a re-read with ${gone.key} drops the old leg', () async {
      Map<String, Object?>? leg = {
        ...pickupLegJson(),
        'version': 5,
        'legId': 'x',
      };
      var version = 1;
      final f = follow(
        read: () =>
            projection(version: version, sequence: version)..['leg'] = leg,
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      addTearDown(sub.cancel);
      await settle();
      expect(LegRouteHub.legOf('trp_171'), isNotNull);
      leg = gone.value();
      version = 2;
      await f.streams.single.close();
      await settle(150);
      expect(LegRouteHub.legOf('trp_171'), isNull);
    });
  }

  // Fable round 4: the server OMITS `leg` when there is none: an absent key
  // drops the old leg too.
  test('a re-read with the leg key absent drops the old leg', () async {
    var withLeg = true;
    var version = 1;
    final f = follow(
      read: () => projection(
        version: version,
        sequence: version,
        leg: withLeg ? {...pickupLegJson(), 'version': 5, 'legId': 'x'} : null,
      ),
    );
    final sub = f.rt.subscribe('trp_171').listen((_) {});
    addTearDown(sub.cancel);
    await settle();
    expect(LegRouteHub.legOf('trp_171'), isNotNull);
    withLeg = false;
    version = 2;
    await f.streams.single.close();
    await settle(150);
    expect(LegRouteHub.legOf('trp_171'), isNull);
  });

  // Fable round 4: failed leg re-reads never flash the connection banner.
  test('failed leg re-reads never flash the connection banner', () {
    fakeAsync((async) {
      var failing = false;
      final f = follow(
        poll: const Duration(hours: 1),
        read: projection,
        status: () => failing ? 503 : 200,
      );
      final states = <RealtimeState>[];
      f.rt.connection.states.listen(states.add);
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      states.clear();
      failing = true;
      f.streams.single.add(
        utf8.encode(sse(locationEvent(2, legVersion: 1764583200))),
      );
      async.elapse(const Duration(seconds: 40));
      expect(
        states,
        isNot(
          contains(anyOf(RealtimeState.reconnecting, RealtimeState.failed)),
        ),
      );
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Fable round 5 (blocker): a stream event's projection never carries
  // leg; the road line must stay after an ordinary trip event.
  test('a trip_projection event without leg keeps the road line', () {
    fakeAsync((async) {
      final f = follow(
        poll: const Duration(hours: 1),
        read: () => projection(leg: {...pickupLegJson(), 'version': 5}),
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      expect(LegRouteHub.legOf('trp_171'), isNotNull);
      f.streams.single.add(
        utf8.encode(
          sse({
            'eventId': 'ev-p2',
            'tripId': 'trp_171',
            'sequence': 2,
            'version': 2,
            'kind': 'trip_projection',
            'occurredAt': t0.add(const Duration(seconds: 2)).toIso8601String(),
            'serverTime': t0.add(const Duration(seconds: 2)).toIso8601String(),
            'projection': projection(version: 2, sequence: 2),
          }),
        ),
      );
      async.elapse(const Duration(milliseconds: 100));
      expect(LegRouteHub.legOf('trp_171'), isNotNull);
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Fable round 5 (risk): a read with a NEWER leg version satisfies the
  // wanted one; no slow retry runs after it.
  test('a read with a newer leg version stops the retries', () {
    fakeAsync((async) {
      var reads = 0;
      var legVersion = 0;
      final f = follow(
        poll: const Duration(hours: 1),
        read: () {
          reads++;
          return projection(
            leg: legVersion == 0
                ? null
                : {...pickupLegJson(), 'version': legVersion},
          );
        },
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      legVersion = 9; // newer than asked
      f.streams.single.add(utf8.encode(sse(locationEvent(2, legVersion: 7))));
      async.elapse(const Duration(seconds: 2));
      final after = reads;
      async.elapse(const Duration(seconds: 38));
      expect(reads, after, reason: 'version 9 >= 7: satisfied');
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Fable round 5 (risk): back to searching clears the wanted version.
  test('searching clears the wanted leg version (no endless retry)', () {
    fakeAsync((async) {
      var reads = 0;
      var status = 'driver_to_pickup';
      final f = follow(
        poll: const Duration(hours: 1),
        read: () {
          reads++;
          return projection(status: status, version: reads);
        },
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      f.streams.single.add(utf8.encode(sse(locationEvent(2, legVersion: 7))));
      status = 'searching';
      async.elapse(const Duration(seconds: 2));
      final after = reads;
      // The leg retries would come at 3 s, 7 s and 37 s; none may come
      // (the stream watchdog's own reads start later).
      async.elapse(const Duration(seconds: 38));
      expect(reads, after);
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Fable round 6 (risk 3): the driver ARRIVED: the wanted pickup leg
  // version is cleared, no retry runs on at the pickup.
  test('arrived clears the wanted leg version (no retry at the pickup)', () {
    fakeAsync((async) {
      var reads = 0;
      var status = 'driver_to_pickup';
      final f = follow(
        poll: const Duration(hours: 1),
        read: () {
          reads++;
          return projection(status: status, version: reads);
        },
      );
      final sub = f.rt.subscribe('trp_171').listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      f.streams.single.add(utf8.encode(sse(locationEvent(2, legVersion: 7))));
      status = 'arrived';
      async.elapse(const Duration(seconds: 2));
      final after = reads;
      async.elapse(const Duration(seconds: 38));
      expect(reads, after);
      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });

  // Fable round 5 (coordinator: END-TO-END trip scenario before every
  // hand-off). The same event sequence as the server e2e, replayed against a
  // fake server: after EVERY event the road line is drawn (more than 2
  // points) and the ETA is the server's number.
  test('e2e trip scenario: the road line stays drawn after every event', () {
    fakeAsync((async) {
      var status = 'driver_to_pickup';
      var driverId = 'drv_1';
      var dropoffLat = 59.3143;
      var legVersion = 5;
      var version = 1;
      Map<String, Object?> state() => projection(
        version: version,
        sequence: version,
        status: status,
        driverId: driverId,
        dropoffLat: dropoffLat,
        leg: {
          ...(status == 'in_trip' ? dropoffLegJson() : pickupLegJson()),
          'version': legVersion,
        },
      );
      final f = follow(poll: const Duration(hours: 1), read: state);
      final events = <RideRealtimeEvent>[];
      final sub = f.rt.subscribe('trp_171').listen(events.add);
      var seq = 1;
      void drawn(String step) {
        final leg = LegRouteHub.legOf('trp_171');
        expect(leg, isNotNull, reason: step);
        expect(leg!.points.length, greaterThan(2), reason: step);
      }

      void send(Map<String, Object?> event) {
        f.streams.single.add(utf8.encode(sse(event)));
        async.elapse(const Duration(seconds: 2));
      }

      Map<String, Object?> projectionEvent(String kind) {
        seq++;
        version++;
        final p = state()..remove('leg'); // events never carry leg
        return {
          'eventId': 'ev-$seq',
          'tripId': 'trp_171',
          'sequence': seq,
          'version': version,
          'kind': kind,
          'occurredAt': t0.add(Duration(seconds: seq)).toIso8601String(),
          'serverTime': t0.add(Duration(seconds: seq)).toIso8601String(),
          'projection': p,
        };
      }

      Map<String, Object?> location() {
        seq++;
        return locationEvent(seq, legVersion: legVersion)
          ..['version'] = version;
      }

      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 100));
      drawn('first read');

      send(location());
      drawn('location');
      final last = events.lastWhere(
        (e) => e.eta != null || e.etaSeconds != null,
      );
      expect(
        last.eta?.etaSeconds ?? last.etaSeconds,
        200,
        reason: 'the server number',
      );

      send(projectionEvent('trip_projection'));
      drawn('plain trip_projection (no leg key)');

      legVersion = 6; // a wrong-way re-route
      send(location());
      drawn('re-route: new leg version');

      status = 'driver_arrived';
      send(projectionEvent('driver_arrived'));
      drawn('status change');

      driverId = 'drv_2'; // a driver change
      legVersion = 7;
      send(projectionEvent('trip_projection'));
      send(location());
      drawn('driver change');

      status = 'in_trip';
      legVersion = 8;
      send(projectionEvent('trip_projection'));
      send(location());
      drawn('boarded: drop-off leg');
      expect(LegRouteHub.legOf('trp_171')!.target, 'dropoff');

      dropoffLat = 59.3100; // a destination change
      legVersion = 9;
      send(projectionEvent('trip_projection'));
      send(location());
      drawn('destination change');

      unawaited(sub.cancel());
      f.rt.dispose();
      async.flushMicrotasks();
    });
  });
}
