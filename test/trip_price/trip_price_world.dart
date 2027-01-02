import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_page_road.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

import '../proof_deep/r1_upgrade_price_test.dart'
    show FeedRealtime, booked, sek, staging;

export '../proof_deep/r1_upgrade_price_test.dart'
    show FeedRealtime, booked, sek, staging;

/// The trip as movera-server sends it (`TripProjection`): booked at 259.
Map<String, Object?> serverTrip(
  String id, {
  required int version,
  int fare = 25900,
  String category = 'economy',
  int waiting = 0,
  int raised = 0,
  int off = 0,
  int wallet = 0,
  int credit = 0,
  int? cash,
  int? card,
  String status = 'searching',
}) => {
  'tripId': id,
  'kind': 'on_demand',
  'status': status,
  'version': version,
  'sequence': version,
  'categoryId': category,
  'fare': sek(fare),
  'fareLines': [
    {'code': 'base', 'amount': sek(fare - waiting - raised)},
    if (raised > 0) {'code': 'rider_raise', 'amount': sek(raised)},
    if (waiting > 0) {'code': 'waiting', 'amount': sek(waiting)},
    if (off > 0)
      {
        'code': 'discount',
        'amount': sek(-off),
        'paidBy': 'movera',
        'label': 'Promotion',
      },
  ],
  'quote': {'quoteId': 'qte_$category', 'total': sek(fare - waiting - raised)},
  'paymentMethod': card == null ? 'cash' : 'card',
  if (wallet > 0) 'walletApplied': sek(wallet),
  if (credit > 0) 'moveraCredit': sek(credit),
  if (cash != null) 'cashToCollect': sek(cash),
  if (card != null) 'cardPart': sek(card),
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'stops': <Object>[],
};

/// [trip] as the app's own feed hands it on (ApiRideRealtime; the payload is
/// pinned by live_event_price_test.dart).
RideRealtimeEvent eventOf(
  Map<String, Object?> trip,
  RideStatus status, {
  MatchedDriver? driver,
  Map<String, Object?> extra = const {},
}) => RideRealtimeEvent(
  tripId: trip['tripId']! as String,
  status: status,
  sequence: trip['version']! as int,
  version: trip['version']! as int,
  driver: driver,
  payload: {
    wholeProjectionKey: true,
    fareKey: trip['fare'],
    'tripPrice': trip,
    if (trip['cardPart'] != null) cardPriceKey: trip,
    if (trip['moveraCredit'] != null) moveraCreditKey: trip['moveraCredit'],
    if (trip['cashToCollect'] != null)
      tripCashToCollectKey: trip['cashToCollect'],
    ...extra,
  },
);

const anna = MatchedDriver(id: 'd1', firstName: 'Anna');
const bo = MatchedDriver(id: 'd2', firstName: 'Bo');

/// Answers what [answer] says; null = the connection is lost.
class ScriptedServer extends http.BaseClient {
  ScriptedServer(this.answer);
  FutureOr<Map<String, Object?>?> Function(http.BaseRequest request) answer;
  final calls = <String>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    calls.add('${request.method} ${request.url.path}');
    final body = await answer(request);
    if (body == null) throw http.ClientException('connection lost');
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      200,
      headers: {'content-type': 'application/json'},
    );
  }
}

/// A search for the saved ride [id], on [answer]'s server.
class Search {
  Search(
    this.id,
    FutureOr<Map<String, Object?>?> Function(http.BaseRequest) answer, {
    RideSnapshot? ride,
  }) : server = ScriptedServer(answer) {
    addTearDown(feed.dispose);
    session
      ..rideId = id
      ..status = RideStatus.findingDriver;
    controller = FindingDriverController(
      realtime: feed,
      ride: session,
      api: ApiClient(client: server, env: staging),
    );
    addTearDown(controller.dispose);
    controller.start(
      snapshot: ride ?? booked(id),
      onTick: (_) {},
      onMatched: () {},
    );
  }

  final String id;
  final ScriptedServer server;
  final feed = FeedRealtime();
  final session = RideSession();
  late final FindingDriverController controller;

  Future<void> event(
    Map<String, Object?> trip, [
    RideStatus status = RideStatus.findingDriver,
  ]) async {
    feed.c.add(
      eventOf(
        trip,
        status,
        driver: status == RideStatus.driverAssigned ? anna : null,
      ),
    );
    await settle();
  }

  Future<RideSnapshot?> saved() async {
    await settle();
    return RideSnapshotStore.read();
  }
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

/// The ride page on the saved ride, as a reopen builds it.
class RidePage {
  RidePage(this.tester);
  final WidgetTester tester;
  late FeedRealtime feed;

  Future<void> open(RideSnapshot ride) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    feed = FeedRealtime();
    addTearDown(feed.dispose);
    AppScope.instance.ride.reset();
    await RideSnapshotStore.save(ride);
    RideRestoreCoordinator.instance.pageFor(ride);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => MaterialApp(
          key: UniqueKey(),
          home: RidePageRoad.of(ride, realtime: feed),
        ),
      ),
    );
    await pump();
  }

  /// The app is killed and opened again on what it saved.
  Future<RideSnapshot> reopen() async {
    await close();
    final saved = (await RideSnapshotStore.read())!;
    await open(saved);
    return saved;
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> event(
    Map<String, Object?> trip,
    RideStatus status, {
    MatchedDriver? driver,
    Map<String, Object?> extra = const {},
  }) async {
    feed.c.add(eventOf(trip, status, driver: driver, extra: extra));
    await pump();
  }

  Future<void> pump() async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Every text on the page.
  List<String> texts() => [
    for (final text in tester.widgetList<Text>(
      find.byType(Text, skipOffstage: false),
    ))
      text.data ?? text.textSpan?.toPlainText() ?? '',
  ];

  /// The whole kronor of every amount on the page.
  Set<int> amounts() => {
    for (final text in texts())
      for (final match in RegExp(r'(\d+),\d\d\s*kr').allMatches(text))
        int.parse(match.group(1)!),
  };

  WaitingForDriver get widget =>
      tester.widget<WaitingForDriver>(find.byType(WaitingForDriver));
}

RideSnapshot onTheWay(
  String id, {
  int version = 5,
  double price = 259,
  RideStatus status = RideStatus.driverArriving,
}) => booked(
  id,
).copyWith(status: status, version: version, price: price, driver: anna);
