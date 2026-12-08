// PLANRIDE-CHOOSE-MAP-BAR (owner 2026-12-08, approved drawing
// plan/mockups/choose-on-map-one-piece-two-colours.png; Fable option 1):
// keyboard up on iOS 26, the "Choose on map" bar is WHITE, full keyboard
// width, today's height (40), with the keyboard's rounded top corners; one
// flat layer of the keyboard grey (owner's iPhone #DADCE0) is painted behind
// the whole keyboard area at every inset, so Apple's corners show grey and
// bar + keys read as one piece. Keyboard down: flat, square, white, 52.
// iOS 18 and Android: the same white bar, square top, no grey layer.
// Failing first: today the bar is #E2E4E6 and square on every platform.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Expected values (the plan: owner's iPhone IMG_9646, 3x; radius estimate).
const _white = Color(0xFFFFFFFF);
const _keyboardGrey = Color(0xFFDADCE0);
const _radius = 27.0;

Finder _bar() => find.byKey(const ValueKey('route-picker-map-bar'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    debugMapBarIos26Override = null;
  });

  Future<void> pump(
    WidgetTester t, {
    required Size size,
    double keyboard = 0,
    double scale = 1.0,
    bool settle = true,
  }) async {
    t.view.physicalSize = size * 3;
    t.view.devicePixelRatio = 3;
    t.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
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
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    if (settle) await t.pumpAndSettle();
  }

  BoxDecoration barBox(WidgetTester t) =>
      t
              .widget<Container>(
                find
                    .descendant(of: _bar(), matching: find.byType(Container))
                    .first,
              )
              .decoration!
          as BoxDecoration;

  Color scaffoldBg(WidgetTester t) => t
      .widget<Scaffold>(
        find.descendant(
          of: find.byType(RoutePickerPage),
          matching: find.byType(Scaffold),
        ),
      )
      .backgroundColor!;

  BorderRadius? radius(WidgetTester t) =>
      barBox(t).borderRadius?.resolve(TextDirection.ltr);

  for (final size in const [Size(402, 874), Size(375, 667)]) {
    for (final scale in const [1.0, 1.6]) {
      final tag = '${size.width.toInt()}x${size.height.toInt()} @$scale';
      final kb = size.height == 874 ? 308.0 : 233.0;

      testWidgets('iOS 26 keyboard up $tag: white, rounded, full width, on '
          'the keyboard, grey layer behind', (t) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        debugMapBarIos26Override = true;
        await pump(t, size: size, keyboard: kb, scale: scale);
        final r = t.getRect(_bar());
        expect(r.left, 0);
        expect(r.width, size.width);
        expect(r.height, 40);
        expect((r.bottom - (size.height - kb)).abs(), lessThanOrEqualTo(0.5));
        expect(barBox(t).color, _white);
        expect(radius(t)?.topLeft, const Radius.circular(_radius));
        expect(radius(t)?.topRight, const Radius.circular(_radius));
        expect(radius(t)?.bottomLeft, Radius.zero);
        expect(scaffoldBg(t), _keyboardGrey);
        debugDefaultTargetPlatformOverride = null;
      });

      testWidgets('keyboard down $tag: flat, square, white, 52', (t) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        debugMapBarIos26Override = true;
        await pump(t, size: size, scale: scale);
        final r = t.getRect(_bar());
        expect(r.height, 52);
        expect(r.bottom, size.height);
        expect(barBox(t).color, _white);
        expect(radius(t) ?? BorderRadius.zero, BorderRadius.zero);
        expect(scaffoldBg(t), _white);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }

  testWidgets('iOS 26: the grey layer is there at every inset step, the bar '
      'stays on the keyboard and the corners follow the inset', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugMapBarIos26Override = true;
    await pump(t, size: const Size(402, 874));
    for (var inset = 10.0; inset <= 308; inset += 10) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      expect(scaffoldBg(t), _keyboardGrey, reason: 'inset $inset');
      expect(barBox(t).color, _white, reason: 'inset $inset');
      final r = t.getRect(_bar());
      expect(
        (r.bottom - (874 - inset)).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'inset $inset',
      );
      final top = radius(t)?.topLeft.x ?? 0;
      expect(top, greaterThanOrEqualTo(0));
      expect(top, lessThanOrEqualTo(_radius));
    }
    expect(radius(t)?.topLeft, const Radius.circular(_radius));
    debugDefaultTargetPlatformOverride = null;
  });

  for (final (name, platform, ios26) in [
    ('iOS 18', TargetPlatform.iOS, false),
    ('Android', TargetPlatform.android, false),
  ]) {
    testWidgets('$name keyboard up: white bar, square top, no grey layer', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      debugMapBarIos26Override = ios26;
      await pump(t, size: const Size(402, 874), keyboard: 308);
      expect(barBox(t).color, _white);
      expect(radius(t) ?? BorderRadius.zero, BorderRadius.zero);
      expect(scaffoldBg(t), _white);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('tap target, label and VoiceOver unchanged', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugMapBarIos26Override = true;
    final h = t.ensureSemantics();
    await pump(t, size: const Size(402, 874), keyboard: 308);
    expect(
      t.getSemantics(_bar()),
      matchesSemantics(
        label: 'Choose on map',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(t.getSize(_bar()).height, greaterThanOrEqualTo(40));
    h.dispose();
    debugDefaultTargetPlatformOverride = null;
  });
}
