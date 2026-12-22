import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/api_saved_cards_store.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/profile_payment_defaults_repository.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';

/// Payment screens D-1 (P2b foundations, Fable P2 ruling 2026-12-16): the
/// default payment method PER PROFILE (personal | business) from
/// `GET / PUT /rider/payment-defaults`, behind ONE interface; an older server
/// (404) or no answer keeps today's single default with no error; a default
/// that can no longer be used (removed or expired card, method switched off)
/// falls back to Apple Pay (iOS) / Google Pay (Android) when offered, else
/// Pay in car, and the fallback is written back with PUT. Saved cards come
/// from `GET /rider/cards` (delete with `DELETE /rider/cards/{id}`) behind the
/// existing SavedCardsStore, only while the zone offers card.
final _now = DateTime.utc(2026, 12, 16, 12);

const _visa = SavedCard(
  id: 'pm_visa',
  brand: 'visa',
  last4: '4242',
  expMonth: 12,
  expYear: 2030,
  holder: '',
);
const _oldCard = SavedCard(
  id: 'pm_old',
  brand: 'mastercard',
  last4: '4444',
  expMonth: 11,
  expYear: 2026,
  holder: '',
);

/// The server's two defaults, by hand; null = an older server (404).
class _Server implements ProfilePaymentDefaultsRepository {
  _Server([this.defaults]);

  ProfilePaymentDefaults? defaults;
  Object? loadError;
  Object? saveError;
  final puts = <String>[];

  @override
  Future<ProfilePaymentDefaults?> load() async {
    final e = loadError;
    if (e != null) throw e;
    return defaults;
  }

  @override
  Future<ProfilePaymentDefaults> save(
    RideProfileKind profile,
    PaymentDefault value, {
    String? zoneId,
  }) async {
    puts.add('${profile.name} ${value.method} ${value.paymentMethodId}');
    final e = saveError;
    if (e != null) throw e;
    final d = defaults ?? const ProfilePaymentDefaults();
    return defaults = profile == RideProfileKind.personal
        ? ProfilePaymentDefaults(personal: value, business: d.business)
        : ProfilePaymentDefaults(personal: d.personal, business: value);
  }
}

ProfilePaymentDefaultController _controller(
  _Server server, {
  String? legacy = 'cash',
  Map<String, String> offer = const {
    'cash': 'available',
    'card': 'available',
    'apple_pay': 'available',
    'google_pay': 'available',
  },
  List<SavedCard>? cards = const [_visa, _oldCard],
  TargetPlatform platform = TargetPlatform.iOS,
  MemoryDefaultPaymentStore? legacyStore,
  bool configUnreadable = false,
}) => ProfilePaymentDefaultController(
  repository: server,
  legacy: legacyStore ?? MemoryDefaultPaymentStore(legacy),
  offer: (method) async => configUnreadable
      ? MethodOffer.unknown
      : switch (offer[method]) {
          'available' => MethodOffer.available,
          'coming_soon' => MethodOffer.comingSoon,
          _ => MethodOffer.off,
        },
  cards: () async => cards,
  platform: () => platform,
  clock: () => _now,
);

const _cash = PaymentDefault(method: 'cash');
PaymentDefault _card(String id) =>
    PaymentDefault(method: 'card', paymentMethodId: id);

