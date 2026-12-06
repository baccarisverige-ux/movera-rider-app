// #759 round 2 (owner 2026-12-06, mockup-choose-on-map-v6 A + update): a
// flat "Choose on map" bar right on top of the keyboard, only while it is
// open; the iPhone keyboard grey #E2E4E6, no line, no shadow, so it joins
// the keyboard; it opens the existing Choose on map for the focused field.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<List<bool>> pump(WidgetTester t, {double keyboard = 0}) async {
    final picks = <bool>[];
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    t.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: RoutePickerPage(
          pickupAddress: 'Sergels torg 1',
          destinationAddress: '',
          stops: const [],
          stopsSupported: true,
          initialField: 'destination',
          capture: EarlyInputCapture(),
          here: const GeoPoint(59.33, 18.06),
          homeAddress: null,
          workAddress: null,
          recent: const [],
          onPickOnMap: ({required pickup, required address}) async {
            picks.add(pickup);
            return null;
          },
          onFinish: (_) async => null,
        ),
      ),
    );
    await t.pumpAndSettle();
    return picks;
  }

  testWidgets('keyboard closed: the bar stays at the bottom', (t) async {
    await pump(t);
    // Owner 2026-12-06: always shown (see map_bar_keyboard_gap_test.dart).
    expect(_key('route-picker-map-bar'), findsOneWidget);
    expect(t.getRect(_key('route-picker-map-bar')).bottom, 844);
  });

  testWidgets('keyboard open: full-width flat bar on top of it', (t) async {
    await pump(t, keyboard: 300);
    final rect = t.getRect(_key('route-picker-map-bar'));
    expect(rect.left, 0);
    expect(rect.width, 390);
    expect(rect.height, 52);
    expect(rect.bottom, 844 - 300);
    final box =
        t
                .widget<Container>(
                  find
                      .descendant(
                        of: _key('route-picker-map-bar'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    // Owner update: the iPhone keyboard grey, no line, no shadow.
    expect(box.color, const Color(0xFFE2E4E6));
    expect(box.boxShadow, isNull);
    expect(box.border, isNull);
    final text = t.widget<Text>(find.text('Choose on map'));
    expect(text.style!.color, const Color(0xFF000000));
    expect(text.style!.fontWeight, FontWeight.w500);
    expect(text.style!.fontSize, 15);
    final pin = t.widget<Icon>(
      find.descendant(
        of: _key('route-picker-map-bar'),
        matching: find.byType(Icon),
      ),
    );
    expect(pin.icon, Icons.location_on);
    expect(pin.size, 22);
  });

  testWidgets('tap: Choose on map for the focused field', (t) async {
    final picks = await pump(t, keyboard: 300);
    await t.tap(_key('route-picker-map-bar'));
    await t.pumpAndSettle();
    await t.tap(_key('route-picker-field-pickup'));
    await t.pumpAndSettle();
    await t.tap(_key('route-picker-map-bar'));
    await t.pumpAndSettle();
    expect(picks, [false, true]);
  });
}
