import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/home/data/home_repository.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/emergency_contacts_page.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_sheet.dart';
import 'package:movera_rider/features/saved_places/data/server_saved_places.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _contactsFull =
    'You have reached the limit for emergency contacts. Remove one to add '
    'another.';
const _linksFull =
    'This ride already has 3 live links. Stop sharing one to make a new one.';
const _placesFull =
    'You have reached the limit for saved places. Remove one to add another.';

/// Answers as movera-server: the admin's number per country, refused past it
/// (`countryLimits`, `shareTrip.limits.maxActivePerTrip`).
class _Server {
  int maxContacts = 10;
  int maxPlaces = 2;
  List<Object?> contacts = [];
  final places = <Map<String, dynamic>>[];
  int placePosts = 0;

  late final api = ApiClient(
    client: MockClient(_answer),
    env: const AppEnv(
      flavor: AppFlavor.staging,
      apiBaseUrl: 'https://api.example.test',
    ),
  );

  http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  http.Response _refuse(int status, String code, String reason) => _json({
    'code': code,
    'reason': reason,
    'message': 'At most 99.',
    'requestId': 'r',
    'retryable': false,
  }, status);

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    final body = request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    if (path.endsWith('/rider/emergency-contacts')) {
      if (request.method == 'PUT') {
        final items = body['items'] as List<Object?>;
        if (items.length > maxContacts) {
          return _refuse(400, 'invalid_request', 'too_many_contacts');
        }
        contacts = items;
      }
      return _json({'items': contacts, 'updatedAt': '2026-12-22T08:00:00Z'});
    }
    if (path.endsWith('/share')) {
      if (request.method == 'POST') {
        return _refuse(409, 'invalid_transition', 'too_many_shares');
      }
      return _json({'items': const <Object?>[]});
    }
    if (path.endsWith('/rider/places')) {
      if (request.method == 'POST') {
        placePosts++;
        if (places.length >= maxPlaces) {
          return _refuse(409, 'conflict', 'too_many_places');
        }
        final row = {...body, 'placeId': 'plc_${places.length + 1}'};
        places.add(row);
        return _json(row, 201);
      }
      return _json({'items': places, 'nextCursor': null});
    }
    if (path.contains('/rider/places/') && request.method == 'DELETE') {
      places.removeWhere((p) => p['placeId'] == path.split('/').last);
      return http.Response('', 204);
    }
    return _json({'code': 'not_found', 'message': 'no'}, 404);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _Server server;
  late SafetyController safety;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      ServerSavedPlaces.uploadedKey: '1',
    });
    L10n.use('en');
    AppScope.instance;
    server = _Server();
    safety = SafetyController(
      session: SafetyStore(
        local: PreferencesSafetyLocalDataSource(memoryOnly: true),
        remote: ContractContactsRemoteDataSource(server.api),
      ),
      emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
    );
    SafetyController.sharedForTest = safety;
  });
  tearDown(() => SafetyController.sharedForTest = null);

  Future<void> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: moveraNavigatorKey,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> add(int i) => safety.addContact(
    name: 'Contact $i',
    phone: '07017406${(10 + i).toString().padLeft(2, '0')}',
  );

  group('LIVE-21, emergency contacts:', () {
    test('the server takes 10: the app does not stop at 5', () async {
      await safety.load();
      for (var i = 0; i < 10; i++) {
        await add(i);
      }
      expect(safety.contacts, hasLength(10));
      expect(server.contacts, hasLength(10));
    });

    test('over the limit: the reason, and the list as it was', () async {
      server.maxContacts = 3;
      await safety.load();
      for (var i = 0; i < 3; i++) {
        await add(i);
      }
      await expectLater(add(3), throwsA(anything));
      expect(safety.error, _contactsFull);
      expect(safety.contacts, hasLength(3));
    });

    testWidgets('the page with 5 contacts: one more can be added', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await safety.load();
        for (var i = 0; i < 5; i++) {
          await add(i);
        }
      });
      await show(tester, EmergencyContactsPage(controller: safety));
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNotNull);
      expect(find.text('Maximum 5 contacts'), findsNothing);
    });
  });

  testWidgets('LIVE-22, a fourth live link: the reason', (tester) async {
    await show(
      tester,
      Scaffold(
        body: ShareTripSheet(rideId: 't1', controller: safety),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('share-trip-with')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text(_linksFull), findsOneWidget);
    expect(find.text(L10n.current.tripSharingFailed), findsNothing);
  });

  group('LIVE-23, saved places:', () {
    final store = HomeAddressRepository();

    Future<ServerSavedPlaces> full() async {
      final sync = ServerSavedPlaces(api: server.api);
      addTearDown(sync.reset);
      server.places.addAll([
        for (final i in [1, 2])
          {
            'placeId': 'plc_$i',
            'kind': 'other',
            'type': 'gym',
            'label': 'Place $i',
            'place': {'address': 'Street $i'},
          },
      ]);
      await sync.sync();
      return sync;
    }

    Future<void> settle(ServerSavedPlaces sync) async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
        await sync.idle;
      }
    }

    Future<void> savePlace(String address, {String? home}) async {
      final before = await store.load();
      await store.save(
        HomeAddressSnapshot(
          home: home ?? before.home,
          work: before.work,
          recent: before.recent,
          places: [
            ...before.places,
            {'id': 'new', 'title': 'Gym', 'type': 'gym', 'address': address},
          ],
          categories: before.categories,
        ),
      );
    }

    testWidgets('over the limit: the rider reads why, the place is not shown '
        'as saved, and it is not sent again', (tester) async {
      await show(tester, const Scaffold(body: Text('home')));
      await tester.runAsync(() async {
        final sync = await full();
        await savePlace('Street 3');
        await settle(sync);
        final phone = await store.load();
        expect(
          [for (final p in phone.places) p['address']],
          ['Street 1', 'Street 2'],
        );
        expect(server.placePosts, 1);
      });
      await tester.pump();
      expect(find.text(_placesFull), findsOneWidget);
    });

    testWidgets('after one is removed the next is saved', (tester) async {
      await show(tester, const Scaffold(body: Text('home')));
      await tester.runAsync(() async {
        final sync = await full();
        await savePlace('Street 3');
        await settle(sync);
        final phone = await store.load();
        await store.save(
          HomeAddressSnapshot(
            home: phone.home,
            work: phone.work,
            recent: phone.recent,
            places: [phone.places.first],
            categories: phone.categories,
          ),
        );
        await settle(sync);
        await savePlace('Street 4');
        await settle(sync);
      });
      expect(
        [for (final p in server.places) (p['place'] as Map)['address']],
        ['Street 1', 'Street 4'],
      );
    });
  });
}
