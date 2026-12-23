import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/home_history_observer.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_for_driver.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';

const liveEnv = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);
const tripId = 'trp_long';

Map<String, Object?> sek(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

Map<String, Object?> longRide({
  String state = 'open',
  List<String> reasons = const ['minutes'],
  int agreed = 30000,
  int max = 42000,
}) => {
  'askId': 'ask_1',
  'state': state,
  'agreedPrice': sek(agreed),
  'maxPrice': sek(max),
  'askedAt': '2026-12-22T09:00:00.000Z',
  'reasons': reasons,
};

/// The server of one trip: what it stores, and every call it got. A held
/// call waits for [release]; [offline] drops every call.
class TripServer extends http.BaseClient {
  String status = 'in_trip';
  Map<String, Object?>? ask = longRide();
  bool offline = false;

  /// Applies the next POST and then loses its answer.
  bool loseAnswer = false;
  bool readsFail = false;
  int answerStatus = 200;
  Map<String, Object?> refusal = const {};
  Completer<void>? hold;
  final List<({String path, Object? body, String? key})> posts = [];
  int reads = 0;

  Map<String, Object?> get trip => {
    'tripId': tripId,
    'status': status,
    'version': 5,
    'fare': sek(18000),
    'longRide': ?ask,
  };

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method != 'POST') {
      reads += 1;
      if (offline || readsFail) throw http.ClientException('offline');
      return _json(200, trip);
    }
    final body = jsonDecode((request as http.Request).body) as Map;
    posts.add((
      path: request.url.path,
      body: body,
      key: request.headers['Idempotency-Key'],
    ));
    await hold?.future;
    if (offline) throw http.ClientException('offline');
    if (answerStatus != 200) return _json(answerStatus, refusal);
    if (request.url.path.endsWith('/end-early')) {
      status = 'cancelled_by_rider';
      ask = longRide(state: 'ended');
    } else {
      ask = longRide(
        state: body['answer'] == 'accept' ? 'accepted' : 'continued',
      );
    }
    if (loseAnswer) throw http.ClientException('the answer was lost');
    return _json(200, trip);
  }

  static http.StreamedResponse _json(int status, Map<String, Object?> body) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: {'content-type': 'application/json'},
      );
}

/// The live feed of the trip; the test says what comes.
class TripFeed extends RideRealtime {
  final events = StreamController<RideRealtimeEvent>.broadcast();
  int _seq = 0;

  void send({
    RideStatus status = RideStatus.tripInProgress,
    Map<String, Object?>? ask,
    Map<String, Object?> more = const {},
  }) => events.add(
    RideRealtimeEvent(
      rideId: tripId,
      status: status,
      sequence: ++_seq,
      version: _seq,
      payload: {longRideKey: ?ask, ...more},
    ),
  );

  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => events.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void dispose() {}
}

/// The ride screen with the rider on board, over a home page.
Future<GlobalKey<NavigatorState>> pumpRide(
  WidgetTester tester,
  TripServer server,
  TripFeed feed, {
  String language = 'en',
  int wallet = 0,
  String paymentLabel = 'Apple Pay',
  String paymentId = 'apple',
  double price = 300,
  int cardOffMinor = 0,
}) async {
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await RideSnapshotStore.save(
    RideSnapshot(
      status: RideStatus.tripInProgress,
      savedAt: DateTime.now(),
      pickupAddress: 'P',
      destinationAddress: 'D',
      pickupLat: 59.33,
      pickupLng: 18.07,
      destinationLat: 59.34,
      destinationLng: 18.06,
      rideType: 'Movera',
      price: 300,
      paymentMethod: paymentLabel,
      paymentMethodId: paymentId,
      rideId: tripId,
    ),
  );
  AppScope.instance.ride.restoreFromBackend(
    RideStatus.tripInProgress,
    id: tripId,
  );
  final nav = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: nav,
        navigatorObservers: [HomeHistoryObserver()],
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Text('home')),
      ),
    ),
  );
  AppScope.instance.ride.bookedPaymentMethodId = paymentId;
  addTearDown(() => AppScope.instance.ride.bookedPaymentMethodId = null);
  openRide(
    nav,
    server,
    feed,
    wallet: wallet,
    paymentLabel: paymentLabel,
    price: price,
    cardOffMinor: cardOffMinor,
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  feed.send();
  await settle(tester);
  return nav;
}

void openRide(
  GlobalKey<NavigatorState> nav,
  TripServer server,
  TripFeed feed, {
  int wallet = 0,
  String paymentLabel = 'Apple Pay',
  double price = 300,
  int cardOffMinor = 0,
}) => nav.currentState!.push(
  MaterialPageRoute<void>(
    builder: (_) => WaitingForDriver(
      pickupAddress: 'P',
      destinationAddress: 'D',
      pickupPosition: const LatLng(59.33, 18.07),
      destinationPosition: const LatLng(59.34, 18.06),
      rideType: 'Movera',
      price: price,
      cardOffMinor: cardOffMinor,
      paymentMethod: paymentLabel,
      walletAmountMinor: wallet,
      rideId: tripId,
      realtime: feed,
      controller: ActiveRideController(
        api: ApiClient(client: server, env: liveEnv),
      ),
    ),
  ),
);

/// Long enough for a sheet to open or close (the ride screen never settles).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