void main() {
  group('per-profile default', () {
    test('two profiles keep their own default', () async {
      final server = _Server(
        ProfilePaymentDefaults(personal: _cash, business: _card('pm_visa')),
      );
      final c = _controller(server);
      expect(await c.defaultFor(RideProfileKind.personal), _cash);
      expect(await c.defaultFor(RideProfileKind.business), _card('pm_visa'));
      expect(server.puts, isEmpty);
      await c.setDefault(RideProfileKind.personal, _card('pm_visa'));
      expect(server.puts, ['personal card pm_visa']);
      expect(await c.defaultFor(RideProfileKind.business), _card('pm_visa'));
      expect(server.defaults!.business, _card('pm_visa'));
    });

    test(
      'an older server (404): today\'s single default, no error, no PUT',
      () async {
        // An older server: no GET route and no PUT route.
        final server = _Server()
          ..saveError = const ApiError(
            code: 'not_found',
            message: 'No route',
            statusCode: 404,
          );
        final c = _controller(server, legacy: 'apple');
        expect(
          await c.defaultFor(RideProfileKind.business),
          const PaymentDefault(method: 'apple_pay'),
        );
        expect(server.puts, isEmpty);
        // Setting on an older server keeps today's single default (no error).
        final legacy = MemoryDefaultPaymentStore('cash');
        await _controller(
          server,
          legacyStore: legacy,
        ).setDefault(RideProfileKind.personal, _card('pm_visa'));
        expect(legacy.value, 'card:pm_visa');
      },
    );

    test(
      'server unreachable: today\'s single default, no error, no PUT',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(personal: _card('pm_visa')),
        )..loadError = const ApiError(code: 'unavailable', message: 'offline');
        final c = _controller(server, legacy: 'cash');
        expect(await c.defaultFor(RideProfileKind.personal), _cash);
        expect(server.puts, isEmpty);
      },
    );

    test('no default for the profile yet: today\'s single default', () async {
      final server = _Server(ProfilePaymentDefaults(personal: _cash));
      final c = _controller(server, legacy: 'card:pm_visa');
      expect(await c.defaultFor(RideProfileKind.business), _card('pm_visa'));
      expect(server.puts, isEmpty);
    });
  });

  group('fallback + write-back', () {
    test('a removed card → Apple Pay on iOS, written back', () async {
      final server = _Server(
        ProfilePaymentDefaults(business: _card('pm_gone')),
      );
      final c = _controller(server);
      expect(
        await c.defaultFor(RideProfileKind.business),
        const PaymentDefault(method: 'apple_pay'),
      );
      expect(server.puts, ['business apple_pay null']);
    });

    test('an expired card → Google Pay on Android, written back', () async {
      final server = _Server(ProfilePaymentDefaults(personal: _card('pm_old')));
      final c = _controller(server, platform: TargetPlatform.android);
      expect(
        await c.defaultFor(RideProfileKind.personal),
        const PaymentDefault(method: 'google_pay'),
      );
      expect(server.puts, ['personal google_pay null']);
    });

    test(
      'Fable D-1 fix 4: apple_pay default + a zone without Apple Pay → Pay in car HERE, NO PUT',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(
            personal: const PaymentDefault(method: 'apple_pay'),
          ),
        );
        final c = _controller(
          server,
          offer: const {'cash': 'available', 'card': 'available'},
        );
        expect(await c.defaultFor(RideProfileKind.personal), _cash);
        expect(server.puts, isEmpty);
        expect(
          server.defaults!.personal,
          const PaymentDefault(method: 'apple_pay'),
        );
      },
    );

    test(
      'coming soon here is not usable here either; Pay in car, NO PUT',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(business: _card('pm_visa')),
        );
        final c = _controller(
          server,
          offer: const {'cash': 'available', 'card': 'coming_soon'},
          platform: TargetPlatform.android,
        );
        expect(await c.defaultFor(RideProfileKind.business), _cash);
        expect(server.puts, isEmpty);
      },
    );

    test(
      'Apple Pay on an Android phone is not usable there (and Google Pay on iOS)',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(
            personal: const PaymentDefault(method: 'apple_pay'),
            business: const PaymentDefault(method: 'google_pay'),
          ),
        );
        expect(
          await _controller(
            server,
            platform: TargetPlatform.android,
          ).defaultFor(RideProfileKind.personal),
          const PaymentDefault(method: 'google_pay'),
        );
        expect(
          await _controller(server).defaultFor(RideProfileKind.business),
          const PaymentDefault(method: 'apple_pay'),
        );
        // Fable D-1 fix 3: for THIS phone only; never written back, so the
        // other phone keeps its Apple Pay / Google Pay default.
        expect(server.puts, isEmpty);
        expect(
          server.defaults!.personal,
          const PaymentDefault(method: 'apple_pay'),
        );
        expect(
          server.defaults!.business,
          const PaymentDefault(method: 'google_pay'),
        );
      },
    );

    test(
      'Fable D-1 fix 2: config not readable + a card default → the fallback for now, NO PUT',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(personal: _card('pm_visa')),
        );
        final c = _controller(server, configUnreadable: true);
        expect(await c.defaultFor(RideProfileKind.personal), _cash);
        expect(server.puts, isEmpty);
        expect(server.defaults!.personal, _card('pm_visa'));
      },
    );

    test(
      'Fable D-1 fix 4: card default + zone config loaded with card OFF (e.g. cash-only country) → fallback, NO PUT, the server default stays',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(personal: _card('pm_visa')),
        );
        final c = _controller(
          server,
          offer: const {'cash': 'available', 'apple_pay': 'available'},
        );
        expect(
          await c.defaultFor(RideProfileKind.personal),
          const PaymentDefault(method: 'apple_pay'),
        );
        expect(server.puts, isEmpty);
        expect(server.defaults!.personal, _card('pm_visa'));
      },
    );

    test(
      'no profile default yet and today\'s single default is unusable: fallback, nothing written',
      () async {
        final server = _Server(const ProfilePaymentDefaults());
        final c = _controller(server, legacy: 'card:pm_gone');
        expect(
          await c.defaultFor(RideProfileKind.business),
          const PaymentDefault(method: 'apple_pay'),
        );
        expect(server.puts, isEmpty);
      },
    );

    test(
      'a failed write-back is no error: the fallback still answers',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(personal: _card('pm_gone')),
        )..saveError = const ApiError(code: 'unavailable', message: 'offline');
        final c = _controller(server);
        expect(
          await c.defaultFor(RideProfileKind.personal),
          const PaymentDefault(method: 'apple_pay'),
        );
      },
    );

    test(
      'cards that could not be read: a card default falls back for now but is NOT overwritten',
      () async {
        final server = _Server(
          ProfilePaymentDefaults(personal: _card('pm_visa')),
        );
        final c = _controller(server, cards: null);
        expect(
          await c.defaultFor(RideProfileKind.personal),
          const PaymentDefault(method: 'apple_pay'),
        );
        expect(server.puts, isEmpty);
      },
    );
  });

  group('PaymentDefault ↔ the app\'s brand', () {
    test('cash, apple, google_pay and card:<id> both ways', () {
      expect(_cash.brand, 'cash');
      expect(const PaymentDefault(method: 'apple_pay').brand, 'apple');
      expect(const PaymentDefault(method: 'google_pay').brand, 'google_pay');
      expect(_card('pm_visa').brand, 'card:pm_visa');
      expect(
        PaymentDefault.fromBrand('apple'),
        const PaymentDefault(method: 'apple_pay'),
      );
      expect(PaymentDefault.fromBrand('card:pm_visa'), _card('pm_visa'));
      expect(PaymentDefault.fromBrand('cash'), _cash);
      expect(PaymentDefault.fromBrand(null), _cash);
    });
  });

  group('HTTP', () {
    late List<http.Request> seen;
    late http.Response Function(http.Request) answer;
    ApiClient api() => ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient((request) async {
        seen.add(request);
        return answer(request);
      }),
    );
    http.Response json(int status, Object body) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );
    setUp(() => seen = []);

    test('GET reads both profiles; 404 is an older server (null)', () async {
      answer = (_) => json(200, {
        'personal': {
          'method': 'card',
          'paymentMethodId': 'pm_visa',
          'updatedAt': '2026-12-16T12:00:00Z',
        },
        'business': null,
      });
      final repo = ApiProfilePaymentDefaultsRepository(api: api());
      final d = (await repo.load())!;
      expect(d.personal, _card('pm_visa'));
      expect(d.business, isNull);
      expect(seen.single.url.path, '/api/v1/rider/payment-defaults');
      answer = (_) => json(404, {'code': 'not_found', 'message': 'No route'});
      expect(await repo.load(), isNull);
    });

    test('PUT sends profile, method and the card id only for a card', () async {
      answer = (_) => json(200, {'personal': null, 'business': null});
      final repo = ApiProfilePaymentDefaultsRepository(api: api());
      await repo.save(RideProfileKind.business, _card('pm_visa'));
      await repo.save(RideProfileKind.personal, _cash);
      expect(seen.map((r) => r.method), ['PUT', 'PUT']);
      expect(jsonDecode(seen[0].body), {
        'profile': 'business',
        'method': 'card',
        'paymentMethodId': 'pm_visa',
      });
      expect(jsonDecode(seen[1].body), {
        'profile': 'personal',
        'method': 'cash',
      });
    });

    test(
      'saved cards: GET /rider/cards while the zone offers card; card off → no rows, no call',
      () async {
        answer = (_) => json(200, {
          'cards': [
            {
              'paymentMethodId': 'pm_visa',
              'brand': 'visa',
              'last4': '4242',
              'expMonth': 12,
              'expYear': 2030,
              'createdAt': '2026-12-16T12:00:00Z',
            },
          ],
        });
        var offered = true;
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => offered,
        );
        final cards = await store.read();
        expect(cards.single.id, 'pm_visa');
        expect(cards.single.displayName, 'Visa •••• 4242');
        expect(seen.single.url.path, '/api/v1/rider/cards');
        offered = false;
        seen.clear();
        expect(await store.read(), isEmpty);
        expect(seen, isEmpty);
      },
    );

    test(
      'saved cards: server down → no rows and no error (Pay in car stays)',
      () async {
        answer = (_) => throw const SocketLikeError();
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        expect(await store.read(), isEmpty);
        answer = (_) => json(503, {'code': 'unavailable', 'message': 'down'});
        expect(await store.read(), isEmpty);
      },
    );

    test(
      'saved cards: removing one sends DELETE /rider/cards/{id}; adding is not here (D-3)',
      () async {
        answer = (r) => r.method == 'GET'
            ? json(200, {
                'cards': [
                  {
                    'paymentMethodId': 'pm_visa',
                    'brand': 'visa',
                    'last4': '4242',
                    'expMonth': 12,
                    'expYear': 2030,
                  },
                  {
                    'paymentMethodId': 'pm_old',
                    'brand': 'mastercard',
                    'last4': '4444',
                    'expMonth': 11,
                    'expYear': 2026,
                  },
                ],
              })
            : http.Response('', 204);
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        final cards = await store.read();
        await store.write(cards.where((c) => c.id != 'pm_old').toList());
        expect(seen.last.method, 'DELETE');
        expect(seen.last.url.path, '/api/v1/rider/cards/pm_old');
        await expectLater(
          store.write([...cards, _oldCard.copyWithId('pm_new')]),
          throwsUnsupportedError,
        );
      },
    );
  });

  group('saved cards: a delete can never widen (Fable D-1 fix 1)', () {
    late List<http.Request> seen;
    late http.Response Function(http.Request) answer;
    ApiClient api() => ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient((request) async {
        seen.add(request);
        return answer(request);
      }),
    );
    final twoCards = jsonEncode({
      'cards': [
        {
          'paymentMethodId': 'pm_a',
          'brand': 'visa',
          'last4': '1111',
          'expMonth': 12,
          'expYear': 2030,
        },
        {
          'paymentMethodId': 'pm_b',
          'brand': 'visa',
          'last4': '2222',
          'expMonth': 12,
          'expYear': 2030,
        },
      ],
    });
    var readFails = false;
    var deleteFails = false;
    setUp(() {
      seen = [];
      readFails = false;
      deleteFails = false;
      answer = (r) {
        if (r.method == 'GET') {
          if (readFails) throw const SocketLikeError();
          return http.Response(
            twoCards,
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (deleteFails) {
          return http.Response(
            jsonEncode({
              'code': 'conflict',
              'message': 'held',
              'reason': 'card_in_use',
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('', 204);
      };
    });
    List<http.Request> deletes() =>
        seen.where((r) => r.method == 'DELETE').toList();

    test(
      'no successful read yet: a write is refused, nothing deleted',
      () async {
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        await expectLater(
          store.write(const []),
          throwsA(isA<SavedCardsWriteRefused>()),
        );
        expect(deletes(), isEmpty);
      },
    );

    test(
      'read ok → read fails → remove(A): nothing deleted, the failure is reported',
      () async {
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        final controller = SavedCardsController(store: store);
        await controller.load();
        expect(controller.list().map((c) => c.id), ['pm_a', 'pm_b']);
        readFails = true;
        await controller.load();
        expect(controller.list(), isEmpty);
        // The store still knows A and B, but its last read failed.
        await expectLater(
          store.write(const []),
          throwsA(isA<SavedCardsWriteRefused>()),
        );
        await controller.remove('pm_a');
        expect(deletes(), isEmpty);
      },
    );

    test('read ok → remove(A) deletes exactly A', () async {
      final store = ApiSavedCardsStore(
        api: api(),
        cardOffered: () async => true,
      );
      final controller = SavedCardsController(store: store);
      await controller.load();
      await controller.remove('pm_a');
      expect(deletes().map((r) => r.url.path), ['/api/v1/rider/cards/pm_a']);
      expect(controller.list().map((c) => c.id), ['pm_b']);
    });

    test(
      'DELETE fails: the store keeps the card and the error is surfaced',
      () async {
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        final cards = await store.read();
        deleteFails = true;
        await expectLater(
          store.write(cards.where((c) => c.id != 'pm_a').toList()),
          throwsA(isA<ApiError>()),
        );
        // Still known: a retry deletes A again, never B.
        deleteFails = false;
        await store.write(cards.where((c) => c.id != 'pm_a').toList());
        expect(deletes().map((r) => r.url.path), [
          '/api/v1/rider/cards/pm_a',
          '/api/v1/rider/cards/pm_a',
        ]);
      },
    );

    test(
      'controller: DELETE fails → its list still shows A and the error reaches the caller',
      () async {
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        final controller = SavedCardsController(store: store);
        await controller.load();
        var notified = 0;
        controller.addListener(() => notified++);
        deleteFails = true;
        await expectLater(controller.remove('pm_a'), throwsA(isA<ApiError>()));
        expect(controller.list().map((c) => c.id), ['pm_a', 'pm_b']);
        expect(notified, greaterThan(0));
      },
    );

    test(
      'a write that would drop two cards is refused (one delete per call)',
      () async {
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        await store.read();
        await expectLater(
          store.write(const []),
          throwsA(isA<SavedCardsWriteRefused>()),
        );
        expect(deletes(), isEmpty);
      },
    );

    test(
      'a card the server lists without month / year is kept, not expired',
      () async {
        answer = (_) => http.Response(
          jsonEncode({
            'cards': [
              {'paymentMethodId': 'pm_n', 'brand': 'visa', 'last4': '3333'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
        final store = ApiSavedCardsStore(
          api: api(),
          cardOffered: () async => true,
        );
        final card = (await store.read()).single;
        expect(card.id, 'pm_n');
        expect(card.expiredAt(_now), isFalse);
      },
    );
  });

  test(
    'D-2 (lastReadOk): a FAILED card read never writes a card default back (unread ≠ removed)',
    () async {
      var fail = false;
      final api = ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((r) async {
          if (fail) throw const SocketLikeError();
          return http.Response(
            jsonEncode({
              'cards': [
                {
                  'paymentMethodId': 'pm_visa',
                  'brand': 'visa',
                  'last4': '4242',
                  'expMonth': 12,
                  'expYear': 2030,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final store = ApiSavedCardsStore(api: api, cardOffered: () async => true);
      final cards = SavedCardsController(store: store);
      final server = _Server(
        ProfilePaymentDefaults(personal: _card('pm_visa')),
      );
      final c = ProfilePaymentDefaultController(
        repository: server,
        legacy: MemoryDefaultPaymentStore('cash'),
        offer: (method) async => MethodOffer.available,
        cards: () => cardsForDefaults(cards, store),
        platform: () => TargetPlatform.iOS,
        clock: () => _now,
      );
      expect(await c.defaultFor(RideProfileKind.personal), _card('pm_visa'));
      fail = true;
      expect(
        await c.defaultFor(RideProfileKind.personal),
        const PaymentDefault(method: 'apple_pay'),
      );
      expect(store.lastReadOk, isFalse);
      expect(server.puts, isEmpty);
      expect(server.defaults!.personal, _card('pm_visa'));
    },
  );

  test('SavedCard.expired: end of the expiry month', () {
    expect(_oldCard.expiredAt(_now), isTrue);
    expect(_visa.expiredAt(_now), isFalse);
    expect(
      const SavedCard(
        id: 'x',
        brand: 'visa',
        last4: '1',
        expMonth: 12,
        expYear: 2026,
        holder: '',
      ).expiredAt(_now),
      isFalse,
    );
  });
}

/// A transport failure (as a lost network gives).
class SocketLikeError implements Exception {
  const SocketLikeError();
}

extension on SavedCard {
  SavedCard copyWithId(String id) => SavedCard(
    id: id,
    brand: brand,
    last4: last4,
    expMonth: expMonth,
    expYear: expYear,
    holder: holder,
  );
}
