import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_card_slot.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_card_story.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// HOME CARDS F1 + F3 on the real Home: home.dart changes by one call only,
/// and the story's swipe never reaches the sheet's tab swipe while a
/// vertical drag on the card still moves the sheet one stop.
void main() {
  group('F1 home_dart_line_budget', () {
    test('home.dart <= 1442 lines and calls the slot once, not today\'s '
        'card directly', () {
      final source = File(
        'lib/features/home/presentation/home.dart',
      ).readAsLinesSync();
      expect(source.length, lessThanOrEqualTo(1442));
      final text = source.join('\n');
      expect(RegExp(r'homeCardSlot\(').allMatches(text), hasLength(1));
      expect(text.contains('AdvanceBookingCard('), isFalse);
    });

    test('the story lives in its own files under widgets/home_cards', () {
      for (final f in [
        'home_card_slot.dart',
        'home_card_story.dart',
        'home_wide_card.dart',
        'home_cards_config.dart',
      ]) {
        expect(
          File(
            'lib/features/home/presentation/widgets/home_cards/$f',
          ).existsSync(),
          isTrue,
          reason: f,
        );
      }
    });
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..status = RideStatus.idle
      ..suppressRestore = false;
  });
  tearDown(HomeCardsSettings.debugReset);

  Map<String, Object?> lang(String s) => {'sv': s, 'en': s, 'fr': s};
  HomeCard card(String id) => HomeCard.fromJson({
    'id': id,
    'kind': 'default',
    'on': true,
    'order': 1,
    'title': lang('Title $id'),
    'body': lang('Body $id'),
    'button': lang('Go $id'),
    'action': 'open_schedule',
    'colour': '#2D5878',
  })!;

  final sheetFinder = find.byKey(const ValueKey('home-sheet-surface'));

  Future<void> frames(WidgetTester t, int n, {int ms = 100}) async {
    for (var i = 0; i < n; i++) {
      await t.pump(Duration(milliseconds: ms));
    }
  }

  int homeTab(WidgetTester t) => t
      .widget<LiquidGlassNavRow>(
        find.descendant(
          of: find.byKey(
            const ValueKey('home-tab-bar-surface'),
            skipOffstage: false,
          ),
          matching: find.byType(LiquidGlassNavRow, skipOffstage: false),
          skipOffstage: false,
        ),
      )
      .selectedIndex;

  Future<void> pumpHome(WidgetTester t, {bool cards = true}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    if (cards) {
      HomeCardsSettings.enabled = true;
      HomeCardsSettings.config.value = HomeCardsConfig(
        serve: true,
        cards: [card('a'), card('b'), card('c')],
      );
    }
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 62, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await frames(t, 10);
  }

  Future<void> done(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  }

  String current(WidgetTester t) =>
      t.state<HomeCardStoryState>(find.byType(HomeCardStory)).currentId;

  testWidgets('switch ON on the real Home: the story sits in the Plan ahead '
      'slot', (t) async {
    await pumpHome(t);
    expect(find.byType(HomeCardSlot), findsOneWidget);
    expect(find.byType(HomeCardStory), findsOneWidget);
    await done(t);
  });

  testWidgets('switch OFF on the real Home: today\'s card, no slot', (
    t,
  ) async {
    await pumpHome(t, cards: false);
    expect(find.byType(AdvanceBookingCard), findsOneWidget);
    expect(find.byType(HomeCardSlot), findsNothing);
    await done(t);
  });

  testWidgets('left_swipe_on_card_not_payment_tab: the swipe changes only '
      'the card', (t) async {
    await pumpHome(t);
    expect(homeTab(t), HomeTabs.home);
    final top = t.getRect(sheetFinder).top;
    expect(current(t), 'a');
    await t.flingFrom(
      t.getCenter(find.byType(HomeCardStory)),
      const Offset(-200, 0),
      1000,
    );
    await frames(t, 12);
    expect(homeTab(t), HomeTabs.home);
    expect(current(t), 'b');
    expect(t.getRect(sheetFinder).top, closeTo(top, 0.5));
    await done(t);
  });

  testWidgets('control: a left swipe on the sheet outside the card still '
      'opens Payment', (t) async {
    await pumpHome(t);
    final where = t.getRect(find.text('Where to?').first);
    await t.flingFrom(where.center, const Offset(-200, 0), 1000);
    await frames(t, 12);
    expect(homeTab(t), HomeTabs.payment);
    await done(t);
  });

  testWidgets('vertical_drag_on_card_moves_sheet_one_stop', (t) async {
    await pumpHome(t);
    final down = t.getRect(sheetFinder).top;
    await t.flingFrom(
      t.getCenter(find.byType(HomeCardStory)),
      const Offset(0, -80),
      2000,
    );
    await frames(t, 15);
    expect(t.getRect(sheetFinder).top, closeTo(0, 1));
    expect(current(t), 'a');
    await t.flingFrom(
      t.getCenter(find.byType(HomeCardStory)),
      const Offset(0, 80),
      2000,
    );
    await frames(t, 15);
    expect(t.getRect(sheetFinder).top, closeTo(down, 1));
    expect(homeTab(t), HomeTabs.home);
    await done(t);
  });
}
