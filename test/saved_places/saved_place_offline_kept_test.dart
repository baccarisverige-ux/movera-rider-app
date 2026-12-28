import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/saved_places/data/server_saved_places.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// R11.1: a saved place changed while the phone has no network is kept,
/// sent when the network is back, and never overwritten by a read of the
/// server's list.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const env = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );
  final store = HomeAddressRepository();

  late List<Map<String, dynamic>> server;
  late List<String> calls;
  late bool offline;

  /// Answers POST, PUT and DELETE are lost after the server did the work.
  late bool answersLost;

  /// How many writes still reach the server before the network drops.
  int? writesLeft;
  var next = 0;

  /// The answer to every write, instead of doing it.
  http.Response? refusal;

  Map<String, dynamic> row(
    String id,
    String kind,
    String label,
    String address, {
    String? type,
  }) => {
    'placeId': id,
    'label': label,
    'kind': kind,
    'type': ?type,
    'place': {'address': address},
    'createdAt': '2026-12-24T12:00:00Z',
    'updatedAt': '2026-12-24T12:00:00Z',
  };

  http.Response json(Object body, [int code = 200]) => http.Response(
    jsonEncode(body),
    code,
    headers: {'content-type': 'application/json'},
  );

  /// The app as it starts: a new object, the same phone storage.
  ServerSavedPlaces app({List<Duration> retryAfter = const []}) {
    final places = ServerSavedPlaces(
      retryAfter: retryAfter,
      api: ApiClient(
        env: env,
        client: MockClient((r) async {
          if (r.url.path == '/healthz') {
            if (offline) throw const SocketException('offline');
            return json({'status': 'ok', 'contract': '0.18.245'});
          }
          if (r.method != 'GET' && writesLeft == 0) offline = true;
          calls.add('${r.method}${offline ? ' offline' : ''}');
          if (offline) throw const SocketException('offline');
          if (r.method == 'GET') {
            return json({'items': server, 'nextCursor': null});
          }
          if (refusal != null) return refusal!;
          if (writesLeft != null) writesLeft = writesLeft! - 1;
          final id = r.url.path.split('/').last;
          http.Response answer;
          if (r.method == 'DELETE') {
            server.removeWhere((p) => p['placeId'] == id);
            answer = http.Response('', 204);
          } else {
            final b = jsonDecode(r.body) as Map<String, dynamic>;
            final address = (b['place'] as Map)['address'] as String;
            final kind = b['kind'] as String;
            final at = r.method == 'PUT'
                ? server.indexWhere((p) => p['placeId'] == id)
                : kind == 'other'
                ? -1
                : server.indexWhere((p) => p['kind'] == kind);
            final saved = row(
              at < 0 ? 'plc_new${++next}' : server[at]['placeId'] as String,
              kind,
              b['label'] as String,
              address,
              type: b['type'] as String?,
            );
            at < 0 ? server.add(saved) : server[at] = saved;
            answer = json(saved, r.method == 'PUT' ? 200 : 201);
          }
          if (answersLost) throw const SocketException('answer lost');
          return answer;
        }),
      ),
    );
    addTearDown(places.reset);
    return places;
  }

  setUp(() {
    server = [];
    calls = [];
    offline = false;
    answersLost = false;
    writesLeft = null;
    next = 0;
    refusal = null;
    SharedPreferences.setMockInitialValues({
      ServerSavedPlaces.uploadedKey: '1',
    });
  });

  Future<void> settle(ServerSavedPlaces places) async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
      await places.idle;
    }
  }

  Future<void> change(
    ServerSavedPlaces places, {
    String? home,
    String? work,
    List<Map<String, String>> others = const [],
  }) async {
    await store.save(
      HomeAddressSnapshot(home: home, work: work, places: others),
    );
    await settle(places);
  }

  Map<String, String> other(String id, String title, String address) => {
    'id': id,
    'title': title,
    'type': 'gym',
    'address': address,
  };

  List<String> onServer() => [
    for (final p in server) '${p['label']}: ${(p['place'] as Map)['address']}',
  ]..sort();

  Future<List<String>> onPhone() async {
    final local = await store.load();
    return [
      if (local.home != null) 'Home: ${local.home}',
      if (local.work != null) 'Work: ${local.work}',
      for (final p in local.places) '${p['title']}: ${p['address']}',
    ]..sort();
  }

  test('a home set while offline survives the next app start '
      'and is sent', () async {
    final first = app();
    await first.sync();
    await settle(first);
    offline = true;
    await change(first, home: 'Sveavägen 1');
    expect((await store.load()).home, 'Sveavägen 1');

    first.reset();
    offline = false;
    final second = app();
    await second.sync();
    await settle(second);
    expect((await store.load()).home, 'Sveavägen 1');
    expect(onServer(), ['Home: Sveavägen 1']);
  });

  test('the same app: a read after the failed send keeps the change '
      'and sends it once more', () async {
    server.add(row('plc_h', 'home', 'Home', 'Old street 1'));
    final places = app();
    await places.sync();
    await settle(places);
    offline = true;
    await change(places, home: 'New street 2');
    offline = false;
    calls.clear();
    await places.sync();
    await settle(places);
    expect((await store.load()).home, 'New street 2');
    expect(onServer(), ['Home: New street 2']);
    expect(calls.where((c) => c == 'POST'), hasLength(1));
  });

  test('started with no network, then changed: kept and sent', () async {
    server.add(row('plc_h', 'home', 'Home', 'Old street 1'));
    final first = app();
    await first.sync();
    await settle(first);
    first.reset();
    offline = true;
    final second = app();
    await second.sync();
    await change(second, home: 'New street 2');
    second.reset();
    offline = false;
    final third = app();
    await third.sync();
    await settle(third);
    expect(onServer(), ['Home: New street 2']);
    expect(await onPhone(), ['Home: New street 2']);
  });

  test('a new place, an edit and a removal wait together; what another '
      'phone changed in between stays', () async {
    server.addAll([
      row('plc_h', 'home', 'Home', 'Home street 1'),
      row('plc_1', 'other', 'Gym', 'Gym street 1', type: 'gym'),
      row('plc_2', 'other', 'Mall', 'Mall street 1', type: 'gym'),
      row('plc_3', 'other', 'School', 'School street 1', type: 'gym'),
    ]);
    final first = app();
    await first.sync();
    await settle(first);
    offline = true;
    await change(
      first,
      home: 'Home street 1',
      others: [
        other('plc_1', 'Gym', 'Gym street 9'),
        other('plc_3', 'School', 'School street 1'),
        other('place_new', 'Cafe', 'Cafe street 1'),
      ],
    );
    first.reset();

    // Another phone, meanwhile.
    server[0] = row('plc_h', 'home', 'Home', 'Home street 7');
    server[3] = row('plc_3', 'other', 'School', 'School street 7', type: 'gym');
    server.add(row('plc_4', 'other', 'Pool', 'Pool street 1', type: 'gym'));

    offline = false;
    final second = app();
    await second.sync();
    await settle(second);
    const all = [
      'Cafe: Cafe street 1',
      'Gym: Gym street 9',
      'Home: Home street 7',
      'Pool: Pool street 1',
      'School: School street 7',
    ];
    expect(onServer(), all);
    expect(await onPhone(), all);
  });

  test('the answer was lost but the server saved the place: '
      'it is not saved twice', () async {
    final first = app();
    await first.sync();
    await settle(first);
    answersLost = true;
    await change(first, others: [other('place_new', 'Cafe', 'Cafe street 1')]);
    first.reset();
    answersLost = false;
    final second = app();
    await second.sync();
    await settle(second);
    expect(onServer(), ['Cafe: Cafe street 1']);
    expect(await onPhone(), ['Cafe: Cafe street 1']);
  });

  test('the network drops after the first of two new places: '
      'both end up on the server, once', () async {
    final first = app();
    await first.sync();
    await settle(first);
    writesLeft = 1;
    await change(
      first,
      others: [
        other('place_a', 'Cafe', 'Cafe street 1'),
        other('place_b', 'Pool', 'Pool street 1'),
      ],
    );
    expect(onServer(), ['Cafe: Cafe street 1']);
    first.reset();
    offline = false;
    writesLeft = null;
    final second = app();
    await second.sync();
    await settle(second);
    expect(onServer(), ['Cafe: Cafe street 1', 'Pool: Pool street 1']);
    expect(await onPhone(), ['Cafe: Cafe street 1', 'Pool: Pool street 1']);
  });

  test('the network comes back while the app is open: sent by itself, '
      'once', () async {
    final places = app(retryAfter: const [Duration(milliseconds: 20)]);
    await places.sync();
    await settle(places);
    offline = true;
    await change(places, home: 'New street 2');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await settle(places);
    expect(server, isEmpty);
    offline = false;
    calls.clear();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await settle(places);
    expect(onServer(), ['Home: New street 2']);
    expect(calls, ['GET', 'POST']);
  });

  test('nothing waits: a failed read is not tried again by itself', () async {
    final places = app(retryAfter: const [Duration(milliseconds: 10)]);
    await places.sync();
    await settle(places);
    offline = true;
    calls.clear();
    await places.sync();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(calls, ['GET offline']);
  });

  test('sign-out while a change waits: it is not sent any more', () async {
    final places = app(retryAfter: const [Duration(milliseconds: 20)]);
    await places.sync();
    await settle(places);
    offline = true;
    await change(places, home: 'New street 2');
    places.reset();
    offline = false;
    calls.clear();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(calls, isEmpty);
  });

  group('the server refuses for good:', () {
    late List<String?> told;

    setUp(() {
      told = [];
      final before = ServerSavedPlaces.onRefused;
      ServerSavedPlaces.onRefused = ({removed}) => told.add(removed);
      addTearDown(() => ServerSavedPlaces.onRefused = before);
      server.addAll([
        row('plc_h', 'home', 'Home', 'Home street 1'),
        row('plc_1', 'other', 'Gym', 'Gym street 1', type: 'gym'),
      ]);
    });

    const asBefore = ['Gym: Gym street 1', 'Home: Home street 1'];

    Future<void> refused({
      String? home = 'Home street 1',
      required List<Map<String, String>> others,
      required String? saying,
    }) async {
      final first = app();
      await first.sync();
      await settle(first);
      offline = true;
      await change(first, home: home, others: others);
      first.reset();
      offline = false;
      refusal = json({'code': 'invalid_request', 'message': 'no'}, 400);
      final second = app();
      await second.sync();
      await settle(second);
      expect(told, [saying]);
      expect(await onPhone(), asBefore);
      expect(onServer(), asBefore);
      calls.clear();
      await second.sync();
      await settle(second);
      expect(calls, ['GET'], reason: 'not asked for again');
    }

    test('a changed home', () async {
      await refused(
        home: 'New street 2',
        others: [other('plc_1', 'Gym', 'Gym street 1')],
        saying: null,
      );
    });

    test('an edited place and a new one', () async {
      await refused(
        others: [
          other('plc_1', 'Gym', 'Gym street 9'),
          other('place_new', 'Cafe', 'Cafe street 1'),
        ],
        saying: null,
      );
    });

    test('a removal, with the name of the place', () async {
      await refused(others: const [], saying: 'Gym');
    });
  });

  test('not allowed right now (403): the change waits, nobody is told '
      'it failed', () async {
    var told = 0;
    final before = ServerSavedPlaces.onRefused;
    ServerSavedPlaces.onRefused = ({removed}) => told++;
    addTearDown(() => ServerSavedPlaces.onRefused = before);
    final places = app();
    await places.sync();
    await settle(places);
    refusal = json({'code': 'forbidden', 'message': 'no'}, 403);
    await change(places, home: 'New street 2');
    expect(told, 0);
    expect((await store.load()).home, 'New street 2');
    refusal = null;
    await places.sync();
    await settle(places);
    expect(onServer(), ['Home: New street 2']);
  });

  test('edited here, removed on another phone meanwhile: saved again '
      'and shown once', () async {
    server.add(row('plc_1', 'other', 'Gym', 'Gym street 1', type: 'gym'));
    final first = app();
    await first.sync();
    await settle(first);
    offline = true;
    await change(first, others: [other('plc_1', 'Gym', 'Gym street 9')]);
    first.reset();
    server.clear();
    offline = false;
    final second = app();
    await second.sync();
    await settle(second);
    expect(onServer(), ['Gym: Gym street 9']);
    expect(await onPhone(), ['Gym: Gym street 9']);
    expect((await store.load()).places.single['id'], startsWith('plc_new'));
  });
}
