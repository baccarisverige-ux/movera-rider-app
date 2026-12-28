// One tap on a ride's Payment row = one Payment page, also on a slow
// network: later taps do nothing while the first is on its way, the row
// shows a small ring until the page opens, and after the page is closed a
// tap opens it again. The real screens with the app's own wiring.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/app.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/observability/observability.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
// ignore: unused_import (its loadLibrary is used)
import 'package:movera_rider/features/payments/presentation/ride_payment_switch.dart'
    deferred as pay_switch;
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../price_updated/shots.dart' show useBlankMaps;

const _storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
const _slow = Duration(seconds: 1);

/// The app's own server calls, by path, as they are answered.
class _Calls implements LoggerSink {
  final paths = <String>[];

  @override
  void log(
    TelemetryLevel level,
    String event, {
    Map<String, Object?> extra = const {},
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (event == 'api.GET') paths.add('${extra['path']}');
  }
}

final _page = find.byKey(
  const ValueKey('payment-screen-page'),
  skipOffstage: false,
);
final _row = find.byKey(const ValueKey('ride-details-payment'));
final _ring = find.byKey(const ValueKey('ride-details-row-opening'));
final _arrow = find.descendant(
  of: _row,
  matching: find.byIcon(Icons.chevron_right_rounded),
);

Future<void> _wait(WidgetTester tester, [int tenths = 10]) async {
  for (var i = 0; i < tenths; i++) {
    // The switch's library is loaded outside the test's own clock.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _keepRide(RideStatus status) => RideSnapshotStore.save(
  RideSnapshot(
    status: status,
    savedAt: DateTime.now(),
    pickupAddress: 'A',
    destinationAddress: 'B',
    pickupLat: 59.3293,
    pickupLng: 18.0686,
    destinationLat: 59.3326,
    destinationLng: 18.0649,
    rideType: 'Movera',
    price: 259,
    paymentMethod: 'Cash',
    rideId: 'trp_going',
    driver: status == RideStatus.findingDriver
        ? null
        : const MatchedDriver(id: 'd1', firstName: 'Driver'),
    version: 12,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    // The library's one load belongs to the file, not to the first test's
    // clock (a later test would wait for it for ever).
    await pay_switch.loadLibrary();
  });

  late _Calls calls;
  late int cardReads;
  void countCards() => cardReads++;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    useBlankMaps();
    RideSnapshotStore.epoch = 0;
    RideSnapshotStore.rideLive.value = false;
    AppScope.instance.ride.reset();
    RideRestoreCoordinator.instance
      ..showing = RestoredSurface.home
      ..debugNewStart();
    RiderModeration.current.value = RiderModeration.none;
    Observability.configure(loggerSink: calls = _Calls());
    AppScope.instance.savedCards.addListener(countCards);
  });
  tearDown(() {
    AppScope.instance.savedCards.removeListener(countCards);
    Observability.reset();
  });

  /// From now on every call of the app takes [_slow] (its session is read
  /// slowly); the counts start at 0.
  void slowNetwork(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_storage, (call) async {
      if (call.method == 'read' && (call.arguments as Map)['key'] != null) {
        if ((call.arguments as Map)['key'] == 'movera_session') {
          await Future<void>.delayed(_slow);
          return jsonEncode({'access': 'a', 'refresh': 'r'});
        }
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_storage, null));
    calls.paths.clear();
    cardReads = 0;
  }

  int tripReads() => calls.paths
      .where((p) => RegExp(r'/(rides|trips)/trp_\w+$').hasMatch(p))
      .length;

  Future<void> closePage(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('payment-screen-close')).last);
    await _wait(tester, 6);
  }

  for (final (name, status) in [
    ('searching', RideStatus.findingDriver),
    ('driver on the way', RideStatus.driverArriving),
  ]) {
    group('$name:', () {
      Future<void> details(WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _keepRide(status);
        await tester.pumpWidget(const MoveraApp());
        await _wait(tester);
        if (status == RideStatus.findingDriver) {
          tester
              .widget<SearchAddressCard>(find.byType(SearchAddressCard))
              .onMenu();
        } else {
          tester.widget<HereTripCard>(find.byType(HereTripCard)).onMore();
        }
        await _wait(tester);
        expect(_arrow, findsOneWidget, reason: 'setup');
        if (status == RideStatus.driverArriving) {
          // The demo feed reads this ride once when it opens, in real time:
          // on a busy machine that read came after the counts were set to 0
          // and stood there as a second read of the tap.
          for (var i = 0; i < 200 && tripReads() == 0; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump();
          }
          expect(tripReads(), 1, reason: 'setup: the opened ride is read');
        }
        slowNetwork(tester);
      }

      Future<void> leave(WidgetTester tester) async {
        AppScope.instance.rideRealtime.cancelRide();
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
      }

      testWidgets('4 quick taps: 1 page, 1 set of calls; closed, a new tap '
          'opens it again', (tester) async {
        await details(tester);
        for (var i = 0; i < 4; i++) {
          await tester.tap(_row);
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(_page, findsNothing, reason: 'setup: the network is slow');
        await _wait(tester, 40);
        final pages = _page.evaluate().length;
        final reads = (tripReads(), cardReads);
        debugPrint('$name: pages=$pages trip+card reads=$reads');
        expect(pages, 1);
        expect(reads, (1, 1));
        await closePage(tester);
        expect(_page, findsNothing);
        expect(_ring, findsNothing);
        await tester.tap(_row);
        await _wait(tester, 40);
        expect(_page, findsOneWidget);
        await closePage(tester);
        await leave(tester);
      });

      testWidgets('the ring stands in the place of the arrow until the page '
          'opens; nothing moves', (tester) async {
        await details(tester);
        final before = (tester.getRect(_row), tester.getRect(_arrow));
        await tester.tap(_row);
        await tester.pump();
        expect(_ring, findsOneWidget);
        expect(_arrow, findsNothing);
        expect((tester.getRect(_row), tester.getRect(_ring)), before);
        await _wait(tester, 40);
        expect(_page, findsOneWidget);
        expect(
          find.byKey(
            const ValueKey('ride-details-row-opening'),
            skipOffstage: false,
          ),
          findsNothing,
        );
        await closePage(tester);
        expect(tester.getRect(_arrow), before.$2);
        await leave(tester);
      });

      testWidgets('the sheet closed meanwhile: no page; opened again it has '
          'no ring and a tap opens the page', (tester) async {
        await details(tester);
        await tester.tap(_row);
        await tester.pump();
        expect(_ring, findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('ride-details-close')));
        await _wait(tester, 6);
        expect(find.byType(RideDetailsSheet), findsNothing);
        if (status == RideStatus.findingDriver) {
          tester
              .widget<SearchAddressCard>(find.byType(SearchAddressCard))
              .onMenu();
        } else {
          tester.widget<HereTripCard>(find.byType(HereTripCard)).onMore();
        }
        await tester.pump();
        // The first opening is still being read.
        expect(_ring, findsNothing);
        await _wait(tester, 3);
        await tester.tap(_row);
        await tester.pump();
        expect(_ring, findsOneWidget);
        await _wait(tester, 40);
        expect(_page, findsOneWidget);
        await closePage(tester);
        await leave(tester);
      });
    });
  }

  testWidgets('a booked ride: 4 quick taps: 1 page, 1 set of calls; closed, '
      'a new tap opens it again', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final at = DateTime.now().add(const Duration(days: 1));
    final reservations = ReservationController(
      store: ApiReservationRepository(
        api: ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://api.example.test',
          ),
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'items': [
                  {
                    'tripId': 'trp_9',
                    'kind': 'scheduled',
                    'status': 'requested',
                    'version': 1,
                    'categoryId': 'economy',
                    'scheduledAt': at.toUtc().toIso8601String(),
                    'createdAt': DateTime.now().toUtc().toIso8601String(),
                    'pickup': {'lat': 59.3293, 'lng': 18.0686, 'address': 'A'},
                    'dropoff': {'lat': 59.3326, 'lng': 18.0649, 'address': 'B'},
                    'stops': <Object>[],
                    'fare': {'amountMinor': 7930, 'currency': 'SEK'},
                    'paymentMethod': 'cash',
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(reservations.hydrate);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SelectRide(
          pickupAddress: 'A',
          pickupAlreadyConfirmed: true,
          destinationAddress: 'B',
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: const LatLng(59.3326, 18.0649),
          reservations: reservations,
          initialScheduledFor: at,
          initialPaymentMethod: 'cash',
          editingReservationId: 'trp_9',
        ),
      ),
    );
    await _wait(tester, 20);
    slowNetwork(tester);
    final row = find.byKey(const ValueKey('select-ride-payment'));
    final arrow = find.byKey(const ValueKey('select-ride-pay-arrow'));
    final ring = find.byKey(const ValueKey('select-ride-pay-opening'));
    final place = tester.getRect(arrow);
    for (var i = 0; i < 4; i++) {
      await tester.tap(row);
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(_page, findsNothing, reason: 'setup: the network is slow');
    expect(tester.getRect(ring), place);
    expect(arrow, findsNothing);
    await _wait(tester, 40);
    final pages = _page.evaluate().length;
    final reads = (tripReads(), cardReads);
    debugPrint('booked: pages=$pages trip+card reads=$reads');
    expect(pages, 1);
    expect(reads, (1, 1));
    await closePage(tester);
    expect(_page, findsNothing);
    expect(tester.getRect(arrow), place);
    await tester.tap(row);
    await _wait(tester, 40);
    expect(_page, findsOneWidget);
    await closePage(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
