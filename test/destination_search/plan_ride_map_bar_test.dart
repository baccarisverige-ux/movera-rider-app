// CHOOSE-MAP-KEYBOARD-DOWN-ONLY (owner 2026-12-08, mockup
// choose-on-map-keyboard-down-only-white.png): keyboard up, no "Choose on
// map" bar; keyboard down, a white square bar at the bottom with a thin
// #ECEEF1 line on top; it opens the existing Choose on map for the focused
// field. (Replaces #759/#764: grey bar riding on the keyboard.)
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';

import '../rider_look/find_drawing.dart';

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

  BoxDecoration deco(WidgetTester t) =>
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

  testWidgets('keyboard closed: the bar stays at the bottom', (t) async {
    await pump(t);
    // CHOOSE-MAP-KEYBOARD-DOWN-ONLY (owner 2026-12-08): shown only while
    // the keyboard is down.
    expect(_key('route-picker-map-bar'), findsOneWidget);
    final rect = t.getRect(_key('route-picker-map-bar'));
    expect(rect.bottom, 844);
    expect(rect.left, 0);
    expect(rect.width, 390);
    expect(rect.height, 52);
  });

  testWidgets('keyboard open: no Choose on map bar at all', (t) async {
    await pump(t, keyboard: 300);
    expect(_key('route-picker-map-bar'), findsNothing);
    expect(find.text('Choose on map'), findsNothing);
  });

  testWidgets('keyboard closed: white, square, thin light line on top', (
    t,
  ) async {
    await pump(t);
    final box = deco(t);
    expect(box.color, Colors.white);
    expect(box.boxShadow, isNull);
    expect(box.borderRadius, isNull);
    final border = box.border! as Border;
    expect(border.top.color, RiderLook.line);
    expect(border.top.width, 1);
    expect(border.bottom, BorderSide.none);
    expect(border.left, BorderSide.none);
    expect(border.right, BorderSide.none);
    final text = t.widget<Text>(find.text('Choose on map'));
    expect(text.style!.color, RiderLook.ink);
    expect(text.style!.fontWeight, FontWeight.w500);
    expect(text.style!.fontSize, 15);
    // The black pin (owner 2027-01-02, 05-search.png; it was the red one),
    // in the room of 22 that the old pin had: the words stay in place.
    final pin = find.descendant(
      of: _key('route-picker-map-bar'),
      matching: findDrawing(AppAssets.pinBlack),
    );
    expect(pin, findsOneWidget);
    expect(t.getSize(pin).width, moreOrLessEquals(56 / 3, epsilon: .01));
    expect(t.getSize(pin).height, moreOrLessEquals(74 / 3, epsilon: .01));
    expect(
      t.getRect(find.text('Choose on map')).left - t.getCenter(pin).dx,
      moreOrLessEquals(11 + 10 + 1 / 3, epsilon: .01),
    );
  });

  testWidgets('tap: Choose on map for the focused field', (t) async {
    final picks = await pump(t);
    await t.tap(_key('route-picker-map-bar'));
    await t.pumpAndSettle();
    await t.tap(_key('route-picker-field-pickup'));
    await t.pumpAndSettle();
    await t.tap(_key('route-picker-map-bar'));
    await t.pumpAndSettle();
    expect(picks, [false, true]);
  });

  // Fable: taps only after the inset has been 0 for a whole frame.
  testWidgets('bar takes taps only after a frame with inset 0', (t) async {
    final picks = await pump(t, keyboard: 300);
    // Owner 2026-12-09: closing, the bar is drawn but takes no tap.
    t.view.viewInsets = const FakeViewPadding(bottom: 100 * 3);
    await t.pump();
    expect(_key('route-picker-map-bar'), findsOneWidget);
    t.widget<GestureDetector>(_key('route-picker-map-bar')).onTap!.call();
    await t.pump();
    expect(picks, isEmpty);
    t.view.viewInsets = FakeViewPadding.zero;
    // First frame with inset 0: the bar is drawn but not armed yet.
    await t.pump();
    expect(_key('route-picker-map-bar'), findsOneWidget);
    t.widget<GestureDetector>(_key('route-picker-map-bar')).onTap!.call();
    await t.pump();
    expect(picks, isEmpty);
    // Next frame: armed.
    await t.pump();
    await t.tap(_key('route-picker-map-bar'));
    await t.pumpAndSettle();
    expect(picks, [false]);
  });

  // Fable: keyboard up, the row pin is the only way to Choose on map
  // (today's pin, unchanged: on the focused pickup or destination row).
  testWidgets('keyboard up: the row pin opens Choose on map', (t) async {
    final handle = t.ensureSemantics();
    final picks = await pump(t, keyboard: 300);
    final pin = _key('route-picker-map-pin');
    expect(pin, findsOneWidget);
    final r = t.getRect(pin);
    expect(r.width, greaterThanOrEqualTo(44));
    expect(r.height, greaterThanOrEqualTo(44));
    expect(find.bySemanticsLabel('Choose destination on map'), findsOneWidget);
    await t.tap(pin);
    await t.pumpAndSettle();
    await t.tap(_key('route-picker-field-pickup'));
    await t.pumpAndSettle();
    await t.tap(_key('route-picker-map-pin'));
    await t.pumpAndSettle();
    expect(picks, [false, true]);
    handle.dispose();
  });
}
