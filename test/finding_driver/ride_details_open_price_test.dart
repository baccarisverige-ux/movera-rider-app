// ORDER R1: an open Ride details sheet follows the price of the page behind
// it. The real restore, search page, ride page, feed and API client; only the
// HTTP answers are made here.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/api_ride_realtime.dart';
import 'package:movera_rider/core/realtime/realtime_connection.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

const staging = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

Map<String, Object?> sek(int m) => {'amountMinor': m, 'currency': 'SEK'};

/// `TripProjection` as movera-server sends it; booked at 259.
Map<String, Object?> trip(
  String id, {
  required int version,
  int fare = 25900,
  int off = 0,
  int raised = 0,
  String status = 'searching',
  Map<String, Object?>? driver,
}) => {
  'tripId': id,
  'kind': 'on_demand',
  'status': status,
  'version': version,
  'sequence': version,
  'categoryId': 'economy',
  'fare': sek(fare),
  'fareLines': [
    {'code': 'base', 'amount': sek(fare - raised)},
    if (raised > 0) {'code': 'rider_raise', 'amount': sek(raised)},
    if (off > 0)
      {
        'code': 'discount',
        'amount': sek(-off),
        'paidBy': 'movera',
        'label': 'Promotion',
      },
  ],
  'paymentMethod': 'cash',
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'stops': <Object>[],
  'driver': ?driver,
  'updatedAt': DateTime.utc(2027, 1, 1, 4, 0, version).toIso8601String(),
};

const annaWire = {'driverId': 'd1', 'firstName': 'Anna'};

RideSnapshot stored(
  String id, {
  int version = 2,
  RideStatus status = RideStatus.findingDriver,
  MatchedDriver? driver,
}) => RideSnapshot(
  status: status,
  savedAt: DateTime.now(),
  pickupAddress: 'Sergels torg',
  destinationAddress: 'Medborgarplatsen',
  pickupLat: 59.3326,
  pickupLng: 18.0649,
  destinationLat: 59.3143,
  destinationLng: 18.0735,
  rideType: 'Movera',
  categoryId: 'economy',
  price: 259,
  bookedFareMinor: 25900,
  currency: 'SEK',
  paymentMethod: 'Pay in car',
  paymentMethodId: 'cash',
  rideId: id,
  version: version,
  driver: driver,
);

/// The phone, the app on it and the server's trip ([now]).
class World {
  World(this.tester, this.now);
  final WidgetTester tester;
  Map<String, Object?> now;
  var reads = 0;
  var raises = 0;

  /// The raise gets no answer.
  var loseRaise = false;
  late final ApiRideRealtime feed;

