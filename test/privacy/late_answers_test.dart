import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/notifications/application/notifications_controller.dart';
import 'package:movera_rider/features/notifications/data/notifications_repository.dart';
import 'package:movera_rider/features/payments/data/api_payment_method_repository.dart';
import 'package:movera_rider/features/promotions/application/rider_promotion_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/saved_places/application/saved_places_controller.dart';
import 'package:movera_rider/features/saved_places/data/server_saved_places.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// L-LATE-ANSWERS-ALL (session A 22:54): for each list the sign-out
/// clears, an answer asked BEFORE the sign-out must not be written AFTER
/// it (the next person on the phone would see it), and two reads at once
/// of the same rider must keep working.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('payment default', () {
    test('a default that lands after the sign-out is not the next '
        'rider\'s', () async {
      final server = _HeldServer();
      final methods = ApiPaymentMethodRepository(api: server.api());
      final read = methods.read();
      await server.asked(1);
      methods.clearLocal(); // the sign-out
      server.answer(0, {'defaultMethodId': 'card:pm_rider1'});
      await read;
      // Rider 2's own read fails: the last known default is shown.
      final next = methods.read();
      await server.asked(2);
      server.fail(1);
      expect(await next, isNull);
    });

    test('a methods list that lands after the sign-out is not the next '
        'rider\'s', () async {
      final server = _HeldServer();
      final methods = ApiPaymentMethodRepository(api: server.api());
      final list = methods.listMethods();
      await server.asked(1);
      methods.clearLocal(); // the sign-out
      server.answer(0, {'defaultMethodId': 'card:pm_rider1', 'items': []});
      await list;
      final next = methods.read();
      await server.asked(2);
      server.fail(1);
      expect(await next, isNull);
    });

    test('two reads at once, no sign-out: the default shows', () async {
      final server = _HeldServer();
      final methods = ApiPaymentMethodRepository(api: server.api());
      final first = methods.read();
      final second = methods.read();
      await server.asked(2);
      server.answer(0, {'defaultMethodId': 'card:pm_rider1'});
      expect(await first, 'card:pm_rider1');
      server.answer(1, {'defaultMethodId': 'card:pm_rider1'});
      expect(await second, 'card:pm_rider1');
    });
  });

  group('notifications', () {
    Map<String, dynamic> page() => {
      'items': [
        {
          'notificationId': 'ntf_rider1',
          'kind': 'refund',
          'title': 'Rider 1: your refund',
          'body': '50,00 kr',
          'at': '2026-12-22T20:00:00Z',
        },
      ],
    };

    test('a list that lands after the sign-out is dropped', () async {
      final store = NotificationsRepository();
      final answer = Completer<Map<String, dynamic>>();
      final feed = NotificationsController(
        store: store,
        fetch: (_) => answer.future,
      );
      final read = feed.refreshFromServer();
      store.clear(); // the sign-out
      answer.complete(page());
      await read;
      expect(feed.feed(), isEmpty);
    });

    test('two reads at once, no sign-out: the list shows', () async {
      final store = NotificationsRepository();
      final answers = [
        Completer<Map<String, dynamic>>(),
        Completer<Map<String, dynamic>>(),
      ];
      var asked = 0;
      final feed = NotificationsController(
        store: store,
        fetch: (_) => answers[asked++].future,
      );
      final first = feed.refreshFromServer();
      final second = feed.refreshFromServer();
      answers[0].complete(page());
      await first;
      expect(feed.feed().map((n) => n.messageId), ['ntf_rider1']);
      answers[1].complete(page());
      await second;
      expect(feed.feed().map((n) => n.messageId), ['ntf_rider1']);
    });
  });

  group('promotions', () {
    final promotion = {
      'id': 'p1',
      'title': 'Rider 1: 20% off',
      'percentOff': 20,
      'ridesLeft': 3,
      'ridesTotal': 3,
      'endsAt': '2099-11-30T23:59:00Z',
    };

    test('an answer that lands after the sign-out is dropped', () async {
      final server = _HeldServer();
      final promotions = RiderPromotionController(server.api(AppFlavor.demo));
      final read = promotions.refresh();
      await server.asked(1);
      promotions.value = null; // the sign-out (UserDataWipe.resetInMemory)
      server.answer(0, {'promotion': promotion});
      await read;
      expect(promotions.value, isNull);
    });

    test('two reads at once, no sign-out: the promotion shows', () async {
      final server = _HeldServer();
      final promotions = RiderPromotionController(server.api(AppFlavor.demo));
      final first = promotions.refresh();
      final second = promotions.refresh();
      await server.asked(2);
      server.answer(0, {'promotion': promotion});
      await first;
      expect(promotions.value?.id, 'p1');
      server.answer(1, {'promotion': promotion});
      await second;
      expect(promotions.value?.id, 'p1');
    });
  });

  group('reservations', () {
    Map<String, Object?> page() => {
      'items': [
        {
          'tripId': 'trp_rider1',
          'kind': 'scheduled',
          'status': 'requested',
          'version': 1,
          'categoryId': 'economy',
          'scheduledAt': '2099-11-05T08:00:00Z',
          'createdAt': '2099-11-05T05:00:00Z',
          'pickup': {'address': 'Sergels torg', 'lat': 59.33, 'lng': 18.06},
          'dropoff': {'address': 'Odenplan', 'lat': 59.34, 'lng': 18.05},
          'stops': <Object>[],
          'fare': {'amountMinor': 24200, 'currency': 'SEK'},
          'paymentMethod': 'cash',
        },
      ],
      'nextCursor': null,
    };

    test('an answer that lands after the sign-out is dropped', () async {
      final server = _HeldServer();
      final rides = ApiReservationRepository(api: server.api());
      final read = rides.hydrate();
      await server.asked(1);
      rides.clearLocal(); // the sign-out
      server.answer(0, page());
      await read;
      expect(rides.cached, isEmpty);
    });

    test('one ride read that lands after the sign-out is dropped', () async {
      final server = _HeldServer();
      final rides = ApiReservationRepository(api: server.api());
      final read = rides.getReservation('trp_rider1');
      await server.asked(1);
      rides.clearLocal(); // the sign-out
      server.answer(
        0,
        (page()['items']! as List).first as Map<String, Object?>,
      );
      await read;
      expect(rides.cached, isEmpty);
    });

    test('two reads at once, no sign-out: the rides show', () async {
      final server = _HeldServer();
      final rides = ApiReservationRepository(api: server.api());
      final first = rides.hydrate();
      final second = rides.hydrate();
      await server.asked(2);
      server.answer(0, page());
      await first;
      expect(rides.cached.map((r) => r.reservationId), ['trp_rider1']);
      server.answer(1, page());
      await second;
      expect(rides.cached.map((r) => r.reservationId), ['trp_rider1']);
    });
  });

  group('saved places, server sync', () {
    Map<String, Object?> places() => {
      'items': [
        {
          'placeId': 'plc_rider1',
          'label': 'Home',
          'kind': 'home',
          'place': {'address': 'Rider 1 street 1'},
          'createdAt': '2026-11-04T12:00:00Z',
          'updatedAt': '2026-11-04T12:00:00Z',
        },
      ],
    };

    setUp(
      () => SharedPreferences.setMockInitialValues({
        ServerSavedPlaces.uploadedKey: '1',
      }),
    );

    test('an answer that lands after the sign-out is not stored', () async {
      final server = _HeldServer(answerAtOnce: {'/healthz': {}});
      final sync = ServerSavedPlaces(api: server.api());
      final read = sync.sync();
      await server.asked(1);
      sync.reset(); // the sign-out
      server.answer(0, places());
      await read;
      expect((await HomeAddressRepository().load()).home, isNull);
    });

    test('no sign-out: the places are stored', () async {
      final server = _HeldServer(answerAtOnce: {'/healthz': {}});
      final sync = ServerSavedPlaces(api: server.api());
      final read = sync.sync();
      await server.asked(1);
      server.answer(0, places());
      await read;
      expect((await HomeAddressRepository().load()).home, 'Rider 1 street 1');
    });
  });

  group('saved places, sync at a sign-out (H, L-PLACES-PUSH-GAP)', () {
    Map<String, Object?> place(String id, String address) => {
      'placeId': id,
      'label': address,
      'kind': 'other',
      'type': 'mall',
      'place': {'address': address},
      'createdAt': '2026-11-04T12:00:00Z',
      'updatedAt': '2026-11-04T12:00:00Z',
    };

    setUp(
      () => SharedPreferences.setMockInitialValues({
        ServerSavedPlaces.uploadedKey: '1',
      }),
    );

    test('H: a sign-out during the phone read before the save', () async {
      final server = _HeldServer(
        answerAtOnce: {
          '/healthz': {},
          '/api/v1/rider/places': {
            'items': [
              {
                'placeId': 'plc_home',
                'label': 'Home',
                'kind': 'home',
                'place': {'address': 'Rider 1 street 1'},
                'createdAt': '2026-11-04T12:00:00Z',
                'updatedAt': '2026-11-04T12:00:00Z',
              },
            ],
          },
        },
      );
      final store = _GatedStore();
      final sync = ServerSavedPlaces(api: server.api(), store: store);
      store.gate = Completer<void>();
      final pull = sync.sync();
      await store.waiting;
      sync.reset(); // the sign-out, while the phone is read
      store.gate!.complete();
      store.gate = null;
      await pull;
      expect((await HomeAddressRepository().load()).home, isNull);
    });

    test('L 3b: the first upload does not start after the sign-out', () async {
      SharedPreferences.setMockInitialValues({}); // never uploaded
      final sent = <String>[];
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) {
          if (request.url.path != '/healthz') {
            sent.add('${request.method} ${request.url.path}');
          }
          return Future.value(_HeldServer._json({'items': []}));
        }),
      );
      final store = _GatedStore();
      await store.save(HomeAddressSnapshot(home: 'Rider 1 street 1'));
      final sync = ServerSavedPlaces(api: api, store: store);
      store.gateAfterRead = Completer<void>();
      final pull = sync.sync();
      await store.waiting; // rider 1's places are read
      sync.reset(); // the sign-out (the next rider may sign in now)
      store.gateAfterRead!.complete();
      store.gateAfterRead = null;
      await pull;
      expect(sent, isEmpty);
    });

    test('a push under way stops at the sign-out', () async {
      final sent = <String>[];
      final held = <Completer<http.Response>>[];
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) {
          final line = '${request.method} ${request.url.path}';
          if (request.method == 'GET') {
            return Future.value(
              _HeldServer._json(
                request.url.path == '/healthz'
                    ? {}
                    : {
                        'items': [
                          place('plc_a', 'Rider 1 place A'),
                          place('plc_b', 'Rider 1 place B'),
                        ],
                      },
              ),
            );
          }
          sent.add(line);
          if (held.isNotEmpty) {
            // Only the first request is held; any later one answers at once.
            return Future.value(
              _HeldServer._json(place('plc_new', 'Rider 1 new place')),
            );
          }
          final answer = Completer<http.Response>();
          held.add(answer);
          return answer.future;
        }),
      );
      final store = HomeAddressRepository();
      final sync = ServerSavedPlaces(api: api, store: store);
      await sync.sync();
      // Rider 1 removes both places and adds one: two DELETEs, one POST.
      await store.save(
        HomeAddressSnapshot(
          places: [
            {
              'id': 'place_new',
              'title': 'Rider 1 new',
              'type': 'mall',
              'address': 'Rider 1 new place',
            },
          ],
        ),
      );
      while (held.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      sync.reset(); // the sign-out, while the first DELETE is out
      await store.save(HomeAddressSnapshot()); // the wipe empties the phone
      held.first.complete(_HeldServer._json({}));
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      await sync.idle;
      expect(sent, ['DELETE /api/v1/rider/places/plc_a']);
      expect((await store.load()).places, isEmpty);
    });
  });

  group('saved places, in memory', () {
    test('a phone read that lands after the sign-out is dropped', () async {
      SharedPreferences.setMockInitialValues({
        'movera_home_address': 'Rider 1 street 1',
      });
      final store = _HeldStore();
      final places = SavedPlacesController(store: store);
      final read = places.hydrate();
      places.clearLocal(); // the sign-out
      await store.release(0);
      await read;
      expect(places.shortcuts(), isEmpty);
    });

    test('two reads at once, no sign-out: the places show', () async {
      SharedPreferences.setMockInitialValues({
        'movera_home_address': 'Rider 1 street 1',
      });
      final store = _HeldStore();
      final places = SavedPlacesController(store: store);
      final first = places.hydrate();
      final second = places.hydrate();
      await store.release(0);
      await first;
      expect(places.shortcuts(), isNotEmpty);
      await store.release(1);
      await second;
      expect(places.shortcuts(), isNotEmpty);
    });
  });
}

