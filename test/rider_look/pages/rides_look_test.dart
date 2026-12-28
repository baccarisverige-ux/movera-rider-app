// The rider look: Rides (the Activity tab and the page from the menu).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../../fixtures/fake_maps_platform.dart';
import '../../history/rides_expand_harness.dart';
import 'page_look.dart';

LookPage _rides(
  String name,
  Future<List<Reservation>> Function() read, {
  int tab = 1,
  bool expand = true,
  bool back = false,
}) => LookPage(
  name,
  () => RideHistory(
    reservations: ReservationController(
      store: LocalReservationRepository(storage: MemoryReservationStorage()),
    ),
    onDemandReader: read,
    receiptLoader: (_) async => null,
    pathLoader: sketchPath,
    summaryLoader: sketchSummary,
    initialTab: tab,
    showBackButton: back,
    expandableCards: expand,
  ),
  sky: const RiderSky.white(59),
  before: () async {
    final maps = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    PastRideRouteMap.debugLive = true;
    addTearDown(() {
      GoogleMapsFlutterPlatform.instance = maps;
      CustomGoogleMap.debugWaitForMaps = null;
      PastRideRouteMap.debugLive = null;
    });
  },
);

void main() => lookTests([
  _rides('rides', () async => [...completedRides]),
  _rides('rides_cancelled', () async => [...cancelledRides], tab: 2),
  _rides(
    'rides_menu',
    () async => [...completedRides],
    expand: false,
    back: true,
  ),
  _rides('rides_loading', () => Completer<List<Reservation>>().future),
  _rides('rides_failed', () async => throw StateError('offline')),
]);
