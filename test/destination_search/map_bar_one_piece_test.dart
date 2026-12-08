// PLANRIDE-CHOOSE-MAP-BAR (owner 2026-12-08, approved drawing
// plan/mockups/choose-on-map-one-piece-two-colours.png; Fable option 1):
// keyboard up on iOS 26, the "Choose on map" bar is WHITE, full keyboard
// width, today's height (40), with the keyboard's rounded top corners; one
// flat layer of the keyboard grey (owner's iPhone #DADCE0) is painted behind
// the whole keyboard area at every inset, so Apple's corners show grey and
// bar + keys read as one piece. Keyboard down: flat, square, white, 52.
// iOS 18 and Android: the same white bar, square top, no grey layer.
// Failing first: today the bar is #E2E4E6 and square on every platform.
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
// Owner 2026-12-08 (button "Yes, thin light line"): hair-thin edge on the
// rounded top and sides, keyboard up only; from the drawing, 2 px at 3x.
const _edge = Color(0xFFECEEF1);
const _edgeWidth = 2 / 3;

/// Fable fix 1: the platform comes from TargetPlatformVariant (the framework
/// resets debugDefaultTargetPlatformOverride itself) and the iOS 26 seam is
/// reset in addTearDown, so nothing leaks into the next test.
void _platformTest(
  String name,
  WidgetTesterCallback body, {
  TargetPlatform platform = TargetPlatform.iOS,
  bool ios26 = true,
}) {
  testWidgets(name, (t) async {
    debugMapBarIos26Override = ios26;
    addTearDown(() => debugMapBarIos26Override = null);
    await body(t);
  }, variant: TargetPlatformVariant.only(platform));
}

