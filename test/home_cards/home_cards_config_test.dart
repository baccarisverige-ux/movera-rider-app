import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';

/// HOME CARDS (Lane C job 2, R-5 + K-R): the rider's local adapter for
/// `RiderAppConfig.homeCards` (contract 0.18.211, waits for job 1's parser
/// hook). Every value is read defensively: a bad card is dropped, a bad
/// block is "not served" (= today's Plan ahead card).
void main() {
  Map<String, Object?> lang(String s) => {'sv': s, 'en': s, 'fr': s};

  Map<String, Object?> card(String id, {Object? extra}) => {
    'id': id,
    'kind': 'default',
    'on': true,
    'order': 1,
    'title': lang('Title $id'),
    'body': lang('Body $id'),
    'button': lang('Go'),
    'action': 'open_plan_ride',
    'colour': '#2D5878',
    if (extra is Map<String, Object?>) ...extra,
  };

  tearDown(HomeCardsSettings.debugReset);

  test('serve_default_false: no block or a bad block = not served', () {
    expect(HomeCardsConfig.fromJson(null), isNull);
    expect(HomeCardsConfig.fromJson('x'), isNull);
    expect(HomeCardsConfig.fromJson({'cards': []})!.serve, isFalse);
    HomeCardsSettings.applyRiderConfig({'other': 1});
    expect(HomeCardsSettings.config.value, isNull);
    expect(HomeCardsSettings.serving, isFalse);
  });

  test('the build switch is OFF by default (ships OFF)', () {
    expect(HomeCardsSettings.enabled, isFalse);
    HomeCardsSettings.applyRiderConfig({
      'homeCards': {
        'serve': true,
        'cards': [card('a')],
      },
    });
    // Served by the server, still OFF in this build.
    expect(HomeCardsSettings.serving, isFalse);
    HomeCardsSettings.enabled = true;
    expect(HomeCardsSettings.serving, isTrue);
  });

  test('defaults: 4 s per card, 0.9 s switch; bad numbers fall back', () {
    final c = HomeCardsConfig.fromJson({'serve': true, 'cards': []})!;
    expect(c.storySeconds, 4);
    expect(c.switchMs, 900);
    final bad = HomeCardsConfig.fromJson({
      'serve': true,
      'storySeconds': -2,
      'switchMs': 'x',
      'cards': [],
    })!;
    expect(bad.storySeconds, 4);
    expect(bad.switchMs, 900);
  });

  test('only ON cards, sorted by order', () {
    final c = HomeCardsConfig.fromJson({
      'serve': true,
      'cards': [
        card('b', extra: {'order': 2}),
        card('off', extra: {'on': false, 'order': 0}),
        card('a', extra: {'order': 1}),
      ],
    })!;
    expect(c.cards.map((e) => e.id), ['a', 'b']);
  });

  test('three_langs_required: title, body and button in sv/en/fr', () {
    for (final missing in ['title', 'body', 'button']) {
      final c = HomeCardsConfig.fromJson({
        'serve': true,
        'cards': [
          card(
            'a',
            extra: {
              missing: {'sv': 'x', 'en': 'x'},
            },
          ),
        ],
      })!;
      expect(c.cards, isEmpty, reason: '$missing without fr');
    }
  });

  test('alt_text_three_langs_required when a picture is set', () {
    HomeCardsConfig parse(Object? alt) => HomeCardsConfig.fromJson({
      'serve': true,
      'cards': [
        card(
          'a',
          extra: {
            'imageUrl': 'https://cdn.example/a.webp',
            'imageVersion': 3,
            'alt': ?alt,
          },
        ),
      ],
    })!;
    expect(parse(null).cards, isEmpty);
    expect(parse({'sv': 'x', 'en': 'x'}).cards, isEmpty);
    final ok = parse(lang('A calendar'));
    expect(ok.cards.single.altIn('en'), 'A calendar');
    expect(ok.cards.single.imageVersion, 3);
  });

  test('action_enum_only_no_url: unknown actions and links are dropped', () {
    for (final action in [
      'https://evil.example',
      'open_url',
      'javascript:alert(1)',
      '',
      7,
    ]) {
      final c = HomeCardsConfig.fromJson({
        'serve': true,
        'cards': [
          card('a', extra: {'action': action}),
        ],
      })!;
      expect(c.cards, isEmpty, reason: '$action');
    }
    for (final (name, action) in [
      ('open_schedule', HomeCardAction.openSchedule),
      ('open_plan_ride', HomeCardAction.openPlanRide),
      ('open_safety', HomeCardAction.openSafety),
      ('open_promotion_details', HomeCardAction.openPromotionDetails),
    ]) {
      final c = HomeCardsConfig.fromJson({
        'serve': true,
        'cards': [
          card('a', extra: {'action': name}),
        ],
      })!;
      expect(c.cards.single.action, action);
    }
  });

  test('picture links must be https', () {
    final c = HomeCardsConfig.fromJson({
      'serve': true,
      'cards': [
        card(
          'a',
          extra: {'imageUrl': 'http://cdn.example/a.webp', 'alt': lang('x')},
        ),
      ],
    })!;
    expect(c.cards, isEmpty);
  });

  test('hex_rejects: a bad colour drops the card', () {
    for (final colour in ['red', '#12345', '#GGGGGG', null]) {
      final c = HomeCardsConfig.fromJson({
        'serve': true,
        'cards': [
          card('a', extra: {'colour': colour}),
        ],
      })!;
      expect(c.cards, isEmpty, reason: '$colour');
    }
  });

  test('banner_kind_requires_bannerId', () {
    final none = HomeCardsConfig.fromJson({
      'serve': true,
      'cards': [
        card('a', extra: {'kind': 'banner'}),
      ],
    })!;
    expect(none.cards, isEmpty);
    final ok = HomeCardsConfig.fromJson({
      'serve': true,
      'cards': [
        card('a', extra: {'kind': 'banner', 'bannerId': 'rider-banner-1'}),
      ],
    })!;
    expect(ok.cards.single.kind, HomeCardKind.banner);
    expect(ok.cards.single.bannerId, 'rider-banner-1');
  });

  test('ink_ge_4_5_for_card_colour: black or white, the one >= 4.5:1', () {
    for (final hex in [
      0xFF2D5878,
      0xFF0E5E4F,
      0xFFFFD54F,
      0xFFFFFFFF,
      0xFF000000,
      0xFF777777,
      0xFFE53935,
    ]) {
      final bg = Color(hex);
      final ink = HomeCardInk.on(bg);
      expect(
        ink == const Color(0xFF000000) || ink == const Color(0xFFFFFFFF),
        isTrue,
      );
      expect(
        HomeCardInk.contrast(ink, bg),
        greaterThanOrEqualTo(4.5),
        reason: hex.toRadixString(16),
      );
    }
  });
}
