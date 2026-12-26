// The shared trip page, the rider's part (contract v0.18.325
// contract.json#shareTrip.ridePage; owner 2026-12-26 "Approved"): a link made
// with showsRoute shows for a time where a ride that ended early stopped. The
// server ends every link by itself, so at the ride's end the app sends no
// stop for such a link: it asks whether the link is still listed and keeps
// "Stop sharing" while it is.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/application/share_trip_actions.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/domain/trip_share.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_sheet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const _url = 'https://share.example.test/s/AbCdEfGhIjKlMnOpQrStUv';
const _sharePath = '/api/v1/rider/trips/t1/share';

/// A stand-in for the server's share and contact routes.
class _Server {
  final calls = <String>[];
  final bodies = <Object?>[];
  bool offline = false;
  final byKey = <String, Map<String, dynamic>>{};
  Map<String, dynamic> contacts = {'items': <Object>[], 'updatedAt': null};
  final links = <Map<String, dynamic>>[];
  bool deleteFails = false;

  Future<http.Response> answer(http.Request request) async {
    calls.add('${request.method} ${request.url.path}');
    if (offline) throw http.ClientException('test: no network');
    http.Response json(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );
    if (request.url.path.endsWith('/emergency-contacts')) {
      if (request.method == 'PUT') {
        contacts = {
          ...jsonDecode(request.body) as Map<String, dynamic>,
          'updatedAt': '2026-11-16T08:00:00Z',
        };
      }
      return json(contacts);
    }
    if (request.url.path == _sharePath) {
      if (request.method == 'POST') {
        final key = request.headers['idempotency-key'];
        bodies.add(jsonDecode(request.body));
        final replay = key == null ? null : byKey[key];
        if (replay != null) return json({...replay, 'url': _url}, 201);
        final link = {
          'shareId': 'sh_${links.length + 1}',
          'tripId': 't1',
          'createdAt': '2026-11-16T08:00:00Z',
          'expiresAt': '2099-01-01T00:00:00Z',
          'endsAtDropoff': true,
        };
        links.add(link);
        if (key != null) byKey[key] = link;
        return json({...link, 'url': _url}, 201);
      }
      if (request.method == 'DELETE') {
        if (deleteFails) {
          return json({'code': 'unavailable', 'message': 'no'}, 503);
        }
        links.clear();
        return http.Response('', 204);
      }
      return json({'items': links});
    }
    return json({'code': 'not_found', 'message': 'no'}, 404);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _Server server;
  late SafetyController safety;
  late List<String> shared;
  late PreferencesSafetyLocalDataSource local;

  SafetyController controllerOn(PreferencesSafetyLocalDataSource store) =>
      SafetyController(
        session: SafetyStore(
          local: store,
          remote: ContractContactsRemoteDataSource(
            ApiClient(client: MockClient(server.answer), env: _staging),
          ),
        ),
        emergency: EmergencyCallService(dialer: RecordingEmergencyDialer()),
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ServerFeatures.clear();
    server = _Server();
    shared = [];
    local = PreferencesSafetyLocalDataSource(memoryOnly: true);
    safety = controllerOn(local);
    SafetyController.sharedForTest = safety;
    ShareTripActions.sharer = (text) async => shared.add(text);
  });

  tearDown(() {
    SafetyController.sharedForTest = null;
    ShareTripActions.reset();
    ServerFeatures.clear();
  });

  Future<void> pumpSheet(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ShareTripSheet(rideId: 't1', controller: safety),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
  }

  /// The server's state after a normal end: no link is listed any more.
  void normalEnd() => server.links.clear();

  /// After an early end the link stays listed while its last view is shown.
  void earlyEnd() {}

  int stops() => server.calls.where((c) => c == 'DELETE $_sharePath').length;

  Future<void> shareAndEnd(void Function() end) async {
    await safety.load();
    expect(await safety.shareLink('t1'), _url);
    server.calls.clear();
    end();
  }

  test('the request says that the rider was told the route is shown', () async {
    await safety.load();
    await safety.shareLink('t1');
    expect(server.bodies, [
      {'showsRoute': true},
    ]);
  });

