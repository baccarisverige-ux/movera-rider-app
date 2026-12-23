// Owner 2026-12-23: the new Set pickup as pictures, on a drawn map (the
// pictures it was approved from: Rules plan/pictures/
// set-pickup-approved-3-2026-12-23.png and set-pickup-same-shape-4).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/set_pickup_spot_stand.dart';
import '../ride_selection/real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);
  late GeolocatorPlatform before;
  final far = metresFrom(pickupHome, north: -190, east: 139);
  setUp(() {
    L10n.use('en');
    SharedPreferences.setMockInitialValues({});
    before = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = HereGeolocator(far);
  });
  tearDown(() => GeolocatorPlatform.instance = before);

  Future<void> picture(WidgetTester tester, String name) => expectLater(
    find.byType(SetPickupPage),
    matchesGoldenFile('goldens/set_pickup_spot_$name.png'),
  );

  testWidgets('1 used before, with the way to walk', (tester) async {
    final stand = SpotStand(tester)..dot = far;
    await stand.open(
      used: [usedAt(pickupHome)],
      walk: FakeWalk(),
      pixels: 1.5,
      still: true,
    );
    await picture(tester, 'used_walk');
    await stand.close();
  });

  testWidgets('1 used before, without an answer', (tester) async {
    final stand = SpotStand(tester)..dot = far;
    await stand.open(used: [usedAt(pickupHome)], pixels: 1.5, still: true);
    await picture(tester, 'used');
    await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
    await stand.settle(6);
    await picture(tester, 'used_open');
    await stand.close();
  });

  testWidgets('2 new place, 3 the map moves', (tester) async {
    final stand = SpotStand(tester)..dot = pickupHome;
    await stand.open(pixels: 1.5, still: true);
    await picture(tester, 'new');
    await stand.startDrag(north: 25, east: -20);
    await picture(tester, 'moving');
    await stand.close();
  });

  testWidgets('small phone, large text', (tester) async {
    final stand = SpotStand(tester)..dot = far;
    await stand.open(
      size: const Size(320, 568),
      padding: const FakeViewPadding(top: 20),
      text: 2,
      used: [usedAt(pickupHome)],
      walk: FakeWalk(),
      pixels: 1.5,
      still: true,
    );
    await picture(tester, 'small_large_text');
    await stand.close();
  });

  testWidgets('the moment before a payment screen: the map has zoomed out', (
    tester,
  ) async {
    CustomGoogleMap.debugWaitForMaps = false;
    addTearDown(() => CustomGoogleMap.debugWaitForMaps = null);
    final old = GoogleMapsFlutterPlatform.instance;
    final maps = DrawingMaps()..dot = far;
    GoogleMapsFlutterPlatform.instance = maps;
    addTearDown(() => GoogleMapsFlutterPlatform.instance = old);
    final stand = SpotStand(tester)..maps = maps;
    await stand.open(
      used: [usedAt(pickupHome)],
      walk: FakeWalk(),
      pixels: 1.5,
      still: true,
      hold: true,
    );
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await stand.settle(2);
    var sheet = false;
    unawaited(stand.result!.hold!.startSearching().then((_) => sheet = true));
    await stand.settle(8);
    expect(sheet, isTrue);
    await picture(tester, 'before_payment_screen');
    await stand.close();
  });
}