  /// A cold start: [saved] is on the phone, the app's own restore opens it.
  /// [ownApi]: the same page on a controller whose commands reach this
  /// server too (the restored page's own controller uses the app's api).
  Future<void> coldStart(RideSnapshot saved, {bool ownApi = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final id = saved.rideId!;
    final api = ApiClient(
      env: staging,
      client: MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'GET' && path == '/api/v1/trips/$id') {
          reads++;
          return http.Response(
            jsonEncode(now),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' && path.endsWith('/raise-price')) {
          raises++;
          if (loseRaise) throw http.ClientException('no answer');
          now = trip(id, version: 3, fare: 30900, raised: 5000);
          return http.Response(
            jsonEncode(now),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          '{"code":"not_found"}',
          404,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final ride = AppScope.instance.ride..reset();
    feed = ApiRideRealtime(
      api: api,
      connection: RealtimeConnection(),
      onProjectionVersion: ride.observeProjectionVersion,
    );
    final before = AppScope.instance.rideRealtime;
    AppScope.instance.rideRealtime = feed;
    addTearDown(() {
      AppScope.instance.rideRealtime = before;
      AppScope.instance.ride.reset();
    });
    await RideSnapshotStore.save(saved);
    final page = await tester.runAsync(
      () => RideRestoreCoordinator(
        skipRestore: () => false,
        authRequired: () => false,
        authPreview: () => false,
        serverActiveTrip: () async => null,
      ).root(),
    );
    final shown = ownApi
        ? FindingDrivers(
            pickupAddress: saved.pickupAddress,
            destinationAddress: saved.destinationAddress,
            pickupPosition: LatLng(saved.pickupLat, saved.pickupLng),
            destinationPosition: LatLng(
              saved.destinationLat,
              saved.destinationLng,
            ),
            rideType: saved.rideType,
            price: saved.price,
            paymentMethod: saved.paymentMethod,
            paymentMethodId: saved.paymentMethodId,
            controller: FindingDriverController(realtime: feed, api: api),
          )
        : page;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => MaterialApp(home: shown),
      ),
    );
    await pump(2);
  }

  Future<void> pump(int seconds) async {
    for (var i = 0; i < seconds * 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  /// The server's trip changes and the app's own feed reads it.
  Future<void> server(Map<String, Object?> next) async {
    now = next;
    final had = reads;
    await pump(12); // one poll of the feed
    expect(reads, greaterThan(had), reason: 'the app read the trip again');
  }

  Future<void> openDetails() async {
    final menu = find.byKey(const ValueKey('search-more-menu'));
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await pump(1);
  }

  /// The "Price" row of Ride details, as the rider reads it.
  String priceRow() {
    final row = find.byKey(const ValueKey('ride-details-price'));
    expect(row, findsOneWidget);
    return tester
        .widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .where((t) => t.contains('kr'))
        .join('|')
        .replaceAll('\u00a0', ' ');
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    feed.dispose();
    await tester.pump(const Duration(seconds: 30));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    L10n.use('en');
  });

  /// Ride details open on 259; then the server's trip becomes [next].
  Future<String> openThen(
    WidgetTester tester,
    String id,
    Map<String, Object?> next,
  ) async {
    final w = World(tester, trip(id, version: 2));
    await w.coldStart(stored(id));
    await w.openDetails();
    expect(w.priceRow(), '259,00 kr');
    await w.server(next);
    final shown = w.priceRow();
    await w.close();
    return shown;
  }

  testWidgets('no change on the server: the open sheet keeps 259', (
    tester,
  ) async {
    expect(await openThen(tester, 'n1', trip('n1', version: 2)), '259,00 kr');
  });

  testWidgets('the trip goes to 309 while the sheet is open: 309', (
    tester,
  ) async {
    expect(
      await openThen(tester, 'n2', trip('n2', version: 3, fare: 30900)),
      '309,00 kr',
    );
  });

  testWidgets('a promotion of 20 comes while the sheet is open: 239', (
    tester,
  ) async {
    expect(
      await openThen(tester, 'n3', trip('n3', version: 3, off: 2000)),
      '239,00 kr',
    );
  });

  testWidgets('another car class with its price while the sheet is open: its '
      'price', (tester) async {
    expect(
      await openThen(tester, 'n4', {
        ...trip('n4', version: 3, fare: 39900),
        'categoryId': 'comfort',
      }),
      '399,00 kr',
    );
  });

  testWidgets('a driver accepts at a new price while the sheet is open: the '
      'sheet stays, with the new price', (tester) async {
    expect(
      await openThen(
        tester,
        'n5',
        trip(
          'n5',
          version: 3,
          fare: 30900,
          status: 'driver_to_pickup',
          driver: annaWire,
        ),
      ),
      '309,00 kr',
    );
  });

  testWidgets('a raise whose answer was lost, the sheet open when the server '
      'says 309: 309', (tester) async {
    final w = World(tester, trip('n7', version: 2))..loseRaise = true;
    await w.coldStart(stored('n7'), ownApi: true);
    final toggle = find.byKey(const ValueKey('raise-bid-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await w.pump(1);
    final step = find.byWidgetPredicate(
      (x) => x.key is ValueKey && '${x.key}'.contains('raise-bid-step-'),
    );
    await tester.tap(step.first);
    await w.pump(1);
    final confirm = find.byKey(const ValueKey('raise-bid-confirm'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await w.pump(1);
    expect(w.raises, greaterThan(0), reason: 'the raise was sent');
    await w.openDetails();
    expect(w.priceRow(), '259,00 kr', reason: 'nothing answered yet');
    await w.server(trip('n7', version: 3, fare: 30900, raised: 5000));
    final shown = w.priceRow();
    await w.close();
    expect(shown, '309,00 kr');
  });

  testWidgets('the sheet is only moved by the price: title, rows and buttons '
      'stay', (tester) async {
    final w = World(tester, trip('n6', version: 2));
    await w.coldStart(stored('n6'));
    await w.openDetails();
    List<String> words() => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(RideDetailsSheet),
            matching: find.byType(Text),
          ),
        )
        .map((t) => (t.data ?? t.textSpan!.toPlainText()))
        .toList();
    final before = words();
    await w.server(trip('n6', version: 3, fare: 30900));
    final after = words();
    await w.close();
    expect(after, [
      for (final text in before)
        text.contains('259') ? text.replaceFirst('259', '309') : text,
    ]);
  });

  /// The ride page, a driver on the way, Ride details open on 259; then the
  /// server's trip becomes [next]. What the sheet and the page behind say.
  Future<(String, String)> ridePageThen(
    WidgetTester tester,
    String id,
    Map<String, Object?> next,
  ) async {
    final w = World(
      tester,
      trip(id, version: 4, status: 'driver_to_pickup', driver: annaWire),
    );
    await w.coldStart(
      stored(
        id,
        version: 4,
        status: RideStatus.driverArriving,
        driver: const MatchedDriver(id: 'd1', firstName: 'Anna'),
      ),
    );
    await w.pump(3);
    final more = find.byKey(const ValueKey('waiting-more'));
    await tester.ensureVisible(more);
    await tester.tap(more);
    await w.pump(1);
    expect(w.priceRow(), '259,00 kr');
    await w.server(next);
    final open = w.priceRow();
    await tester.tap(find.byKey(const ValueKey('ride-details-close')));
    await w.pump(1);
    final behind = tester
        .widget<Text>(find.byKey(const ValueKey('here-trip-payment')))
        .data!
        .replaceAll('\u00a0', ' ');
    await w.close();
    return (open, behind);
  }

  for (final (id, status, fare, off, want) in [
    ('r1', 'driver_to_pickup', 25900, 0, '259,00 kr'),
    ('r2', 'driver_to_pickup', 30900, 0, '309,00 kr'),
    ('r3', 'driver_to_pickup', 25900, 2000, '239,00 kr'),
    ('r4', 'rider_onboard', 30900, 0, '309,00 kr'),
  ]) {
    testWidgets('ride page, the sheet open, then $status at $fare less $off: '
        'sheet and page say $want', (tester) async {
      final (open, behind) = await ridePageThen(
        tester,
        id,
        trip(
          id,
          version: 5,
          fare: fare,
          off: off,
          status: status,
          driver: annaWire,
        ),
      );
      expect(behind, contains(want));
      expect(open, want);
    });
  }
}