  for (final (name, hook) in [
    ('Book Now', SafetyController.stopShareForRideEnd),
    ('trip screen', SafetyController.dropShareForRideEnd),
  ]) {
    test('$name, early end: no stop is sent and the link stays while the '
        'server lists it', () async {
      await shareAndEnd(earlyEnd);
      await hook('t1');
      expect(server.calls, ['GET $_sharePath']);
      expect(safety.shareFor('t1')?.isActive, isTrue);
      expect(safety.shareEndedFor('t1'), isFalse);
      expect((await local.load()).shares['t1']?.isActive, isTrue);
      // The time is over: the next question drops it.
      server.links.clear();
      await hook('t1');
      expect(stops(), 0);
      expect(safety.shareFor('t1'), isNull);
      expect(safety.shareEndedFor('t1'), isTrue);
      expect((await local.load()).shares.containsKey('t1'), isFalse);
    });

    test('$name, normal end: no stop is sent and the link leaves the '
        'phone', () async {
      await shareAndEnd(normalEnd);
      await hook('t1');
      expect(server.calls, ['GET $_sharePath']);
      expect(safety.shareFor('t1'), isNull);
      expect(safety.shareEndedFor('t1'), isTrue);
      expect((await local.load()).shares.containsKey('t1'), isFalse);
    });

    test('$name, no network at the end: the link is kept, never called '
        'ended', () async {
      await shareAndEnd(normalEnd);
      server.offline = true;
      await hook('t1');
      expect(stops(), 0);
      expect(safety.shareFor('t1')?.isActive, isTrue);
      expect(safety.shareEndedFor('t1'), isFalse);
    });

    test(
      '$name: the mark is still there after the app started again',
      () async {
        await shareAndEnd(earlyEnd);
        safety = controllerOn(local);
        SafetyController.sharedForTest = safety;
        await safety.load();
        server.calls.clear();
        await hook('t1');
        expect(server.calls, ['GET $_sharePath']);
        expect(safety.shareFor('t1')?.isActive, isTrue);
      },
    );
  }

  test('both hooks at once: no stop, the link stays', () async {
    await shareAndEnd(earlyEnd);
    await Future.wait([
      SafetyController.stopShareForRideEnd('t1'),
      SafetyController.dropShareForRideEnd('t1'),
    ]);
    expect(stops(), 0);
    expect(safety.shareFor('t1')?.isActive, isTrue);
  });

  testWidgets('no network at the end: the sheet asks again when it opens', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await shareAndEnd(normalEnd);
      server.offline = true;
      await SafetyController.stopShareForRideEnd('t1');
      server.offline = false;
    });
    await pumpSheet(tester);
    await tap(tester, find.byType(ShareTripSheet));
    expect(find.byKey(const ValueKey('share-trip-ended')), findsOneWidget);
    expect(find.byKey(const ValueKey('share-trip-stop')), findsNothing);
    expect(safety.shareFor('t1')?.url, isNull);
  });

  testWidgets('the last view: Stop sharing sends the stop and the link is '
      'gone', (tester) async {
    await tester.runAsync(() async {
      await shareAndEnd(earlyEnd);
      await SafetyController.stopShareForRideEnd('t1');
    });
    await pumpSheet(tester);
    expect(find.byKey(const ValueKey('share-trip-ended')), findsNothing);
    await tap(tester, find.byKey(const ValueKey('share-trip-stop')));
    expect(stops(), 1);
    expect(server.links, isEmpty);
    expect(safety.shareFor('t1')?.isActive, isNot(isTrue));
    expect(safety.shareFor('t1')?.url, isNull);
    expect(find.byKey(const ValueKey('share-trip-stop')), findsNothing);
  });

  test('a link from an older app, without the mark, is stopped at the end as '
      'before', () async {
    await local.load();
    await local.save(
      SafetyCache(
        shares: {
          't1': TripShare(
            shareId: 'sh_1',
            rideId: 't1',
            userId: '',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
            url: _url,
            isActive: true,
          ),
        },
      ),
    );
    await safety.load();
    server.calls.clear();
    await SafetyController.stopShareForRideEnd('t1');
    expect(server.calls, ['DELETE $_sharePath']);
    expect(safety.shareFor('t1'), isNull);
    expect((await local.load()).shares.containsKey('t1'), isFalse);
  });
}