Finder _bar() => find.byKey(const ValueKey('route-picker-map-bar'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() {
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
    // Fable fix 1: never leak the overrides into the next test.
    addTearDown(() {
      debugMapBarIos26Override = null;
    });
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

  // Fable B: the dedicated layer behind the keyboard (null = none).
  Color? layer(WidgetTester t) {
    final f = find.byKey(const ValueKey('route-picker-keyboard-layer'));
    return f.evaluate().isEmpty ? null : t.widget<ColoredBox>(f).color;
  }

  Rect layerRect(WidgetTester t) =>
      t.getRect(find.byKey(const ValueKey('route-picker-keyboard-layer')));

  BorderRadius? radius(WidgetTester t) =>
      barBox(t).borderRadius?.resolve(TextDirection.ltr);

  for (final size in const [Size(402, 874), Size(375, 667)]) {
    for (final scale in const [1.0, 1.6]) {
      final tag = '${size.width.toInt()}x${size.height.toInt()} @$scale';
      final kb = size.height == 874 ? 308.0 : 233.0;

      _platformTest('iOS 26 keyboard up $tag: white, rounded, full width, on '
          'the keyboard, grey layer behind', (t) async {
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
        expect(layer(t), _keyboardGrey);
        expect(layerRect(t).top, closeTo(r.bottom, 0.5));
        expect(layerRect(t).bottom, size.height);
      });

      _platformTest('keyboard down $tag: flat, square, white, 52', (t) async {
        await pump(t, size: size, scale: scale);
        final r = t.getRect(_bar());
        expect(r.height, 52);
        expect(r.bottom, size.height);
        expect(barBox(t).color, _white);
        expect(radius(t) ?? BorderRadius.zero, BorderRadius.zero);
        expect(layer(t), isNull);
      });
    }
  }

  _platformTest('iOS 26: the grey layer is there at every inset step, the bar '
      'stays on the keyboard and the corners follow the inset', (t) async {
    await pump(t, size: const Size(402, 874));
    for (var inset = 10.0; inset <= 308; inset += 10) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      expect(layer(t), _keyboardGrey, reason: 'inset $inset');
      expect(layerRect(t).top, closeTo(874 - inset, 0.5));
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
  });

  for (final (name, platform, ios26) in [
    ('iOS 18', TargetPlatform.iOS, false),
    ('Android', TargetPlatform.android, false),
  ]) {
    _platformTest(
      platform: platform,
      ios26: ios26,
      '$name keyboard up: white bar, square top, no grey layer',
      (t) async {
        await pump(t, size: const Size(402, 874), keyboard: 308);
        expect(barBox(t).color, _white);
        expect(radius(t) ?? BorderRadius.zero, BorderRadius.zero);
        // Not iOS 26: no grey; the layer stays opaque page white.
        expect(layer(t), _white);
      },
    );
  }

  _platformTest('tap target, label and VoiceOver unchanged', (t) async {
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
  });

  _platformTest('iOS 26: outside the rounded top corners is page white, never '
      'grey (Fable fix 2)', (t) async {
    await pump(t, size: const Size(402, 874), keyboard: 308);
    final r = t.getRect(_bar());
    final shot = (await t.runAsync(() async {
      final i = await captureImage(t.element(find.byType(RoutePickerPage)));
      return (i, (await i.toByteData())!);
    }))!;
    final img = shot.$1;
    final bytes = shot.$2;
    Color px(double x, double y) {
      final k = img.width / 402;
      final i = ((y * k).round() * img.width + (x * k).round()) * 4;
      return Color.fromARGB(
        bytes.getUint8(i + 3),
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
    }

    // Just inside the bar's bounding box at each top corner, outside the
    // arc of radius 27: must be the page white.
    expect(px(r.left + 1, r.top + 1), _white, reason: 'top-left outside arc');
    expect(px(r.right - 2, r.top + 1), _white, reason: 'top-right outside arc');
    // Just above the bar: white.
    expect(px(r.center.dx, r.top - 2), _white, reason: 'above the bar');
    // The bar itself: white; the corner radius makes it rounded (above).
    expect(radius(t)?.topLeft, const Radius.circular(_radius));
  });

  _platformTest('iOS 26 corner morph: radius never decreases with the inset, '
      '0 at 0 and 27 at full; height 52 -> 40 with no jump (Fable fix 3)', (
    t,
  ) async {
    await pump(t, size: const Size(402, 874));
    expect(radius(t)?.topLeft.x ?? 0, 0);
    expect(t.getSize(_bar()).height, 52);
    var lastR = 0.0;
    var lastH = 52.0;
    for (var inset = 2.0; inset <= 308; inset += 2) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      final rr = radius(t)?.topLeft.x ?? 0;
      final h = t.getSize(_bar()).height;
      expect(rr, greaterThanOrEqualTo(lastR), reason: 'inset $inset');
      expect(h, lessThanOrEqualTo(lastH), reason: 'inset $inset');
      expect(lastH - h, lessThanOrEqualTo(1.0), reason: 'jump at $inset');
      lastR = rr;
      lastH = h;
    }
    expect(lastR, _radius);
    expect(lastH, 40);
  });

  for (final scale in const [1.6, 2.0]) {
    _platformTest('320 wide @$scale: pin and label inside the rounded bar, no '
        'overflow (Fable fix 5)', (t) async {
      await pump(t, size: const Size(320, 568), keyboard: 216, scale: scale);
      expect(t.takeException(), isNull);
      final bar = t.getRect(_bar());
      expect(radius(t)?.topLeft, const Radius.circular(_radius));
      for (final f in [
        find.descendant(of: _bar(), matching: find.byType(Icon)),
        find.descendant(of: _bar(), matching: find.byType(Text)),
      ]) {
        final c = t.getRect(f);
        expect(c.left, greaterThanOrEqualTo(bar.left + _radius));
        expect(c.right, lessThanOrEqualTo(bar.right - _radius));
        expect(c.top, greaterThanOrEqualTo(bar.top));
        expect(c.bottom, lessThanOrEqualTo(bar.bottom));
      }
    });
  }

  _platformTest('iOS 26 keyboard up: thin light edge on top and sides, none '
      'at the bottom; keyboard down: no edge', (t) async {
    await pump(t, size: const Size(402, 874), keyboard: 308);
    final b = barBox(t).border! as Border;
    for (final side in [b.top, b.left, b.right]) {
      expect(side.color, _edge);
      expect(side.width, closeTo(_edgeWidth, 0.01));
      expect(side.style, BorderStyle.solid);
    }
    expect(b.bottom.style, BorderStyle.none);
    t.view.viewInsets = FakeViewPadding.zero;
    await t.pumpAndSettle();
    expect(barBox(t).border, isNull);
  });

  // Goldens per variant (Fable): the bottom of Plan your ride with the
  // keyboard area (the keyboard itself is Apple's and not drawn in tests).
  for (final (file, platform, ios26, kb) in [
    ('ios26_keyboard_up', TargetPlatform.iOS, true, 308.0),
    ('ios26_keyboard_down', TargetPlatform.iOS, true, 0.0),
    ('ios18_keyboard_up', TargetPlatform.iOS, false, 308.0),
    ('android_keyboard_up', TargetPlatform.android, false, 308.0),
  ]) {
    _platformTest(platform: platform, ios26: ios26, 'golden $file', (t) async {
      await pump(t, size: const Size(402, 874), keyboard: kb);
      await expectLater(
        find.byType(RoutePickerPage),
        matchesGoldenFile('goldens/map_bar_one_piece_$file.png'),
      );
    });
  }
}
