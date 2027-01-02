import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/booking/application/booking_controller.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/ride_booking/application/trip_route_line.dart';
import 'package:movera_rider/features/ride_booking/data/active_trip_repositories.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../trip_price/trip_price_world.dart';

class _Quotes implements QuoteRepository {
  _Quotes(this.minor);
  final int minor;

  @override
  Future<RideQuote> quote({
    required String rideType,
    required int distanceMeters,
    int? durationSeconds,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
  }) async => RideQuote(
    id: 'quote-$rideType-$destination',
    rideType: rideType,
    totalMinor: minor,
    currency: 'SEK',
    expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    signedPayload: 'signature',
  );
}

/// movera-server: one live ride per rider; the first POST makes the ride,
/// the answers are lost while [lost]; a second booking is refused.
class Server {
  Server(this.id, {this.made = const {}});
  final String id;

  /// What the ride on the server has besides what was booked.
  final Map<String, Object?> made;
  String? madeWith;
  bool lost = false;
  Map<String, Object?>? ride;
  final posts = <Map<String, dynamic>>[];

  final calls = <String>[];

  Future<http.Response> call(http.Request r) async {
    calls.add('${r.method} ${r.url.path}');
    if (r.method == 'POST' && r.url.path == '/api/v1/trips') {
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      posts.add(body);
      final key = r.headers['idempotency-key'] ?? r.headers['Idempotency-Key'];
      if (ride != null && key != madeWith) {
        return http.Response(
          jsonEncode({
            'code': 'conflict',
            'message': 'You already have a ride going.',
            'retryable': false,
            'reason': 'active_trip_exists',
          }),
          409,
        );
      }
      madeWith = key;
      ride ??= {
        ...serverTrip(id, version: 2),
        'pickup': body['pickup'],
        'dropoff': body['dropoff'],
        'stops': body['stops'] ?? <Object>[],
        ...made,
      };
      if (lost) throw http.ClientException('connection closed');
      return http.Response(jsonEncode(ride), 201);
    }
    if (lost) throw http.ClientException('no line');
    if (r.url.path == '/api/v1/rider/trips/active') {
      return ride == null
          ? http.Response('', 204)
          : http.Response(jsonEncode(ride), 200);
    }
    return http.Response(jsonEncode({'code': 'not_found'}), 404);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false
      ..authoritativeVersion = null
      ..authoritativeUpdatedAt = null;
  });

  const going = 'You already have a ride going. Here it is.';

  /// The frames in which those words were on the screen.
  var heard = 0;
  setUp(() => heard = 0);

  Future<void> settle(WidgetTester tester, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      heard += find.text(going).evaluate().length;
    }
  }

  Future<void> book(
    WidgetTester tester,
    BookingController booking,
    FeedRealtime feed, {
    required ActiveTripRepository trips,
    required String to,
    required LatLng at,
    int minor = 25900,
  }) async {
    final s = RideSelectionController(
      catalog: RideCatalogController(
        api: ApiClient(
          client: MockClient((_) async => http.Response('{"code":"X"}', 500)),
        ),
        cache: MemoryRideCatalogCache(),
      ),
      quotes: _Quotes(minor),
      flags: const FeatureFlags(),
    );
    addTearDown(s.dispose);
    await tester.pumpWidget(
      MaterialApp(
        key: ValueKey(to),
        home: SelectRide(
          pickupAddress: 'Sergels torg',
          destinationAddress: to,
          pickupPosition: const LatLng(59.3293, 18.0686),
          destinationPosition: at,
          activeTrips: trips,
          selection: s,
          booking: booking,
          realtime: feed,
        ),
      ),
    );
    await settle(tester, 5);
    s.setZonePaymentMethods(const ['cash']);
    s.selectPaymentByBrand('cash');
    await tester.pump();
    await tester.tap(find.text('Select Movera'));
    await settle(tester, 28);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await settle(tester, 40);
  }

  const arlanda = LatLng(59.6519, 17.9186);
  const uppsala = LatLng(59.8585, 17.6454);

  /// The first booking (to Arlanda) is made, its answer lost; then the rider
  /// books to [to]. [restarted]: the app was closed in between.
  Future<Server> bookTwice(
    WidgetTester tester,
    String id, {
    Map<String, Object?> made = const {},
    String to = 'Uppsala C',
    LatLng at = uppsala,
    bool restarted = false,
    int minor = 25900,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = Server(id, made: made)..lost = true;
    final api = ApiClient(client: MockClient(server.call), env: staging);
    final trips = ApiActiveTripRepository(api: api);
    final feed = FeedRealtime();
    addTearDown(feed.dispose);
    BookingController phone() => BookingController(
      store: BookingRepository(
        coordinator: BookingCoordinator(api: api, activeTrips: trips),
      ),
    );
    final booking = phone();
    await book(
      tester,
      booking,
      feed,
      trips: trips,
      to: 'Arlanda Airport',
      at: arlanda,
    );
    expect(server.ride, isNotNull, reason: 'the server made the ride');
    expect(find.byType(FindingDrivers), findsNothing);
    expect(find.textContaining('confirm your booking'), findsOneWidget);
    server.lost = false;
    await book(
      tester,
      restarted ? phone() : booking,
      feed,
      trips: trips,
      to: to,
      at: at,
      minor: minor,
    );
    return server;
  }

  /// What the search page and its Ride details say, and what is kept.
  Future<
    ({
      LatLng to,
      String type,
      List<String> words,
      String price,
      RideSnapshot? kept,
    })
  >
  read(WidgetTester tester) async {
    expect(find.byType(FindingDrivers), findsOneWidget);
    final page = tester.widget<FindingDrivers>(find.byType(FindingDrivers));
    // The sheet is below the fold of this small test screen.
    tester
        .widget<InkWell>(find.byKey(const ValueKey('search-more-menu')))
        .onTap!();
    await settle(tester, 10);
    List<String> texts(Finder of) => tester
        .widgetList<Text>(find.descendant(of: of, matching: find.byType(Text)))
        .map((t) => (t.data ?? t.textSpan!.toPlainText()))
        .map((t) => t.replaceAll('\u00a0', ' '))
        .toList();
    final words = texts(find.byType(RideDetailsSheet));
    final price = texts(find.byKey(const ValueKey('ride-details-price'))).last;
    return (
      to: page.destinationPosition,
      type: page.rideType,
      words: words,
      price: price,
      kept: await RideSnapshotStore.read(),
    );
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 5);
  }

  /// The phone only asked and booked: no change or cancel of the old ride.
  void onlyAsked(Server server) => expect(server.calls.toSet(), {
    'POST /api/v1/trips',
    'GET /api/v1/rider/trips/active',
  });

  testWidgets('control: the same trip booked again is this ride, nothing more '
      'is said', (tester) async {
    await bookTwice(tester, 'trp_t1', to: 'Arlanda Airport ', at: arlanda);
    final said = find.text(going).evaluate().length;
    final now = await read(tester);
    await leave(tester);
    expect(said, 0);
    expect(now.to, arlanda);
    expect(now.price, '259,00 kr');
    expect(now.words.join(' '), contains('Arlanda'));
  });

  testWidgets('another destination: page, Ride details and the kept ride name '
      'where the car goes', (tester) async {
    final server = await bookTwice(tester, 'trp_t2');
    final said = find.text(going).evaluate().length;
    final now = await read(tester);
    await leave(tester);
    expect(now.to, arlanda);
    expect(said, 1, reason: 'the words the app has for a ride going');
    expect(now.words.join(' '), contains('Arlanda'));
    expect(now.words.join(' '), isNot(contains('Uppsala')));
    expect(now.kept?.rideId, 'trp_t2');
    expect(now.kept?.destinationAddress, 'Arlanda Airport');
    expect(now.kept?.destinationLat, arlanda.latitude);
    onlyAsked(server);
  });

  testWidgets('the price and the car class are those of the ride the server '
      'has', (tester) async {
    await bookTwice(
      tester,
      'trp_t3',
      made: {'categoryId': 'comfort', 'fare': sek(39900)},
    );
    final now = await read(tester);
    await leave(tester);
    expect(now.price, '399,00 kr');
    expect(now.kept?.price, 399);
    expect(now.kept?.categoryId, 'comfort');
    expect(now.type, now.kept?.rideType);
    expect(now.type, isNot('Movera'));
  });

  testWidgets('the same trip booked again when the price went up: the price '
      'of the ride the server has', (tester) async {
    await bookTwice(
      tester,
      'trp_t7',
      to: 'Arlanda Airport ',
      at: arlanda,
      minor: 30900,
    );
    final now = await read(tester);
    await leave(tester);
    expect(now.kept?.price, 259);
    expect(now.price, '259,00 kr');
  });

  testWidgets('the stops are those of the ride the server has', (tester) async {
    await bookTwice(
      tester,
      'trp_t4',
      made: {
        'stops': [
          {'address': 'Odenplan 2', 'lat': 59.343, 'lng': 18.05},
        ],
      },
    );
    final now = await read(tester);
    await leave(tester);
    expect(now.words.join(' '), contains('Odenplan'));
    expect(now.kept?.stops, hasLength(1));
  });

  for (final kind in ['on_demand', 'scheduled']) {
    testWidgets('a $kind ride whose driver is already on the way: its ride '
        'page, to where the car goes', (tester) async {
      await bookTwice(
        tester,
        'trp_t5_$kind',
        made: {
          'kind': kind,
          'status': 'driver_to_pickup',
          'driver': {'driverId': 'd1', 'firstName': 'Anna'},
          if (kind == 'scheduled')
            'scheduledPickupAt': DateTime.now()
                .add(const Duration(minutes: 20))
                .toUtc()
                .toIso8601String(),
        },
      );
      await settle(tester, 20);
      final pages = find.byType(WaitingForDriver).evaluate().length;
      final to = pages == 1
          ? tester
                .widget<WaitingForDriver>(find.byType(WaitingForDriver))
                .destinationPosition
          : null;
      final searching = find.byType(FindingDrivers).evaluate().length;
      await leave(tester);
      expect((pages, searching), (1, 0));
      expect(to, arlanda);
    });
  }

  // Booked for later, same route and class: another time than "now".
  for (final onTheWay in [false, true]) {
    testWidgets('a ride booked for later, all else the same, '
        '${onTheWay ? 'driver on the way' : 'searching'}: its page, and the '
        'rider is told', (tester) async {
      final pickupAt = DateTime.now().toUtc().add(const Duration(minutes: 20));
      final server = await bookTwice(
        tester,
        'trp_t8_$onTheWay',
        made: {
          // Where he books to now, so only the time is another.
          'dropoff': {
            'address': 'Uppsala C',
            'lat': uppsala.latitude,
            'lng': uppsala.longitude,
          },
          'kind': 'scheduled',
          'scheduledAt': pickupAt.toIso8601String(),
          if (onTheWay) ...{
            'status': 'driver_to_pickup',
            'driver': {'driverId': 'd1', 'firstName': 'Anna'},
          },
        },
      );
      final pages = (
        find.byType(FindingDrivers).evaluate().length,
        find.byType(WaitingForDriver).evaluate().length,
      );
      final kept = await RideSnapshotStore.read();
      await leave(tester);
      expect(pages, onTheWay ? (0, 1) : (1, 0));
      expect(heard, greaterThan(0), reason: 'the words of a ride going');
      expect(
        DateTime.tryParse(
          '${kept?.toJson()['scheduledAt']}',
        )?.difference(pickupAt).inSeconds,
        0,
      );
      onlyAsked(server);
    });
  }

  testWidgets('control: a ride kept before its time was kept counts as a ride '
      'for now', (tester) async {
    await bookTwice(tester, 'trp_t9', to: 'Arlanda Airport ', at: arlanda);
    final kept = await RideSnapshotStore.read();
    await leave(tester);
    final old = RideSnapshot.fromJson(kept!.toJson()..remove('scheduledAt'));
    expect(old?.rideId, 'trp_t9');
    expect(
      isSavedTripOf(
        old!,
        pickup: LatLng(old.pickupLat, old.pickupLng),
        destination: arlanda,
        stops: const [],
        categoryId: old.categoryId!,
      ),
      isTrue,
    );
  });

  testWidgets('the app was closed in between: the server\'s ride is shown', (
    tester,
  ) async {
    await bookTwice(tester, 'trp_t6', restarted: true);
    final said = find.text(going).evaluate().length;
    final now = await read(tester);
    await leave(tester);
    expect(said, 1);
    expect(now.to, arlanda);
    expect(now.words.join(' '), isNot(contains('Uppsala')));
  });
}
