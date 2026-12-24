// Plan your ride in the rider look (owner approved 2026-12-24): en, sv and
// fr, typing, large text, a 320 point phone; the blue behind the clock.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/features/home/application/home_places_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';
import 'look_harness.dart';

const _here = GeoPoint(59.3326, 18.0649);
const _recents = {
  'Example Street 1, 123 45 Town': GeoPoint(59.3430, 18.0496),
  'Example Road 22, 123 46 Town': GeoPoint(59.3112, 18.0733),
  'Sample Square 3, 123 47 Town': GeoPoint(59.3500, 18.0900),
};

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUpAll(loadRealFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PlaceRoadRatioStore.shared.clearMemory();
  });
  tearDown(() => L10n.use('en'));

  Future<void> open(
    WidgetTester tester, {
    String lang = 'en',
    Size size = const Size(402, 874),
    double text = 1,
    double? top,
    List<String> stops = const [],
    bool locked = false,
    String? typed,
  }) async {
    L10n.use(lang);
    phone(tester, width: size.width, height: size.height);
    final tall = size.height > 600;
    tester.view
      ..padding = FakeViewPadding(
        top: top ?? (tall ? 59 : 20),
        bottom: tall ? 34 : 0,
      )
      ..viewPadding = tester.view.padding;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: RoutePickerPage(
          pickupAddress: 'Sample Street 9, 123 45 Town',
          destinationAddress: '',
          stops: stops,
          stopsSupported: true,
          pickupLocked: locked,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: _here,
          homeAddress: 'Home Street 1, 123 45 Town',
          workAddress: null,
          savedPlaces: const [
            SavedPlaceData(title: 'Gym', type: 'gym', address: 'Gym Road 1'),
          ],
          recent: _recents.keys.toList(),
          recentPoints: _recents,
          onSetFavourite: (_) async => null,
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (typed != null) {
      await tester.enterText(_key('route-picker-field-destination'), typed);
      await tester.pump(RoutePickerPage.suggestDebounce);
      await tester.pumpAndSettle();
    }
    // No blinking line in a picture.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await precacheDrawings(tester);
    await tester.pumpAndSettle();
  }

  for (final (name, lang, size, text, typed, stops, locked) in const [
    ('en', 'en', Size(402, 874), 1.0, null, <String>[], false),
    ('sv', 'sv', Size(402, 874), 1.0, null, <String>[], false),
    ('fr', 'fr', Size(402, 874), 1.0, null, <String>[], false),
    ('typing', 'en', Size(402, 874), 1.0, 'Exam', <String>[], false),
    ('stop_locked', 'en', Size(402, 874), 1.0, null, ['Stop Road 1'], true),
    ('large_text', 'en', Size(402, 874), 1.6, null, <String>[], false),
    ('320', 'fr', Size(320, 568), 1.0, null, <String>[], false),
  ]) {
    testWidgets('Plan your ride, $name', (tester) async {
      debugDisableShadows = false;
      await open(
        tester,
        lang: lang,
        size: size,
        text: text,
        typed: typed,
        stops: stops,
        locked: locked,
      );
      await expectLater(
        find.byType(RoutePickerPage),
        matchesGoldenFile('goldens/plan_ride_$name.png'),
      );
      expect(tester.takeException(), isNull);
      debugDisableShadows = true;
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }

  for (final top in [59.0, 0.0]) {
    testWidgets('blue behind the clock to the very edge, inset $top', (
      tester,
    ) async {
      await open(tester, top: top);
      final at = await paintedPixels(tester);
      for (final y in [0.0, 20.0, 58.0]) {
        expect(
          at(3, y),
          isPaint(skyAt(y, top + 174), within: 2),
          reason: 'y $y',
        );
      }
      final box = tester.getRect(_key('route-picker-box'));
      expect(at(box.center.dx, box.top + .5), isPaint(RiderLook.blue));
      expect(at(box.center.dx, box.top + 6), isPaint(Colors.white));
      expect(at(3, 500), isPaint(Colors.white));

      // The list scrolls under it; the blue stays.
      await tester.drag(find.byType(ListView), const Offset(0, -60));
      await tester.pump();
      final after = await paintedPixels(tester);
      expect(after(3, 0), isPaint(skyAt(0, top + 174), within: 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }
}
