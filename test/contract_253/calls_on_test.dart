import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_sheet_bits.dart';
import 'package:movera_rider/features/calls/domain/trip_calls_on.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_on_way_card.dart';
import 'package:movera_rider/features/messages/presentation/chat_appbar.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract 0.18.252 (1), inAppCalls.callsOn (L-CALLS-HIDDEN): optional
/// TripProjection.callsOn, from the trip read, the trip stream and the
/// answer of an accept. false: the apps hide the call button on the ride
/// screens and at the top of the chat. Absent (an older server): as before.
const _driver = MatchedDriver(
  id: 'd1',
  firstName: 'Ali',
  rating: 4.9,
  tripCount: 120,
  vehicleMake: 'Volvo',
  vehicleModel: 'XC60',
  vehicleColor: 'Black',
  plate: 'ABC 123',
);

Map<String, Object?> _trip({Object? callsOn, String id = 'trp_c'}) => {
  'tripId': id,
  'status': 'driver_to_pickup',
  'version': 1,
  'sequence': 1,
  'updatedAt': '2026-12-23T09:00:01Z',
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'driver': {'driverId': 'drv_1', 'firstName': 'Ali'},
  'callsOn': ?callsOn,
};

void main() {
  setUp(TripCallsOn.clear);
  tearDown(TripCallsOn.clear);

  group('the trip\'s callsOn', () {
    test('false: off; true or absent (an older server): on', () {
      TripCallsOn.observe(_trip(callsOn: false));
      expect(TripCallsOn.isOn('trp_c'), isFalse);
      TripCallsOn.observe(_trip(callsOn: true));
      expect(TripCallsOn.isOn('trp_c'), isTrue);
      TripCallsOn.observe(_trip(callsOn: false));
      TripCallsOn.observe(_trip());
      expect(TripCallsOn.isOn('trp_c'), isTrue);
    });

    test('each trip its own; an unknown trip is on', () {
      TripCallsOn.observe(_trip(callsOn: false));
      expect(TripCallsOn.isOn('trp_other'), isTrue);
      expect(TripCallsOn.isOn(null), isTrue);
    });

    test('the trip read (RideProjection.toSnapshot)', () {
      RideProjection.toSnapshot(
        Map<String, dynamic>.from(_trip(callsOn: false)),
      );
      expect(TripCallsOn.isOn('trp_c'), isFalse);
    });

    test('the answer of an accept or any command (RideSession)', () {
      RideSession().observeProjection({'projection': _trip(callsOn: false)});
      expect(TripCallsOn.isOn('trp_c'), isFalse);
    });

    test('the trip stream (ApiRideRealtime)', () async {
      final streams = <StreamController<List<int>>>[];
      final rt = ApiRideRealtime(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
          client: MockClient.streaming((request, _) async {
            if (request.url.path.endsWith('/events')) {
              final lines = StreamController<List<int>>();
              streams.add(lines);
              return http.StreamedResponse(lines.stream, 200);
            }
            return http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(_trip(callsOn: false)))),
              200,
            );
          }),
        ),
        pollInterval: const Duration(milliseconds: 20),
        streamRetryWait: const Duration(milliseconds: 40),
      );
      addTearDown(() async {
        rt.dispose();
        for (final s in streams) {
          await s.close();
        }
      });
      final sub = rt.subscribe('trp_c').listen((_) {});
      addTearDown(sub.cancel);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(TripCallsOn.isOn('trp_c'), isFalse);
    });
  });

  group('the call buttons', () {
    Future<void> pump(WidgetTester tester, Widget child) async {
      L10n.use('en');
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      );
      await tester.pump();
    }

    final call = find.byKey(const ValueKey('waiting-call'));

    testWidgets('the on-the-way card: no call button without onCall', (
      tester,
    ) async {
      await pump(
        tester,
        DriverOnWayCard(driver: _driver, onOpenProfile: () {}, onCall: null),
      );
      expect(call, findsNothing);
      await pump(
        tester,
        DriverOnWayCard(driver: _driver, onOpenProfile: () {}, onCall: () {}),
      );
      expect(call, findsOneWidget);
    });

    testWidgets('the waiting card: no call button without onCall', (
      tester,
    ) async {
      await pump(
        tester,
        WaitingDriverCard(driver: _driver, onOpenProfile: () {}, onCall: null),
      );
      expect(call, findsNothing);
      await pump(
        tester,
        WaitingDriverCard(driver: _driver, onOpenProfile: () {}, onCall: () {}),
      );
      expect(call, findsOneWidget);
    });

    testWidgets('the chat: no call button at the top when calls are off', (
      tester,
    ) async {
      final chatCall = find.byKey(const ValueKey('chat-call'));
      await pump(tester, const ChatAppBar(driverName: 'Ali', showCall: false));
      expect(chatCall, findsNothing);
      await pump(tester, const ChatAppBar(driverName: 'Ali'));
      expect(chatCall, findsOneWidget);
    });
  });
}
