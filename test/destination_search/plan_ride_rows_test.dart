// Plan your ride step 4 (Fable 2026-12-06, mockup v5): Recent and typed
// search rows carry their km in the left column, centred under the icon;
// no km on the right. Name bold (w600) on one line, the address lighter
// below. A row without km shows the icon alone at the same height. The
// whole row speaks once: "name, address, km".
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/destination_search/data/place_road_ratio_store.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Owner 2026-12-06 (mockup-text-colors-v2): recent rows: name + clock
// black, address + km dark grey.
const _black = RiderLook.ink;
const _darkGrey = Color(0xFF3F3F3F);
const _here = GeoPoint(59.3326, 18.0649); // Sergels torg
const _odenplan = 'Odenplan 1, 113 22 Stockholm';
const _gamla = 'Gamla stan 3, 111 29 Stockholm';

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PlaceRoadRatioStore.shared.clearMemory();
  });

  Future<void> pump(
    WidgetTester tester, {
    String? title,
    String field = 'destination',
    bool locked = false,
    double width = 390,
    double scale = 1,
  }) async {
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = Size(width * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: RoutePickerPage(
          pageTitle: title,
          pickupAddress: 'Sergels torg 1, Stockholm',
          destinationAddress: locked ? 'Slussen 1' : '',
          stops: const [],
          stopsSupported: true,
          pickupLocked: locked,
          initialField: field,
          capture: EarlyInputCapture(),
          here: _here,
          homeAddress: null,
          workAddress: null,
          recent: const [_odenplan, _gamla],
          recentPoints: const {_odenplan: GeoPoint(59.3430, 18.0496)},
          onSetFavourite: (_) async => null,
          onPickOnMap: ({required pickup, required address}) async => null,
          onFinish: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder inRow(String row, Finder f) =>
      find.descendant(of: _key(row), matching: f);

  Text textOf(WidgetTester t, String row, String text) =>
      t.widget<Text>(inRow(row, find.text(text)));

  void kmUnderIcon(WidgetTester tester, String row, String km) {
    final icon = tester.getRect(
      inRow(row, find.byKey(const ValueKey('route-picker-row-icon'))),
    );
    final kmRect = tester.getRect(inRow(row, find.text(km)));
    expect((kmRect.center.dx - icon.center.dx).abs(), lessThan(1), reason: row);
    expect(kmRect.top, greaterThanOrEqualTo(icon.bottom - 0.5), reason: row);
    final titleLeft = tester
        .getRect(
          inRow(row, find.byKey(const ValueKey('route-picker-row-title'))),
        )
        .left;
    expect(kmRect.right, lessThanOrEqualTo(titleLeft), reason: row);
    // Nothing on the right: the km is the only km text in the row.
    expect(inRow(row, find.textContaining('km')), findsOneWidget, reason: row);
  }

  testWidgets('recent: km under the clock, left of the title', (tester) async {
    await pump(tester);
    kmUnderIcon(tester, 'route-picker-recent-0', '1.4 km');
  });

  testWidgets('recent: name w600 one line, address lighter w400', (
    tester,
  ) async {
    await pump(tester);
    final name = textOf(tester, 'route-picker-recent-0', 'Odenplan 1');
    expect(name.style!.fontWeight, FontWeight.w600);
    expect(name.maxLines, 1);
    expect(name.overflow, TextOverflow.ellipsis);
    final address = tester.widget<Text>(
      inRow('route-picker-recent-0', find.textContaining('113 22')),
    );
    expect(address.style!.fontWeight, FontWeight.w400);
    expect(address.style!.color, _darkGrey);
    expect(name.style!.color, _black);
    expect(address.maxLines, 1);
  });

  testWidgets('km text: 11 pt floor, dark grey', (tester) async {
    await pump(tester);
    final km = textOf(tester, 'route-picker-recent-0', '1.4 km');
    expect(km.style!.fontSize, 11);
    expect(km.style!.color, _darkGrey);
  });

  // Owner 2026-12-27 (APPROVED-plan-your-ride): the thin clock of the Home
  // sheet replaces the drawn sticker.
  testWidgets('recent: the clock is the thin clock of the Home sheet', (
    tester,
  ) async {
    await pump(tester);
    final clock = tester.widget<SvgPicture>(
      inRow('route-picker-recent-0', find.byType(SvgPicture)),
    );
    expect(
      (clock.bytesLoader as SvgAssetLoader).assetName,
      AppAssets.clockLine,
    );
    expect(
      inRow('route-picker-recent-0', find.byType(RiderStickerIcon)),
      findsNothing,
    );
  });

  testWidgets('no km: clock only, same height', (tester) async {
    await pump(tester);
    expect(
      inRow('route-picker-recent-1', find.textContaining('km')),
      findsNothing,
    );
    expect(
      inRow(
        'route-picker-recent-1',
        find.byKey(const ValueKey('route-picker-row-icon')),
      ),
      findsOneWidget,
    );
    expect(
      tester.getSize(_key('route-picker-recent-1')).height,
      tester.getSize(_key('route-picker-recent-0')).height,
    );
  });

  testWidgets('the Recent heading stays', (tester) async {
    await pump(tester);
    expect(find.text('Recent'), findsOneWidget);
  });

  testWidgets('one spoken label: name, address, km', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(
      find.bySemanticsLabel(RegExp(r'^Odenplan 1, .*113 22.*, 1\.4 km$')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'^Gamla stan 3, .*111 29[^,]*$')),
      findsOneWidget,
    );
    handle.dispose();
  });

  for (final (width, scale) in [(320.0, 1.3), (320.0, 2.0), (390.0, 2.0)]) {
    testWidgets('$width pt at text $scale: no overflow', (tester) async {
      await pump(tester, width: width, scale: scale);
      expect(tester.takeException(), isNull);
      expect(
        inRow('route-picker-recent-0', find.text('1.4 km')),
        findsOneWidget,
      );
    });
  }

  testWidgets('all three callers show the same row', (tester) async {
    for (final (title, field, locked) in [
      (null, 'destination', false),
      ('Change route', 'destination', true),
      ('Adjust pickup', 'pickup', false),
    ]) {
      await pump(tester, title: title, field: field, locked: locked);
      kmUnderIcon(tester, 'route-picker-recent-0', '1.4 km');
    }
  });

  testWidgets('typed search result: own icon with km under it', (tester) async {
    await pump(tester);
    await tester.enterText(_key('route-picker-field-destination'), 'Zzqx väg');
    await tester.pump(RoutePickerPage.suggestDebounce);
    await tester.pumpAndSettle();
    final km = find.descendant(
      of: _key('route-picker-row-0'),
      matching: find.textContaining('km'),
    );
    expect(km, findsOneWidget);
    kmUnderIcon(tester, 'route-picker-row-0', tester.widget<Text>(km).data!);
    expect(
      inRow(
        'route-picker-row-0',
        find.byWidgetPredicate(
          (w) => w is RiderStickerIcon && w.sticker == RiderSticker.pin,
        ),
      ),
      findsOneWidget,
    );
  });

  group('step 5: approximate road km', () {
    testWidgets('5e: a priced trip from here shows its road km', (
      tester,
    ) async {
      await PlaceRoadRatioStore.shared.record(
        address: _odenplan,
        from: _here,
        to: const GeoPoint(59.3430, 18.0496),
        roadMeters: 2100,
      );
      await pump(tester);
      expect(
        inRow('route-picker-recent-0', find.text('2.1 km')),
        findsOneWidget,
      );
      // Not priced: straight km as before (none for a recent without point).
      expect(
        inRow('route-picker-recent-1', find.textContaining('km')),
        findsNothing,
      );
    });

    testWidgets('5e: a saved store on disk is read when the page opens', (
      tester,
    ) async {
      await PlaceRoadRatioStore.shared.record(
        address: _odenplan,
        from: _here,
        to: const GeoPoint(59.3430, 18.0496),
        roadMeters: 2100,
      );
      PlaceRoadRatioStore.shared.clearMemory();
      await pump(tester);
      expect(
        inRow('route-picker-recent-0', find.text('2.1 km')),
        findsOneWidget,
      );
    });

    testWidgets('5f: building the list makes no API call', (tester) async {
      await PlaceRoadRatioStore.shared.record(
        address: _odenplan,
        from: _here,
        to: const GeoPoint(59.3430, 18.0496),
        roadMeters: 2100,
      );
      final search = AppScope.instance.destinationSearch;
      final before = search.suggestRequests;
      await pump(tester);
      await pump(tester, width: 320, scale: 1.3);
      expect(search.suggestRequests - before, 0);
    });

    // 5e (Choose your ride never reads the store) is the behaviour test
    // test/ride_selection/quote_road_store_neutral_test.dart.
  });
}
