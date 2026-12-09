import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/features/content/presentation/content_banners.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_card_slot.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_card_story.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_wide_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_layout.dart';

/// HOME CARDS R-5 + K-R (rider): the slot in today's Plan ahead space.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(HomeCardsSettings.debugReset);

  Map<String, Object?> lang(String s) => {'sv': s, 'en': s, 'fr': s};

  HomeCard card(String id, {HomeCardAction? action, String? image}) =>
      HomeCard.fromJson({
        'id': id,
        'kind': 'default',
        'on': true,
        'order': 1,
        'title': lang('Title $id'),
        'body': lang('Body $id'),
        'button': lang('Go $id'),
        'action': switch (action ?? HomeCardAction.openPlanRide) {
          HomeCardAction.openSchedule => 'open_schedule',
          HomeCardAction.openPlanRide => 'open_plan_ride',
          HomeCardAction.openSafety => 'open_safety',
          HomeCardAction.openPromotionDetails => 'open_promotion_details',
          HomeCardAction.openBannerDetails => 'open_banner_details',
        },
        'colour': '#2D5878',
        if (image != null) 'imageUrl': image,
        if (image != null) 'alt': lang('Picture $id'),
      })!;

  void serve(List<HomeCard> cards, {bool on = true}) {
    HomeCardsSettings.enabled = true;
    HomeCardsSettings.config.value = HomeCardsConfig(serve: on, cards: cards);
  }

  Future<void> pumpSlot(
    WidgetTester t, {
    VoidCallback? onOpenSchedule,
    VoidCallback? onOpenPlanRide,
    VoidCallback? onOpenSafety,
    VoidCallback? onOpenPromotionDetails,
    List<ContentItem> banners = const [],
    double shrink = 0,
    bool tickers = true,
    bool reduce = false,
    bool screenReader = false,
  }) async {
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: reduce,
                accessibleNavigation: screenReader,
              ),
              child: Scaffold(
                body: TickerMode(
                  enabled: tickers,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 300, 18, 0),
                    // Unbounded height, as in Home's sheet column.
                    child: OverflowBox(
                      maxHeight: double.infinity,
                      alignment: Alignment.topCenter,
                      child: HomeSheetFit(
                        shrink: shrink,
                        child: HomeCardSlot(
                          onOpenSchedule: onOpenSchedule ?? () {},
                          onOpenPlanRide: onOpenPlanRide,
                          onOpenSafety: onOpenSafety,
                          onOpenPromotionDetails: onOpenPromotionDetails,
                          banners: banners,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  /// Fake time in 50 ms frames (a story needs frames to tick).
  Future<void> wait(WidgetTester t, int ms) async {
    for (var left = ms; left > 0; left -= 50) {
      await t.pump(Duration(milliseconds: left < 50 ? left : 50));
    }
  }

  Finder shown() => find.byWidgetPredicate(
    (w) => w is HomeWideCard && w.key == ValueKey('home-card-${w.card.id}'),
  );
  String current(WidgetTester t) =>
      t.state<HomeCardStoryState>(find.byType(HomeCardStory)).currentId;

  group('switch OFF = exactly today', () {
    testWidgets('build switch OFF: homeCardSlot() IS today\'s card', (t) async {
      final key = GlobalKey();
      void open() {}
      final w = homeCardSlot(key: key, onOpenSchedule: open);
      expect(w, isA<AdvanceBookingCard>());
      expect(w.key, key);
      expect((w as AdvanceBookingCard).onOpenSchedule, open);
    });

    testWidgets('build switch ON but server serve OFF: today\'s card', (
      t,
    ) async {
      serve([card('a'), card('b')], on: false);
      await pumpSlot(t);
      expect(find.byType(AdvanceBookingCard), findsOneWidget);
      expect(find.byType(HomeCardStory), findsNothing);
    });

    testWidgets('served with 0 valid cards: today\'s card (Plan ahead '
        'fallback)', (t) async {
      serve([]);
      await pumpSlot(t);
      expect(find.byType(AdvanceBookingCard), findsOneWidget);
      expect(find.byType(HomeWideCard), findsNothing);
    });

    testWidgets('serve_off_home_equals_today: the banner row is drawn as '
        'today while not serving, and not drawn while serving', (t) async {
      expect(ContentBanners.drawnOnHome, isTrue);
      serve([card('a')], on: false);
      expect(ContentBanners.drawnOnHome, isTrue);
      serve([card('a')]);
      expect(ContentBanners.drawnOnHome, isFalse);
    });
  });

  testWidgets('one_card_no_bars_no_timer', (t) async {
    serve([card('a')]);
    await pumpSlot(t);
    expect(find.byKey(const ValueKey('home-card-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-card-bars')), findsNothing);
    expect(find.byType(HomeCardStory), findsNothing);
    await wait(t, 20000);
    expect(find.byKey(const ValueKey('home-card-a')), findsOneWidget);
  });

  testWidgets('three_cards_three_bars_4s', (t) async {
    serve([card('a'), card('b'), card('c')]);
    await pumpSlot(t);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-card-bars')),
        matching: find.byKey(const ValueKey('home-card-bar')),
      ),
      findsNWidgets(3),
    );
    expect(current(t), 'a');
    await wait(t, 3900);
    expect(current(t), 'a');
    await wait(t, 200);
    expect(current(t), 'b');
    await wait(t, 4100);
    expect(current(t), 'c');
    // Wraps round.
    await wait(t, 4100);
    expect(current(t), 'a');
  });

  testWidgets('switch_takes_900ms: old fades + slides left, new comes in '
      'from the right; texts never overlap', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t);
    while (current(t) == 'a') {
      await t.pump(const Duration(milliseconds: 10));
    }
    await t.pump();
    await wait(t, 450);
    // Both drawn mid-switch, old left of its rest, new right of it.
    final a = find.byKey(const ValueKey('home-card-a'));
    final b = find.byKey(const ValueKey('home-card-b'));
    expect(a, findsOneWidget);
    expect(b, findsOneWidget);
    final rest = t.getRect(find.byType(HomeCardStory)).left;
    expect(t.getRect(a).left, lessThan(rest));
    expect(t.getRect(b).left, greaterThan(rest));
    // Texts never overlap: the old text is gone before the new text shows.
    double opacityOf(Finder f) => t
        .widgetList<FadeTransition>(
          find.ancestor(of: f, matching: find.byType(FadeTransition)),
        )
        .fold(1.0, (o, w) => o * w.opacity.value);
    expect(
      opacityOf(find.text('Title a')) + opacityOf(find.text('Title b')),
      lessThanOrEqualTo(1.0001),
    );
    await wait(t, 500);
    expect(a, findsNothing);
    expect(b, findsOneWidget);
  });

  testWidgets('touch_pauses: no switch while a finger is down', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t);
    await wait(t, 2000);
    final g = await t.startGesture(t.getCenter(find.byType(HomeCardStory)));
    await wait(t, 10000);
    expect(current(t), 'a');
    await g.up();
    await wait(t, 2500);
    expect(current(t), 'b');
  });

  testWidgets('swipe changes the card both ways', (t) async {
    serve([card('a'), card('b'), card('c')]);
    await pumpSlot(t);
    final at = t.getCenter(find.byType(HomeCardStory));
    await t.flingFrom(at, const Offset(-150, 0), 900);
    await wait(t, 1000);
    expect(current(t), 'b');
    await t.flingFrom(at, const Offset(150, 0), 900);
    await wait(t, 1000);
    expect(current(t), 'a');
    await t.flingFrom(at, const Offset(150, 0), 900);
    await wait(t, 1000);
    expect(current(t), 'c');
  });

  testWidgets('reduce_motion_no_autoplay: manual swipe still works, the '
      'switch is instant', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t, reduce: true);
    await wait(t, 20000);
    expect(current(t), 'a');
    await t.flingFrom(
      t.getCenter(find.byType(HomeCardStory)),
      const Offset(-150, 0),
      900,
    );
    await t.pump();
    expect(current(t), 'b');
    expect(find.byKey(const ValueKey('home-card-a')), findsNothing);
  });

  testWidgets('no_autoplay_screen_reader', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t, screenReader: true);
    await wait(t, 20000);
    expect(current(t), 'a');
  });

  testWidgets('no_rotation_other_tab (Home without tickers)', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t, tickers: false);
    await wait(t, 20000);
    expect(current(t), 'a');
  });

  testWidgets('no_rotation_pushed_page, resumes_when_visible_again', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t);
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      nav.push(
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => const Scaffold(body: Text('Over')),
          transitionDuration: Duration.zero,
        ),
      ),
    );
    await t.pump();
    await wait(t, 20000);
    nav.pop();
    await t.pump();
    expect(current(t), 'a');
    await wait(t, 4300);
    expect(current(t), 'b');
  });

  testWidgets('no_rotation_background', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await wait(t, 20000);
    expect(current(t), 'a');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    await wait(t, 4300);
    expect(current(t), 'b');
  });

  testWidgets('no_rotation_sheet_below_stop (card off screen)', (t) async {
    serve([card('a'), card('b')]);
    await pumpSlot(t);
    // Move the slot below the screen's bottom edge.
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: 18,
                  right: 18,
                  top: 860,
                  child: HomeCardSlot(onOpenSchedule: () {}),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await wait(t, 20000);
    expect(current(t), 'a');
  });

  group('size (H1/H3): today\'s space, shrinks with the fit rule', () {
    for (final shrink in [0.0, 1.0]) {
      testWidgets('slot_height_equals_today_and_shrinks_with_fit '
          '(shrink $shrink)', (t) async {
        await pumpSlot(t, shrink: shrink);
        final today = t.getSize(find.byType(AdvanceBookingCard)).height;
        serve([card('a'), card('b')]);
        await pumpSlot(t, shrink: shrink);
        final slot = t.getSize(find.byType(HomeCardSlot)).height;
        expect(slot, closeTo(today, 0.01));
        // The wide card never goes outside the slot.
        final cardRect = t.getRect(shown().first);
        final slotRect = t.getRect(find.byType(HomeCardSlot));
        expect(cardRect.top, greaterThanOrEqualTo(slotRect.top - 0.01));
        expect(cardRect.bottom, lessThanOrEqualTo(slotRect.bottom + 0.01));
      });
    }

    testWidgets('a smaller fit gives a smaller slot', (t) async {
      serve([card('a'), card('b')]);
      await pumpSlot(t);
      final big = t.getSize(find.byType(HomeCardSlot)).height;
      await pumpSlot(t, shrink: 1);
      final small = t.getSize(find.byType(HomeCardSlot)).height;
      expect(small, lessThan(big));
    });
  });

  group('pictures', () {
    tearDown(HomeCardImages.debugReset);

    testWidgets('bad_image_falls_back / failed_picture_card_skipped', (
      t,
    ) async {
      HomeCardImages.provider = (url) => _FailingImage();
      serve([card('a', image: 'https://cdn.example/a.webp'), card('b')]);
      await pumpSlot(t);
      await wait(t, 50);
      await t.pump();
      // 'a' failed: skipped; 'b' alone = no bars.
      expect(find.byKey(const ValueKey('home-card-a')), findsNothing);
      expect(find.byKey(const ValueKey('home-card-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-card-bars')), findsNothing);
    });

    testWidgets('the only card failing: today\'s card', (t) async {
      HomeCardImages.provider = (url) => _FailingImage();
      serve([card('a', image: 'https://cdn.example/a.webp')]);
      await pumpSlot(t);
      await wait(t, 50);
      await t.pump();
      expect(find.byType(AdvanceBookingCard), findsOneWidget);
    });

    testWidgets('fallback_until_loaded: today\'s Plan ahead picture first', (
      t,
    ) async {
      final pending = _PendingImage();
      HomeCardImages.provider = (url) => pending;
      serve([card('a', image: 'https://cdn.example/a.webp')]);
      await pumpSlot(t);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('home-card-a')),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Image &&
                switch (w.image) {
                  AssetImage(:final assetName) ||
                  ResizeImage(
                    imageProvider: AssetImage(:final assetName),
                  ) => assetName == HomeCardImages.fallbackAsset,
                  _ => false,
                },
          ),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('semantics_label_first_frame + semantics_uses_alt_text', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    HomeCardImages.provider = (url) => _PendingImage();
    serve([card('a', image: 'https://cdn.example/a.webp'), card('b')]);
    await pumpSlot(t);
    expect(find.bySemanticsLabel(RegExp('Title a')), findsWidgets);
    expect(find.bySemanticsLabel('Picture a'), findsOneWidget);
    // The story is adjustable: "1 of 2", increase = next card.
    final node = t.getSemantics(find.byType(HomeCardStory));
    expect(node.value, contains('1'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.increase), isTrue);
    handle.dispose();
  });

  group('actions (fixed enum)', () {
    testWidgets('action_open_schedule_calls_onOpenSchedule', (t) async {
      var opened = 0;
      serve([card('a', action: HomeCardAction.openSchedule)]);
      await pumpSlot(t, onOpenSchedule: () => opened++);
      await t.tap(find.text('Go a'));
      await t.pump();
      expect(opened, 1);
    });

    testWidgets('each_action_opens_its_screen', (t) async {
      final calls = <String>[];
      for (final (action, name) in [
        (HomeCardAction.openSchedule, 'schedule'),
        (HomeCardAction.openPlanRide, 'plan'),
        (HomeCardAction.openSafety, 'safety'),
        (HomeCardAction.openPromotionDetails, 'promo'),
      ]) {
        serve([card('a', action: action)]);
        await pumpSlot(
          t,
          onOpenSchedule: () => calls.add('schedule'),
          onOpenPlanRide: () => calls.add('plan'),
          onOpenSafety: () => calls.add('safety'),
          onOpenPromotionDetails: () => calls.add('promo'),
        );
        await t.tap(find.text('Go a'));
        await t.pump();
        expect(calls.last, name);
      }
    });

    testWidgets('an action with no screen wired shows no button', (t) async {
      serve([card('a', action: HomeCardAction.openSafety)]);
      await pumpSlot(t);
      expect(find.text('Go a'), findsNothing);
      expect(find.text('Title a'), findsOneWidget);
    });
  });

  group(
    'banners (K-R): ON content banners become cards after the defaults',
    () {
      ContentItem banner(String slot) => ContentItem(
        slot: slot,
        version: 1,
        title: 'Banner $slot',
        text: const {'sv': 'Text', 'en': 'Text', 'fr': 'Text'},
      );

      testWidgets('banners_appended_after_default_cards', (t) async {
        serve([card('a')]);
        await pumpSlot(t, banners: [banner('rider-banner-1')]);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('home-card-bars')),
            matching: find.byKey(const ValueKey('home-card-bar')),
          ),
          findsNWidgets(2),
        );
        expect(current(t), 'a');
        await wait(t, 4100);
        expect(current(t), 'banner:rider-banner-1');
        expect(find.text('Banner rider-banner-1'), findsOneWidget);
      });

      testWidgets('a banner the server already sends is not doubled', (
        t,
      ) async {
        final fromServer = HomeCard.fromJson({
          'id': 'srv-1',
          'kind': 'banner',
          'bannerId': 'rider-banner-1',
          'on': true,
          'order': 5,
          'title': lang('Server banner'),
          'body': lang('Text'),
          'button': lang('Read more'),
          'action': 'open_banner_details',
          'colour': '#0E5E4F',
        })!;
        serve([card('a'), fromServer]);
        await pumpSlot(t, banners: [banner('rider-banner-1')]);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('home-card-bars')),
            matching: find.byKey(const ValueKey('home-card-bar')),
          ),
          findsNWidgets(2),
        );
      });

      testWidgets('serve_off_no_banner_cards', (t) async {
        serve([card('a')], on: false);
        await pumpSlot(t, banners: [banner('rider-banner-1')]);
        expect(find.byType(AdvanceBookingCard), findsOneWidget);
        expect(find.text('Banner rider-banner-1'), findsNothing);
      });

      testWidgets('banner_card has no button (today\'s banner has no tap)', (
        t,
      ) async {
        serve([]);
        await pumpSlot(t, banners: [banner('rider-banner-2')]);
        expect(find.text('Banner rider-banner-2'), findsOneWidget);
        expect(find.byKey(const ValueKey('home-card-button')), findsNothing);
      });
    },
  );

  testWidgets('book_later_off_plan_ahead_not_in_story', (t) async {
    final plan = HomeCard.fromJson({
      'id': 'plan',
      'kind': 'plan_ahead',
      'on': true,
      'order': 0,
      'title': lang('Plan ahead'),
      'body': lang('Body'),
      'button': lang('Schedule'),
      'action': 'open_schedule',
      'colour': '#2D5878',
    })!;
    HomeCardsSettings.bookLaterOn = () => false;
    serve([plan, card('a'), card('b')]);
    await pumpSlot(t);
    expect(find.text('Plan ahead'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-card-bars')),
        matching: find.byKey(const ValueKey('home-card-bar')),
      ),
      findsNWidgets(2),
    );
  });

  testWidgets('book_later_off_only_card_equals_today', (t) async {
    final plan = HomeCard.fromJson({
      'id': 'plan',
      'kind': 'plan_ahead',
      'on': true,
      'order': 0,
      'title': lang('Plan ahead'),
      'body': lang('Body'),
      'button': lang('Schedule'),
      'action': 'open_schedule',
      'colour': '#2D5878',
    })!;
    HomeCardsSettings.bookLaterOn = () => false;
    serve([plan]);
    await pumpSlot(t);
    expect(find.byType(AdvanceBookingCard), findsOneWidget);
  });
}

class _FailingImage extends ImageProvider<_FailingImage> {
  @override
  Future<_FailingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_FailingImage key, ImageDecoderCallback d) =>
      OneFrameImageStreamCompleter(
        Future<ImageInfo>.error(StateError('bad picture')),
      );
}

class _PendingImage extends ImageProvider<_PendingImage> {
  final _never = Completer<ImageInfo>();

  @override
  Future<_PendingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_PendingImage key, ImageDecoderCallback d) =>
      OneFrameImageStreamCompleter(_never.future);
}
