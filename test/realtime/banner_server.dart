// A scripted movera-server for the real ApiClient and ApiRideRealtime, in
// fake time (test/realtime/reconnect_banner_test.dart).
import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';

const proofEnv = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);
final proofT0 = DateTime.utc(2026, 12, 31, 4, 28);

Duration ms(int v) => Duration(milliseconds: v);
String secs(Duration d) => '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';

/// How the server answers one `GET /trips/{id}`.
class Read {
  const Read(
    this.after, {
    this.drop = false,
    this.status = 200,
    this.never = false,
  });
  final Duration after;

  /// The connection drops (no answer at all), not a timeout.
  final bool drop;
  final int status;

  /// No answer ever (a dead socket): the app's own time limit ends it.
  final bool never;
}

class ProofServer {
  ProofServer(
    this.async, {
    this.streamAfter = const Duration(milliseconds: 200),
    this.replay = true,
    this.heartbeat = true,
    TokenStore? tokens,
    this.goodToken,
  }) {
    connection.states.listen((s) => _log.add((at: async.elapsed, state: s)));
    api = ApiClient(
      env: proofEnv,
      tokens: tokens,
      client: MockClient.streaming(_answer),
    );
    rt = ApiRideRealtime(
      api: api,
      connection: connection,
      clock: () => proofT0.add(async.elapsed),
    );
  }

  final FakeAsync async;
  final Duration streamAfter;

  /// movera-server streamTrip: a first open gets every event since `after`.
  final bool replay;
  final bool heartbeat;
  final connection = RealtimeConnection();
  late final ApiClient api;
  late final ApiRideRealtime rt;
  final events = <RideRealtimeEvent>[];
  final reads = <Duration>[];
  final streams = <Duration>[];
  final refreshes = <Duration>[];
  final posts = <({Duration at, String path})>[];

  Duration postAfter = Duration.zero;

  /// The stream cannot be opened.
  bool streamDown = false;
  String? goodToken;

  /// The next answers; when empty every read takes [usual].
  final script = <Read>[];
  Read usual = const Read(Duration(milliseconds: 300));
  final _log = <({Duration at, RealtimeState state})>[];
  StreamController<List<int>>? line;
  Timer? _beat;
  StreamSubscription<RideRealtimeEvent>? sub;

  Map<String, Object?> trip = {
    'tripId': 'trp_1',
    'status': 'searching',
    'version': 2,
    'sequence': 2,
    'updatedAt': proofT0.toIso8601String(),
  };
  late List<Map<String, Object?>> past = [
    {
      'eventId': 'ev-1',
      'tripId': 'trp_1',
      'sequence': 1,
      'version': 1,
      'kind': 'trip_projection',
      'occurredAt': proofT0.toIso8601String(),
      'serverTime': proofT0.toIso8601String(),
      'projection': {...trip, 'version': 1, 'sequence': 1},
    },
    {
      'eventId': 'ev-2',
      'tripId': 'trp_1',
      'sequence': 2,
      'version': 2,
      'kind': 'trip_projection',
      'occurredAt': proofT0.toIso8601String(),
      'serverTime': proofT0.toIso8601String(),
      'projection': trip,
    },
  ];

  void send(Map<String, Object?> event) => line?.add(
    utf8.encode('id: ${event['sequence']}\ndata: ${jsonEncode(event)}\n\n'),
  );

  bool _authorised(http.BaseRequest r) =>
      goodToken == null || r.headers['Authorization'] == 'Bearer $goodToken';

  Future<http.StreamedResponse> _answer(
    http.BaseRequest r,
    http.ByteStream _,
  ) async {
    http.StreamedResponse body(Object json, [int status = 200]) =>
        http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(json))),
          status,
        );
    if (r.url.path.endsWith('/auth/refresh')) {
      refreshes.add(async.elapsed);
      await Future<void>.delayed(ms(300));
      return body({'accessToken': goodToken, 'refreshToken': 'r2'});
    }
    if (r.url.path.endsWith('/events')) {
      streams.add(async.elapsed);
      await Future<void>.delayed(streamAfter);
      if (streamDown) throw http.ClientException('Connection closed');
      if (!_authorised(r)) return body({'code': 'unauthorized'}, 401);
      final c = StreamController<List<int>>();
      line = c;
      final after = int.tryParse(r.url.queryParameters['after'] ?? '') ?? 0;
      if (replay) {
        for (final e in past) {
          if ((e['sequence']! as int) > after) send(e);
        }
      }
      _beat?.cancel();
      if (heartbeat) {
        _beat = Timer.periodic(const Duration(seconds: 15), (_) {
          if (!c.isClosed) c.add(utf8.encode(': heartbeat\n\n'));
        });
      }
      return http.StreamedResponse(c.stream, 200);
    }
    if (r.method == 'POST') {
      posts.add((at: async.elapsed, path: r.url.path));
      await Future<void>.delayed(postAfter);
      return body(trip);
    }
    reads.add(async.elapsed);
    final how = script.isEmpty ? usual : script.removeAt(0);
    if (how.never) await Completer<void>().future;
    await Future<void>.delayed(how.after);
    if (how.drop) throw http.ClientException('Connection closed');
    if (!_authorised(r)) return body({'code': 'unauthorized'}, 401);
    if (how.status != 200) return body({'code': 'unavailable'}, how.status);
    return body(trip);
  }

  void open() {
    sub = rt.subscribe('trp_1').listen(events.add);
    async.flushMicrotasks();
  }

  /// Opened, first read answered, stream up, everything well.
  void openHealthy() {
    open();
    async.elapse(const Duration(seconds: 3));
    if (connection.state != RealtimeState.connected ||
        !rt.isStreamUp('trp_1')) {
      throw StateError('control: not healthy');
    }
    _log.clear();
  }

  /// Every span the banner said "Ansluter igen" (state reconnecting).
  List<({Duration from, Duration? to})> get reconnecting {
    final spans = <({Duration from, Duration? to})>[];
    Duration? from;
    for (final e in _log) {
      if (e.state == RealtimeState.reconnecting) {
        from = e.at;
      } else if (from != null) {
        spans.add((from: from, to: e.at));
        from = null;
      }
    }
    if (from != null) spans.add((from: from, to: null));
    return spans;
  }

  /// The whole time it was shown (still shown = until now).
  Duration get shownFor => reconnecting.fold(
    Duration.zero,
    (sum, s) => sum + ((s.to ?? async.elapsed) - s.from),
  );

  void close() {
    _beat?.cancel();
    sub?.cancel();
    rt.dispose();
    connection.dispose();
    async.flushMicrotasks();
  }
}

/// A driver event as movera-server sends it on the stream.
Map<String, Object?> tripEvent(
  int sequence,
  Map<String, Object?> trip,
  DateTime at,
) => {
  'eventId': 'ev-$sequence',
  'tripId': 'trp_1',
  'sequence': sequence,
  'version': trip['version'],
  'kind': 'trip_projection',
  'occurredAt': at.toIso8601String(),
  'serverTime': at.toIso8601String(),
  'projection': {...trip, 'sequence': sequence},
};
