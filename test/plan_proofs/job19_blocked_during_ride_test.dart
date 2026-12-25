import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/app.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/account_status/application/blocked_ride_watch.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/features/profile/data/synced_profile_repository.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/presentation/add_tip.dart';
import 'package:movera_rider/features/ride_complete/presentation/give_review.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan job 19, safety: a blocked rider keeps a ride that is going on the
/// screen (driver, chat, safety) until it has ended; then the blocked screen
/// shows. Today's server answers a blocked rider's ride reads as before and
/// says the block only in `GET /rider/profile`.
ApiClient _api(MockClientHandler handler) => ApiClient(
  env: const AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.staging.movera.example',
  ),
  client: MockClient(handler),
);

/// The profile read, as today's server answers it.
Future<void> _readProfile({required bool blocked}) => SyncedProfileRepository(
  api: _api(
    (_) async => http.Response(
      jsonEncode({
        'riderId': 'r1',
        'version': 1,
        'firstName': 'R',
        if (blocked) 'status': 'suspended',
        if (blocked) 'moderation': {'level': 'banned', 'reason': 'Unpaid fees'},
      }),
      200,
    ),
  ),
).hydrate();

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
    driver: const MatchedDriver(id: 'd1', firstName: 'Driver'),
    version: 12,
  ),
);

/// `GET /rider/trips/active` with [answer] as the server's reply.
Future<RideSnapshot?> Function() _active(MockClientHandler answer) =>
    ApiActiveTripRepository(
      api: _api(answer),
      onTrip: (trip) => AppScope.instance.ride.observeKind(trip),
    ).fetchActive;

http.Response _trip(String status, {String kind = 'live'}) => http.Response(
  jsonEncode({
    'tripId': 'trp_server',
    'kind': kind,
    'status': status,
    'version': 3,
    'pickup': {'lat': 59.3293, 'lng': 18.0686, 'address': 'A'},
    'dropoff': {'lat': 59.3326, 'lng': 18.0649, 'address': 'B'},
    'categoryId': 'movera',
    'fare': {'amountMinor': 25900, 'currency': 'SEK'},
    'createdAt': '2026-12-22T10:00:00Z',
    'updatedAt': '2026-12-22T10:00:00Z',
  }),
  200,
);

