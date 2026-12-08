// CHOOSE-MAP-KEYBOARD-DOWN-ONLY (owner 2026-12-08): keyboard up, no Choose
// on map bar and no grey layer (the page and what is painted behind the
// keyboard are white, opaque); keyboard down, the white bar sits at the
// bottom above the safe area. (Replaces the 2026-12-06 grey-gap rules.)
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

  final bar = find.byKey(const ValueKey('route-picker-map-bar'));

  testWidgets('keyboard open: no bar, white behind the keyboard', (t) async {
    await pump(t, keyboard: 300);
    expect(bar, findsNothing);
    expect(scaffoldBg(t), Colors.white);
    expect(scaffoldBg(t).a, 1.0);
    final body = t.widget<ColoredBox>(
      find.byKey(const ValueKey('route-picker-body-white')),
    );
    expect(body.color, Colors.white);
  });

  testWidgets('keyboard closed: page background white', (t) async {
    await pump(t);
    expect(scaffoldBg(t), Colors.white);
  });

  testWidgets('keyboard closed: bar at the bottom, white through safe area', (
    t,
  ) async {
    await pump(t, safe: 34);
    final r = t.getRect(bar);
    expect(r.bottom, 844);
    expect(r.height, 52 + 34);
    expect(r.width, 390);
    final c = t.widget<Container>(
      find.descendant(of: bar, matching: find.byType(Container)).first,
    );
    expect((c.decoration! as BoxDecoration).color, Colors.white);
    final pin = t.getRect(
      find.descendant(of: bar, matching: find.byIcon(Icons.location_on)),
    );
    // Pin and label above the safe area, centred in the 52 pt.
    expect(pin.bottom, lessThanOrEqualTo(844 - 34));
    expect(pin.center.dy, closeTo(r.top + 26, 1));
  });

  testWidgets('bar gone in every keyboard frame, back when it is down', (
    t,
  ) async {
    await pump(t, safe: 34);
    for (final inset in <double>[0, 2, 50, 150, 300, 150, 2, 0]) {
      t.view.viewInsets = FakeViewPadding(bottom: inset * 3);
      await t.pump();
      expect(
        bar,
        inset == 0 ? findsOneWidget : findsNothing,
        reason: 'inset $inset',
      );
      expect(scaffoldBg(t), Colors.white, reason: 'inset $inset');
      if (inset == 0) expect(t.getRect(bar).bottom, 844);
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
      final s = t.state<ScrollableState>(
        find.descendant(of: list.first, matching: find.byType(Scrollable)),
      );
      final last = t.widget<ListView>(list.first).padding as EdgeInsets;
      if (k == 0) {
        expect(last.bottom, greaterThanOrEqualTo(844 - t.getRect(bar).top));
      } else {
        // Keyboard up: no bar, so no room kept for it (no gap).
        expect(last.bottom, 24, reason: 'keyboard $k');
      }
      expect(s.position.pixels, s.position.maxScrollExtent);
    }
  });
}
