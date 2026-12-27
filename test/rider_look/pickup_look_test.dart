// Confirm pickup spot in the rider look (owner approved 2026-12-24), on a
// drawn map: en, sv and fr, large text, a 320 point phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/set_pickup_spot_stand.dart';
import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

void main() {
  setUpAll(loadRealFonts);
  late GeolocatorPlatform before;
  final far = metresFrom(pickupHome, north: -190, east: 139);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    before = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = HereGeolocator(far);
  });
  tearDown(() {
    GeolocatorPlatform.instance = before;
    L10n.use('en');
  });

  DrawingMaps drawn() {
    CustomGoogleMap.debugWaitForMaps = false;
    final old = GoogleMapsFlutterPlatform.instance;
    final maps = DrawingMaps()..dot = far;
    GoogleMapsFlutterPlatform.instance = maps;
    addTearDown(() {
      CustomGoogleMap.debugWaitForMaps = null;
      GoogleMapsFlutterPlatform.instance = old;
    });
    return maps;
  }

  for (final (name, lang, size, text) in const [
    ('en', 'en', Size(402, 874), 1.0),
    ('sv', 'sv', Size(402, 874), 1.0),
    ('fr', 'fr', Size(402, 874), 1.0),
    ('large_text', 'en', Size(402, 874), 1.6),
    ('320', 'fr', Size(320, 568), 1.0),
  ]) {
    testWidgets('Confirm pickup spot, $name', (tester) async {
      L10n.use(lang);
      final stand = SpotStand(tester)..maps = drawn();
      final tall = size.height > 600;
      await stand.open(
        size: size,
        padding: FakeViewPadding(top: tall ? 59 : 20, bottom: tall ? 34 : 0),
        text: text,
        used: [usedAt(pickupHome, 'Example Street 1, 123 45 Town')],
        still: true,
      );
      await precacheDrawings(tester);
      await stand.settle(12);
      await expectLater(
        find.byType(SetPickupPage),
        matchesGoldenFile('goldens/pickup_$name.png'),
      );
      expect(tester.takeException(), isNull);
      await stand.close();
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }

  testWidgets(
    'the sheet is almost white at its top edge (T14), the chosen spot has the '
    'blue line, Confirm is black and full round',
    (tester) async {
      L10n.use('en');
      final stand = SpotStand(tester)..maps = drawn();
      await stand.open(used: [usedAt(pickupHome)], still: true);
      await stand.settle(12);
      final sheet = tester.getRect(
        find.byKey(const ValueKey('set-pickup-sheet')),
      );
      final card = tester.getRect(
        find.byKey(const ValueKey('set-pickup-used-card')),
      );
      final confirm = tester.getRect(
        find.byKey(const ValueKey('set-pickup-confirm')),
      );
      final at = await paintedPixels(tester);
      for (final dy in [1.0, 40.0]) {
        final y = (sheet.top + dy).ceilToDouble();
        expect(
          at(sheet.left + 40, y),
          isPaint(_pickupSheetTopAt(y - sheet.top)),
          reason: '$dy below the edge',
        );
      }
      expect(at(card.left + 16 + 20, card.bottom - 1), isPaint(RiderLook.blue));
      expect(at(card.left + 50, card.top + 8 + 5), isPaint(Colors.white));
      expect(at(confirm.left + 40, confirm.center.dy), isPaint(RiderLook.ink));
      expect(
        at(confirm.left + 2, confirm.top + 2),
        isPaint(Colors.white, within: 3),
      );
      await stand.close();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'owner 2026-12-27 (T14): the sheet top is almost white and "Choose on '
    'the map" is #F8F8FB',
    (tester) async {
      L10n.use('en');
      final stand = SpotStand(tester)..maps = drawn();
      await stand.open(used: [usedAt(pickupHome)], still: true);
      await stand.settle(12);
      final sheet = tester.getRect(
        find.byKey(const ValueKey('set-pickup-sheet')),
      );
      final choose = tester.getRect(
        find.byKey(const ValueKey('set-pickup-choose-on-map')),
      );
      final at = await paintedPixels(tester);
      for (final dy in [1.0, 15.0, 40.0, 100.0]) {
        final y = (sheet.top + dy).ceilToDouble();
        expect(
          at(sheet.left + 40, y),
          isPaint(_pickupSheetTopAt(y - sheet.top)),
          reason: '$dy below the edge',
        );
      }
      expect(
        at(choose.right - 60, choose.top + 6),
        isPaint(const Color(0xFFF8F8FB)),
      );
      await stand.close();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'owner 2026-12-27 (T14): a straight top edge; the chosen spot has a '
    'thin blue line and no shadow',
    (tester) async {
      L10n.use('en');
      final stand = SpotStand(tester)..maps = drawn();
      await stand.open(used: [usedAt(pickupHome)], still: true);
      await stand.settle(12);
      final sheet = tester.getRect(
        find.byKey(const ValueKey('set-pickup-sheet')),
      );
      final card = tester.getRect(
        find.byKey(const ValueKey('set-pickup-used-card')),
      );
      final at = await paintedPixels(tester);
      // The corner is the sheet's, not the map's.
      expect(
        at(sheet.left + 1, sheet.top.ceilToDouble() + 1),
        isPaint(_pickupSheetTopAt(1)),
      );
      // 1 point of blue at the bottom edge, white at once above it.
      expect(at(card.center.dx, card.bottom - .5), isPaint(RiderLook.blue));
      expect(at(card.center.dx, card.bottom - 1.5), isPaint(Colors.white));
      // No shadow under it: the white of the sheet.
      expect(at(card.center.dx, card.bottom + 3), isPaint(Colors.white));
      await stand.close();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'owner 2026-12-27 (T14): the address card of a new place is #F8F8FB',
    (tester) async {
      L10n.use('en');
      final stand = SpotStand(tester)..maps = drawn();
      await stand.open(still: true);
      await stand.settle(12);
      final row = tester.getRect(
        find.byKey(const ValueKey('set-pickup-address-row')),
      );
      final at = await paintedPixels(tester);
      expect(
        at(row.center.dx - 40, row.top + 6),
        isPaint(const Color(0xFFF8F8FB)),
      );
      await stand.close();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}

/// T14 (owner 2026-12-27, "make it light"): the old sheet top, 75 % closer to
/// white: FCFDFF at the edge, FCFEFF at 30, white at 140.
Color _pickupSheetTopAt(double y) {
  const edge = Color(0xFFFCFDFF);
  const at30 = Color(0xFFFCFEFF);
  return y + .5 < 30
      ? Color.lerp(edge, at30, (y + .5) / 30)!
      : Color.lerp(at30, Colors.white, ((y + .5 - 30) / 110).clamp(0.0, 1.0))!;
}