Future<void> _wait(WidgetTester tester, [int tenths = 10]) async {
  for (var i = 0; i < tenths; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _blockedScreen = find.byKey(const ValueKey('account-status-support'));

bool _rideCanBeTouched(WidgetTester tester) {
  final centre = tester.getCenter(find.byType(MaterialApp));
  return tester
      .hitTestOnBinding(centre)
      .path
      .map((e) => e.target)
      .contains(tester.renderObject(find.byType(WaitingForDriver)));
}

Future<void> _start(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MoveraApp());
  await _wait(tester);
}

/// The app goes away inside the test, so no timer outlives it.
Future<void> _close(WidgetTester tester) async {
  AppScope.instance.rideRealtime.cancelRide();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    RideSnapshotStore.rideLive.value = false;
    AppScope.instance.ride.reset();
    RideRestoreCoordinator.instance
      ..showing = RestoredSurface.home
      ..debugNewStart();
    RiderModeration.current.value = RiderModeration.none;
  });
  tearDown(() {
    BlockedRideWatch.debugRead = null;
    RiderModeration.current.value = RiderModeration.none;
  });

  for (final blocked in [false, true]) {
    testWidgets('a ride is going, rider blocked: $blocked: '
        'the ride can be seen and used', (tester) async {
      await _keepRide(RideStatus.tripInProgress);
      await _start(tester);
      expect(find.byType(WaitingForDriver), findsOneWidget, reason: 'setup');
      await _readProfile(blocked: blocked);
      await _wait(tester);
      expect(_blockedScreen, findsNothing);
      expect(_rideCanBeTouched(tester), isTrue);
      await _close(tester);
    });

    testWidgets('ride details, rider blocked: $blocked: no route or payment '
        'change while blocked, cancel stays', (tester) async {
      await _keepRide(RideStatus.driverArriving);
      await _start(tester);
      await _readProfile(blocked: blocked);
      await _wait(tester);
      final card = tester.widget<HereTripCard>(find.byType(HereTripCard));
      expect(card.onAddStop, blocked ? isNull : isNotNull);
      card.onMore();
      await _wait(tester);
      final sheet = tester.widget<RideDetailsSheet>(
        find.byType(RideDetailsSheet),
      );
      final off = blocked ? isNull : isNotNull;
      expect(sheet.onEditDestination, off);
      expect(sheet.onAddStop, off);
      expect(sheet.onChangePayment, off);
      if (blocked) {
        expect(sheet.onEditPickup, isNull);
        expect(sheet.onMovePickup, isNull);
      }
      expect(sheet.onCancelTrip, isNotNull);
      await _close(tester);
    });
  }

  for (final blocked in [false, true]) {
    testWidgets('the search for a driver, rider blocked: $blocked: '
        'no route or payment change while blocked, cancel stays', (
      tester,
    ) async {
      await _keepRide(RideStatus.findingDriver);
      await _start(tester);
      await _readProfile(blocked: blocked);
      await _wait(tester);
      expect(_blockedScreen, findsNothing);
      final off = blocked ? isNull : isNotNull;
      final card = tester.widget<SearchAddressCard>(
        find.byType(SearchAddressCard),
      );
      expect(card.onAddStop, off);
      card.onMenu();
      await _wait(tester);
      final sheet = tester.widget<RideDetailsSheet>(
        find.byType(RideDetailsSheet),
      );
      expect(sheet.onEditPickup, off);
      expect(sheet.onEditDestination, off);
      expect(sheet.onAddStop, off);
      expect(sheet.onChangePayment, off);
      expect(sheet.onCancelTrip, isNotNull);
      await _close(tester);
    });
  }

  testWidgets('the driver has arrived, blocked: "On my way" stays', (
    tester,
  ) async {
    await _keepRide(RideStatus.driverWaiting);
    await _start(tester);
    await _readProfile(blocked: true);
    await _wait(tester, 20);
    final onMyWay = find.byKey(const ValueKey('driver-arrived-on-way'));
    expect(onMyWay.hitTestable(), findsOneWidget);
    await tester.tap(onMyWay);
    await _wait(tester);
    expect(onMyWay, findsNothing);
    expect(_rideCanBeTouched(tester), isTrue);
    await _close(tester);
  });

  testWidgets('blocked before the app started: the kept ride opens', (
    tester,
  ) async {
    await _keepRide(RideStatus.tripInProgress);
    await _readProfile(blocked: true);
    await _start(tester);
    expect(_blockedScreen, findsNothing);
    expect(_rideCanBeTouched(tester), isTrue);
    await _close(tester);
  });

  testWidgets('the ride ends while blocked: then the blocked screen shows', (
    tester,
  ) async {
    await _keepRide(RideStatus.tripInProgress);
    await _start(tester);
    await _readProfile(blocked: true);
    await _wait(tester);
    expect(_blockedScreen, findsNothing);
    AppScope.instance.ride.restoreFromBackend(RideStatus.paymentFinalized);
    await _wait(tester);
    expect(_blockedScreen, findsOneWidget);
    // No rating and no tip step can be reached.
    await _wait(tester, 30);
    expect(_blockedScreen.hitTestable(), findsOneWidget);
    expect(find.byType(RideCompleted).hitTestable(), findsNothing);
    expect(find.byType(RideCompletedGiveReview).hitTestable(), findsNothing);
    expect(find.byType(RideCompletedAddTip).hitTestable(), findsNothing);
    await _close(tester);
  });

  testWidgets('blocked with no ride: the blocked screen, as before', (
    tester,
  ) async {
    await _start(tester);
    await _readProfile(blocked: true);
    await _wait(tester);
    expect(_blockedScreen, findsOneWidget);
    await _close(tester);
  });

  testWidgets('the ride cannot be read: not blocked for good, read again', (
    tester,
  ) async {
    var reads = 0;
    var up = false;
    BlockedRideWatch.debugRead = _active((_) async {
      reads++;
      return up ? http.Response('', 204) : throw http.ClientException('down');
    });
    await _start(tester);
    await _readProfile(blocked: true);
    await _wait(tester);
    expect(reads, greaterThan(0));
    expect(_blockedScreen, findsNothing);
    up = true;
    await _wait(tester, 100);
    expect(_blockedScreen, findsOneWidget);
    await _close(tester);
  });

  for (final kept in [RideStatus.tripInProgress, RideStatus.findingDriver]) {
    testWidgets('this phone still keeps a ride (${kept.name}), the server has '
        'none: the blocked screen', (tester) async {
      BlockedRideWatch.debugRead = _active((_) async => http.Response('', 204));
      await _keepRide(kept);
      await _start(tester);
      await _readProfile(blocked: true);
      await _wait(tester);
      expect(_blockedScreen, findsOneWidget);
      await _close(tester);
    });
  }

  testWidgets('this phone and the server have the ride: kept', (tester) async {
    BlockedRideWatch.debugRead = _active((_) async => _trip('in_trip'));
    await _keepRide(RideStatus.tripInProgress);
    await _start(tester);
    await _readProfile(blocked: true);
    await _wait(tester);
    expect(_blockedScreen, findsNothing);
    expect(_rideCanBeTouched(tester), isTrue);
    await _close(tester);
  });

  testWidgets('this phone keeps a ride, the server does not answer: kept', (
    tester,
  ) async {
    BlockedRideWatch.debugRead = _active(
      (_) async => throw http.ClientException('down'),
    );
    await _keepRide(RideStatus.tripInProgress);
    await _start(tester);
    await _readProfile(blocked: true);
    await _wait(tester, 30);
    expect(_blockedScreen, findsNothing);
    expect(_rideCanBeTouched(tester), isTrue);
    await _close(tester);
  });

  group('only the server has the ride:', () {
    Future<RideGoing> ask(WidgetTester tester, http.Response answer) async {
      BlockedRideWatch.debugRead = _active((_) async => answer);
      await _start(tester);
      await _readProfile(blocked: true);
      await _wait(tester);
      final shown = _blockedScreen.evaluate().isNotEmpty;
      await _close(tester);
      return shown ? RideGoing.no : RideGoing.yes;
    }

    testWidgets('on trip: kept', (t) async {
      expect(await ask(t, _trip('in_trip')), RideGoing.yes);
    });
    testWidgets('booked, driver not on the way: blocked', (t) async {
      expect(await ask(t, _trip('accepted', kind: 'scheduled')), RideGoing.no);
    });
    testWidgets('booked, driver on the way: kept', (t) async {
      expect(
        await ask(t, _trip('driver_to_pickup', kind: 'scheduled')),
        RideGoing.yes,
      );
    });
    testWidgets('the read is refused for the block: blocked', (t) async {
      final refused = http.Response(
        jsonEncode({
          'code': 'forbidden',
          'reason': 'account_suspended',
          'message': 'This account is suspended.',
          'requestId': 'q1',
          'retryable': false,
        }),
        403,
      );
      expect(await ask(t, refused), RideGoing.no);
    });
  });
}
