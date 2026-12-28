// Owner 2026-12-11 (approved mockup dd25ad6): the promotion tab on Home.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/promotions/domain/rider_promotion.dart';
import 'package:movera_rider/features/promotions/presentation/promo_tab.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';

const _promotion = RiderPromotion(
  id: 'promo_30',
  title: '30% off your next 5 rides',
  percentOff: 30,
  ridesLeft: 4,
  ridesTotal: 5,
);

Future<void> _pump(
  WidgetTester tester, {
  RiderPromotion? promotion,
  String language = 'en',
  bool reduceMotion = false,
  VoidCallback? onOpenSearch,
  Size size = const Size(402, 874),
  Key? shot,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The app's strings follow the app language (context.l10n).
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: RepaintBoundary(
            key: shot,
            child: ColoredBox(
              color: const Color(0xFFEEF1E8),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: PromoTab(
                      promotion: promotion,
                      onOpenSearch: onOpenSearch ?? () {},
                      imageOrigin: 'https://api.example',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Runs [d] of real frames (one long pump is a single frame).
Future<void> _run(WidgetTester tester, Duration d) async {
  for (var ms = 0; ms < d.inMilliseconds; ms += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

PromoTabState _state(WidgetTester tester) =>
    tester.state<PromoTabState>(find.byType(PromoTab));

final _tab = find.byKey(const ValueKey('promo-tab'));

/// The tab's box before its tilt (the Positioned's place).
Rect _box(WidgetTester tester) {
  final transform = find.descendant(of: _tab, matching: find.byType(Transform));
  final box = tester.renderObject<RenderBox>(transform.first);
  final parent = box.parent! as RenderBox;
  final offset = (box.parentData! as BoxParentData).offset;
  return parent.localToGlobal(offset) & box.size;
}

double _tilt(WidgetTester tester) {
  final transform = tester.widget<Transform>(
    find.descendant(of: _tab, matching: find.byType(Transform)).first,
  );
  final m = transform.transform.storage;
  return math.atan2(m[1], m[0]) * 180 / math.pi;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets('tucked into the left edge, 32 pt out, middle, tilted 7°', (
    tester,
  ) async {
    await _pump(tester);
    final box = _box(tester);
    expect(box.left, -40);
    expect(box.right, PromoTab.peekOut);
    expect(box.size, const Size(72, 110));
    // Owner 2026-12-23: 2 mm (12) under the middle.
    expect(box.center.dy, 874 / 2 + 12);
    expect(_tilt(tester), closeTo(-7, 0.01));
    expect(_state(tester).openness, 0);
  });

  for (final (language, label) in [
    ('en', 'OFFERS'),
    ('fr', 'OFFRES'),
    ('sv', null),
  ]) {
    testWidgets(
      'the stripe label in $language: ${label ?? 'gift and dot '
              'only (ERBJUDANDEN does not fit)'}',
      (tester) async {
        await _pump(tester, language: language);
        final shown = find.byKey(const ValueKey('promo-tab-label'));
        if (label == null) {
          expect(shown, findsNothing);
        } else {
          expect(tester.widget<Text>(shown).data, label);
        }
        expect(find.byIcon(Icons.card_giftcard_rounded), findsOneWidget);
      },
    );
  }

  testWidgets('empty: a tap slides it out (spring, overshoot under 3 %), '
      '"No promotions right now", then it tucks back by itself after '
      'about 3 s', (tester) async {
    var searches = 0;
    await _pump(tester, onOpenSearch: () => searches++);
    await tester.tapAt(const Offset(16, 874 / 2));
    await _run(tester, const Duration(milliseconds: 600));
    expect(_state(tester).openness, closeTo(1, 0.01));
    expect(find.text('No promotions right now'), findsOneWidget);
    expect(_box(tester).left, closeTo(PromoTab.cardLeft, 0.5));
    expect(_box(tester).width, closeTo(156, 0.6));
    expect(_box(tester).height, closeTo(100, 0.2));
    expect(_tilt(tester), closeTo(0, 0.01));
    await _run(tester, const Duration(milliseconds: 2000));
    expect(_state(tester).openness, closeTo(1, 0.01), reason: 'still open');
    await _run(tester, const Duration(milliseconds: 500));
    await _run(tester, const Duration(milliseconds: 400));
    expect(_state(tester).openness, 0);
    expect(_state(tester).maxOpenness, inInclusiveRange(1, 1.03));
    expect(searches, 0);
  });

  testWidgets('a promotion: it opens by itself once, tucks back, and a tap '
      'opens the search', (tester) async {
    var searches = 0;
    await _pump(tester, promotion: _promotion, onOpenSearch: () => searches++);
    expect(_state(tester).openness, 0);
    await _run(tester, PromoTab.autoOpenDelay);
    await _run(tester, const Duration(milliseconds: 600));
    expect(_state(tester).openness, closeTo(1, 0.01));
    expect(find.text('−30%'), findsOneWidget);
    expect(find.text('your next 4 rides'), findsOneWidget);
    await _run(tester, PromoTab.promotionOpenFor);
    await _run(tester, const Duration(milliseconds: 400));
    expect(_state(tester).openness, 0);
    // Once per promotion: Home shown again does not open it again.
    await _pump(tester, promotion: _promotion, onOpenSearch: () => searches++);
    await _run(tester, const Duration(seconds: 2));
    expect(_state(tester).openness, 0);
    await tester.tapAt(const Offset(16, 874 / 2));
    await tester.pump();
    // Owner 2026-12-21 (replaces 2026-12-11): the first tap opens the card,
    // a tap on the card opens the search and tucks it back.
    expect(searches, 0);
    await _run(tester, const Duration(milliseconds: 1200));
    expect(_state(tester).openness, greaterThan(0.9));
    await tester.tapAt(_box(tester).center);
    await tester.pump();
    expect(searches, 1);
    await _run(tester, const Duration(milliseconds: 500));
    expect(_state(tester).openness, 0);
    // No second tap: it tucks back by itself after about 3 s.
    await tester.tapAt(const Offset(16, 874 / 2));
    await _run(tester, const Duration(milliseconds: 2900));
    expect(_state(tester).openness, greaterThan(0.9));
    await _run(tester, const Duration(milliseconds: 600));
    expect(_state(tester).openness, 0);
    // Two quick taps: the card opens, the search does not.
    await tester.tapAt(const Offset(16, 874 / 2));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(const Offset(16, 874 / 2));
    await _run(tester, const Duration(milliseconds: 1200));
    expect(_state(tester).openness, greaterThan(0.9));
    expect(searches, 1);
    await _run(tester, const Duration(seconds: 3));
  });

  testWidgets('reduce motion: it shows and hides at once', (tester) async {
    await _pump(tester, reduceMotion: true);
    await tester.tapAt(const Offset(16, 874 / 2));
    await tester.pump();
    expect(_state(tester).openness, 1);
    expect(_state(tester).maxOpenness, 1, reason: 'no spring');
    expect(tester.hasRunningAnimations, isFalse);
    await _run(tester, PromoTab.emptyOpenFor);
    expect(_state(tester).openness, 0);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the server picture is shown inside the card when it is sent', (
    tester,
  ) async {
    const withCard = RiderPromotion(
      id: 'promo_card',
      title: 'Winter',
      percentOff: 20,
      ridesLeft: 3,
      ridesTotal: 3,
      card: PromotionCard(
        id: 'c1',
        url3x: '/media/promo/c1@3x.png',
        alt: 'Winter offer',
      ),
    );
    await _pump(tester, promotion: withCard);
    await _run(tester, PromoTab.autoOpenDelay);
    await _run(tester, const Duration(milliseconds: 600));
    final image = tester.widget<Image>(
      find.byKey(const ValueKey('promo-tab-card-image')),
    );
    expect(
      (image.image as NetworkImage).url,
      'https://api.example/media/promo/c1@3x.png',
    );
  });

  test('the promotion card is read from the server answer', () {
    final promotion = RiderPromotion.fromJson({
      'id': 'p',
      'title': 'T',
      'percentOff': 25,
      'ridesLeft': 2,
      'ridesTotal': 5,
      'card': {
        'id': 'c',
        'urls': {'3x': '/m/c@3x.png'},
        'alt': 'A',
        'width': 360,
        'height': 300,
      },
    })!;
    expect(promotion.card!.url3x, '/m/c@3x.png');
    expect(promotion.card!.alt, 'A');
    expect(
      promotion.card!.resolve('https://api.movera.se').toString(),
      'https://api.movera.se/m/c@3x.png',
    );
    expect(
      RiderPromotion.fromJson({
        'id': 'p',
        'title': 'T',
        'percentOff': 25,
        'ridesLeft': 2,
        'card': null,
      })!.card,
      isNull,
    );
  });

  group('goldens', () {
    final shot = GlobalKey();
    const size = Size(220, 220);

    testWidgets('tucked', (tester) async {
      debugDisableShadows = false;
      await _pump(tester, size: size, shot: shot);
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile('goldens/promo_tab_tucked.png'),
      );
      debugDisableShadows = true;
    });

    testWidgets('open, no promotion, COMING SOON around the border', (
      tester,
    ) async {
      debugDisableShadows = false;
      await _pump(tester, size: size, shot: shot);
      await tester.tapAt(const Offset(16, 110));
      await _run(tester, const Duration(milliseconds: 1500));
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile('goldens/promo_tab_open_empty.png'),
      );
      await _run(tester, const Duration(seconds: 3));
      debugDisableShadows = true;
    });

    testWidgets('open, a promotion', (tester) async {
      debugDisableShadows = false;
      await _pump(tester, size: size, shot: shot, promotion: _promotion);
      await _run(tester, PromoTab.autoOpenDelay);
      await _run(tester, const Duration(milliseconds: 800));
      await expectLater(
        find.byKey(shot),
        matchesGoldenFile('goldens/promo_tab_open_promotion.png'),
      );
      await _run(tester, const Duration(seconds: 3));
      debugDisableShadows = true;
    });
  });
}
