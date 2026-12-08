// Owner 2026-12-06 (phone screenshot owner-phone-map-bar-gap.png): the iOS
// keyboard has rounded top corners drawn a little inside its frame, so a
// white strip showed between the grey "Choose on map" bar and the keyboard.
// While the keyboard is open, what is painted behind it must be the bar
// grey #E2E4E6 (opaque, so the light keyboard guarantee stays); closed, the
// page stays white.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<void> pump(
    WidgetTester t, {
    double keyboard = 0,
    double safe = 0,
  }) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    t.view.padding = FakeViewPadding(bottom: safe * 3);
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
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Color scaffoldBg(WidgetTester t) => t
      .widget<Scaffold>(
        find.descendant(
          of: find.byType(RoutePickerPage),
          matching: find.byType(Scaffold),
        ),
      )
      .backgroundColor!;

  testWidgets('keyboard open: grey behind the keyboard, below the bar', (
    t,
  ) async {
    await pump(t, keyboard: 300);
    final bar = t.getRect(find.byKey(const ValueKey('route-picker-map-bar')));
    expect(bar.bottom, 844 - 300);
    // The Scaffold paints its background over the full screen, including the
    // inset area under the keyboard; that is what shows at its corners.
    expect(
      t
          .widget<ColoredBox>(
            find.byKey(const ValueKey('route-picker-keyboard-layer')),
          )
          .color,
      const Color(0xFFFFFFFF),
    );
    expect(scaffoldBg(t).a, 1.0);
    // The page itself, above the keyboard, is still white.
    final body = t.widget<ColoredBox>(
      find.byKey(const ValueKey('route-picker-body-white')),
    );
    expect(body.color, Colors.white);
  });

  testWidgets('keyboard closed: page background white', (t) async {
    await pump(t);
    expect(scaffoldBg(t), Colors.white);
  });

  final bar = find.byKey(const ValueKey('route-picker-map-bar'));

  testWidgets('keyboard closed: bar at the bottom, grey through safe area', (
    t,
  ) async {
    await pump(t, safe: 34);
    final r = t.getRect(bar);
    expect(r.bottom, 844); // grey reaches the bottom edge
    expect(r.height, 52 + 34); // closed: unchanged size
    expect(r.width, 390);
    final c = t.widget<Container>(
      find.descendant(of: bar, matching: find.byType(Container)).first,
    );
    expect((c.decoration! as BoxDecoration).color, const Color(0xFFFFFFFF));
    // Pin and label sit above the safe area.
    final pin = t.getRect(
      find.descendant(of: bar, matching: find.byIcon(Icons.location_on)),
    );
    expect(pin.bottom, lessThanOrEqualTo(844 - 34));
    // Closed: content centred in the 52 pt above the safe area.
    expect(pin.center.dy, closeTo(r.top + 26, 1));
  });

  testWidgets('bar rides on the keyboard edge in every frame', (t) async {
    await pump(t, safe: 34);
    for (final inset in <double>[0, 50, 150, 225, 300, 150, 0]) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      expect(t.getRect(bar).bottom, 844 - inset, reason: 'inset $inset');
      if (inset > 0) {
        expect(
          t
              .widget<ColoredBox>(
                find.byKey(const ValueKey('route-picker-keyboard-layer')),
              )
              .color,
          const Color(0xFFFFFFFF),
        );
      }
    }
  });

  testWidgets('list content scrolls above the bar, never under it', (t) async {
    for (final k in <double>[0, 300]) {
      await pump(t, keyboard: k, safe: 34);
      final list = find.descendant(
        of: find.byType(RoutePickerPage),
        matching: find.byType(ListView),
      );
      await t.drag(list.first, const Offset(0, -5000));
      await t.pumpAndSettle();
      final top = t.getRect(bar).top;
      final s = t.state<ScrollableState>(
        find.descendant(of: list.first, matching: find.byType(Scrollable)),
      );
      final last = t.widget<ListView>(list.first).padding as EdgeInsets;
      expect(
        last.bottom,
        greaterThanOrEqualTo(844 - top - k),
        reason: 'keyboard $k',
      );
      expect(s.position.pixels, s.position.maxScrollExtent);
    }
  });

  testWidgets('shorter bar, pin and text low near the keyboard edge', (
    t,
  ) async {
    await pump(t, keyboard: 300);
    final r = t.getRect(bar);
    expect(r.height, 40);
    final pin = t.getRect(
      find.descendant(of: bar, matching: find.byIcon(Icons.location_on)),
    );
    expect(pin.bottom, greaterThanOrEqualTo(r.bottom - 8));
    expect(pin.center.dy, greaterThan(r.center.dy));
  });

  testWidgets('size changes smoothly with the inset, no jump', (t) async {
    await pump(t, safe: 34);
    var last = t.getRect(bar).height;
    for (var k = 2.0; k <= 300; k += 2) {
      t.view.viewInsets = FakeViewPadding(bottom: k * 3);
      await t.pump();
      final h = t.getRect(bar).height;
      expect((h - last).abs(), lessThanOrEqualTo(2.5), reason: 'inset $k');
      last = h;
    }
    expect(last, 40);
  });
}
