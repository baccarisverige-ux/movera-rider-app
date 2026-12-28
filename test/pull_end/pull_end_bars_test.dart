// Pull up at the end on the pages with a bar over the list: the sheet opens
// first, the bar and the buttons never move, the ring stands above them.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_bar_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/real_fonts.dart';

RenderPullEnd _end(WidgetTester t, Finder list) =>
    t
            .renderObjectList(
              find.descendant(
                of: list,
                matching: find.byWidgetPredicate(
                  (w) => '${w.runtimeType}' == '_PullEndPicture',
                ),
              ),
            )
            .first
        as RenderPullEnd;

ScrollPosition _position(WidgetTester t, Finder list) => t
    .state<ScrollableState>(
      find
          .descendant(
            of: list,
            matching: find.byWidgetPredicate((w) => w is Scrollable),
          )
          .first,
    )
    .position;

Future<TestGesture> _up(WidgetTester t, Offset at, double way) async {
  final finger = await t.startGesture(at);
  for (var gone = 0.0; gone < way; gone += 10) {
    await finger.moveBy(const Offset(0, -10));
    await t.pump(const Duration(milliseconds: 16));
  }
  return finger;
}

Future<void> _frames(WidgetTester t, int n) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void _phone(WidgetTester t, [Size size = const Size(402, 874)]) {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(top: 62, bottom: 34)
    ..viewPadding = const FakeViewPadding(top: 62, bottom: 34);
  addTearDown(t.view.reset);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Home: the sheet opens first; fully open it pulls, the bottom '
      'bar stands still and the ring is above it', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    // Home's cards are fitted to the phone; only with large text the open
    // sheet has a list.
    _phone(t, const Size(320, 568));
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          scrollBehavior: const MoveraScrollBehavior(),
          home: const Home(),
        ),
      ),
    );
    await _frames(t, 10);
    AppScope.instance.promotion.value = null;
    await _frames(t, 15);
    final list = find.byType(HomeSheetScroll);
    final bar = find.byKey(const ValueKey('home-tab-bar-surface'));
    final still = t.getRect(bar);
    // Low: a finger up opens it, nothing pulls.
    final open = await _up(t, const Offset(160, 455), 60);
    expect(
      t
          .renderObjectList<RenderPullEnd>(
            find.byWidgetPredicate(
              (w) => '${w.runtimeType}' == '_PullEndPicture',
            ),
          )
          .where((e) => e.look.pull != 0),
      isEmpty,
    );
    await open.up();
    await _frames(t, 10);
    if (list.evaluate().isEmpty) {
      await t.tap(find.byTooltip('Toggle home panel').first);
      await _frames(t, 15);
    }
    final position = _position(t, list);
    position.jumpTo(position.maxScrollExtent);
    await t.pump();
    final finger = await _up(t, const Offset(160, 400), 200);
    final look = _end(t, list).look;
    expect(look.pull, greaterThan(80));
    expect(t.getRect(bar), still);
    // The line where Home's content ends over the bar.
    expect(look.floor, 568 - HomeSheetScroll.contentEndFromBottom(34));
    expect(look.floor, lessThan(still.top));
    await finger.up();
    await _frames(t, 15);
    expect(look.pull, 0);
    expect(t.getRect(bar), still);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a tab over the bottom bar: the ring is above the bar', (
    t,
  ) async {
    _phone(t);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          scrollBehavior: const MoveraScrollBehavior(),
          home: RiderTabScope(
            goHome: () {},
            child: RiderTabBarPage(
              child: ListView(
                key: const ValueKey('list'),
                children: List.filled(30, const SizedBox(height: 60)),
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(t, 2);
    final list = find.byKey(const ValueKey('list'));
    _position(t, list).jumpTo(_position(t, list).maxScrollExtent);
    await t.pump();
    final finger = await _up(t, const Offset(200, 600), 150);
    expect(_end(t, list).look.pull, greaterThan(60));
    expect(
      _end(t, list).look.floor,
      t.getTopLeft(find.byKey(const ValueKey('rider-tab-page-content-end'))).dy,
    );
    await finger.up();
    await _frames(t, 15);
  });

  testWidgets('Choose a ride: the sheet opens first; fully open its list '
      'pulls, the payment part and Book stand still', (t) async {
    v38PinClock();
    addTearDown(v38UnpinClock);
    await pumpV38(
      t,
      size: const Size(402, 874),
      top: 62,
      bottom: 34,
      language: 'en',
      textScale: 1,
    );
    await v38JumpTo(t, 'middle');
    final list = find.byKey(const ValueKey('select-ride-list'));
    final foot = find.byKey(const ValueKey('select-ride-footer-drag'));
    final sheet = v38Sheet(t);
    final middle = sheet.controller!.size;
    var finger = await _up(t, t.getTopLeft(list) + const Offset(200, 60), 60);
    expect(sheet.controller!.size, greaterThan(middle));
    expect(_end(t, list).look.pull, 0);
    await finger.up();
    await _frames(t, 10);
    await v38JumpTo(t, 'high');
    final still = t.getRect(foot);
    _position(t, list).jumpTo(_position(t, list).maxScrollExtent);
    await _frames(t, 3);
    finger = await _up(t, const Offset(200, 500), 200);
    final look = _end(t, list).look;
    expect(look.pull, greaterThan(80));
    expect(sheet.controller!.size, sheet.maxChildSize);
    expect(t.getRect(foot), still);
    expect(look.floor, closeTo(still.top, 1));
    await finger.up();
    await _frames(t, 15);
    expect(look.pull, 0);
    expect(t.takeException(), isNull);
    await v38Close(t);
  });
}
