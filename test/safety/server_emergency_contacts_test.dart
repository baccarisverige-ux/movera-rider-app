import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/emergency_contact.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// BASE B13 (contract v0.18.26 §47; owner 2026-11-04 "Yes, same as
/// drivers"): on live the rider's emergency contacts are kept on the server.
/// Before, the contract wire refused every contact change ("not on server").
void main() {
  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );
  late List<String> calls;
  late Map<String, dynamic> server;
  // How many reads fail before the line is back.
  late int failedReads;

  ContractContactsRemoteDataSource remote() => ContractContactsRemoteDataSource(
    ApiClient(
      client: MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.method == 'GET' && failedReads > 0) {
          failedReads--;
          throw http.ClientException('no line');
        }
        if (request.method == 'PUT') {
          server = {
            ...jsonDecode(request.body) as Map<String, dynamic>,
            'updatedAt': '2026-11-04T12:00:00Z',
          };
        }
        return http.Response(
          jsonEncode(server),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
      env: staging,
    ),
  );

  const sara = EmergencyContact(
    id: 'c1',
    userId: 'r1',
    name: 'Sara',
    phoneE164: '+46701234567',
    relationship: 'Family',
    isPrimary: true,
  );

  setUp(() {
    calls = [];
    failedReads = 0;
    SharedPreferences.setMockInitialValues({});
    server = {'items': <Object>[], 'updatedAt': null};
  });

  test(
    'the phone list is uploaded once, then the server list is read',
    () async {
      final r = remote();
      final first = await r.syncContacts([sara]);
      expect(first.single.name, 'Sara');
      expect(calls, [
        'GET /api/v1/rider/emergency-contacts',
        'PUT /api/v1/rider/emergency-contacts',
      ]);
      expect(server['items'], [
        {'name': 'Sara', 'phone': '+46701234567', 'relation': 'Family'},
      ]);
      calls.clear();
      final again = await r.syncContacts(const []);
      expect(again.single.phoneE164, '+46701234567');
      expect(calls, ['GET /api/v1/rider/emergency-contacts']);
    },
  );

  test('add and delete send the whole list', () async {
    final r = remote();
    await r.syncContacts(const []);
    await r.createContact(sara);
    expect((server['items'] as List).single['name'], 'Sara');
    await r.deleteContact('c1');
    expect(server['items'], isEmpty);
  });

  // W1-2: the list on the server is what Movera's team sees in an SOS. It is
  // replaced as a whole, so it is written only from a list that was read.
  group('the first read failed', () {
    const path = '/api/v1/rider/emergency-contacts';
    const sven = EmergencyContact(
      id: 'c2',
      userId: 'r1',
      name: 'Sven',
      phoneE164: '+46702222222',
      relationship: 'Friend',
    );

    Map<String, Object?> item(EmergencyContact c) => {
      'name': c.name,
      'phone': c.phoneE164,
      'relation': c.relationship,
    };
    List<Object?> names() => [
      for (final i in server['items'] as List) (i as Map)['name'],
    ];
    Iterable<String> puts() => calls.where((c) => c.startsWith('PUT'));

    /// The app opened with a bad line; the phone kept [sara] and [sven].
    Future<SafetyStore> opened({int failures = 1}) async {
      server = {
        'items': [item(sara), item(sven)],
        'updatedAt': '2026-12-01T10:00:00Z',
      };
      final local = PreferencesSafetyLocalDataSource(memoryOnly: true);
      final cache = await local.load();
      cache.contacts = [sara, sven];
      await local.save(cache);
      failedReads = failures;
      final store = SafetyStore(local: local, remote: remote());
      await store.load();
      expect(calls.where((c) => c == 'GET $path'), isNotEmpty);
      calls.clear();
      return store;
    }

    test('add reads the server list first and keeps it', () async {
      final store = await opened();
      await store.createContact(name: 'Anna', phone: '+46703333333');
      expect(names(), ['Sara', 'Sven', 'Anna']);
      expect(calls, ['GET $path', 'PUT $path']);
      // Read once: the next change is only the write.
      calls.clear();
      await store.deleteContact('c2');
      expect(names(), ['Sara', 'Anna']);
      expect(calls, ['PUT $path']);
    });

    test('change reads the server list first and keeps it', () async {
      final store = await opened();
      await store.updateContact(sven.copyWith(name: 'Sven B'));
      expect(names(), ['Sara', 'Sven B']);
    });

    test('delete reads the server list first and keeps the others', () async {
      final store = await opened();
      await store.deleteContact('c2');
      expect(names(), ['Sara']);
    });

    test('"primary" does not empty the list on the phone', () async {
      final store = await opened();
      await store.setPrimary('c2');
      expect(store.contacts.map((c) => c.name), ['Sara', 'Sven']);
    });

    test('still no line: nothing is sent and the change fails', () async {
      final store = await opened(failures: 100);
      await expectLater(
        store.createContact(name: 'Anna', phone: '+46703333333'),
        throwsA(isNot(isA<SafetyException>())),
      );
      await expectLater(
        store.updateContact(sven.copyWith(name: 'Sven B')),
        throwsA(anything),
      );
      await expectLater(store.deleteContact('c2'), throwsA(anything));
      expect(puts(), isEmpty);
      expect(names(), ['Sara', 'Sven']);
      expect(store.contacts.map((c) => c.name), ['Sara', 'Sven']);
    });

    test('a contact removed on another phone is saved, not lost', () async {
      final store = await opened();
      server['items'] = [item(sara)];
      await store.updateContact(sven.copyWith(name: 'Sven B'));
      expect(names(), ['Sara', 'Sven B']);
      expect(store.contacts.map((c) => c.name), ['Sara', 'Sven B']);
    });

    test('a number another phone added is not added twice', () async {
      final store = await opened();
      (server['items'] as List).add(
        item(sara.copyWith(name: 'Anna', phoneE164: '+46703333333')),
      );
      await expectLater(
        store.createContact(name: 'Anna', phone: '+46703333333'),
        throwsA(isA<SafetyException>()),
      );
      expect(puts(), isEmpty);
    });

    test('the server never had a list: the phone list goes up too', () async {
      final store = await opened();
      server = {'items': <Object>[], 'updatedAt': null};
      await store.createContact(name: 'Anna', phone: '+46703333333');
      expect(names(), ['Sara', 'Sven', 'Anna']);
    });
  });
}