/// A server whose answers come only when the test says so (paths in
/// [answerAtOnce] answer at once).
class _HeldServer {
  _HeldServer({this.answerAtOnce = const {}});

  final Map<String, Map<String, Object?>> answerAtOnce;
  final _held = <Completer<http.Response>>[];
  final _asked = StreamController<int>.broadcast();

  ApiClient api([AppFlavor flavor = AppFlavor.staging]) => ApiClient(
    env: AppEnv(flavor: flavor, apiBaseUrl: 'https://x.invalid'),
    client: MockClient((request) {
      final now = answerAtOnce[request.url.path];
      if (now != null) return Future.value(_json(now));
      final held = Completer<http.Response>();
      _held.add(held);
      _asked.add(_held.length);
      return held.future;
    }),
  );

  /// Completes when [count] requests are held.
  Future<void> asked(int count) async {
    while (_held.length < count) {
      await _asked.stream.first.timeout(const Duration(seconds: 5));
    }
  }

  void fail(int i) =>
      _held[i].complete(http.Response('{"code":"server_error"}', 500));

  void answer(int i, Map<String, Object?> body) =>
      _held[i].complete(_json(body));

  static http.Response _json(Map<String, Object?> body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json'},
  );
}

/// The phone's saved places, read only when the test says so.
class _HeldStore extends HomeAddressRepository {
  final _gates = <Completer<void>>[];

  Future<void> release(int i) async {
    while (_gates.length <= i) {
      await Future<void>.delayed(Duration.zero);
    }
    _gates[i].complete();
  }

  @override
  Future<HomeAddressSnapshot> load() async {
    final gate = Completer<void>();
    _gates.add(gate);
    await gate.future;
    return super.load();
  }
}

/// The phone's saved places; a load waits while [gate] is set.
class _GatedStore extends HomeAddressRepository {
  Completer<void>? gate;
  final _waiting = Completer<void>();

  /// Completes when a load waits at the gate.
  Future<void> get waiting => _waiting.future;

  /// Like [gate], but the load waits after it has read the phone.
  Completer<void>? gateAfterRead;

  @override
  Future<HomeAddressSnapshot> load() async {
    final gate = this.gate;
    if (gate != null) {
      if (!_waiting.isCompleted) _waiting.complete();
      await gate.future;
    }
    final read = await super.load();
    final after = gateAfterRead;
    if (after != null) {
      if (!_waiting.isCompleted) _waiting.complete();
      await after.future;
    }
    return read;
  }
}
