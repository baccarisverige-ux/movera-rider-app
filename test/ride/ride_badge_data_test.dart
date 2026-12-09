import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/data/ride_selection_repository.dart';
import 'package:movera_rider/features/ride_selection/domain/ride_selection.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/styles/contrast.dart';

/// R-3a (CHOOSE-RIDE-REDESIGN, contract 0.18.208): the optional
/// `catalog.categories[].badge` object and how the app reads it.
Map<String, dynamic> _json(String path) =>
    jsonDecode(utf8.decode(File(path).readAsBytesSync()))
        as Map<String, dynamic>;

const _released = 'test/fixtures/admin_config/rider_app_config.Z001.json';
const _compat = 'test/fixtures/compat/rider_app_config_released.json';

Map<String, Object?> _badge({
  bool on = true,
  bool always = false,
  String? preset,
  Map<String, String> text = const {
    'sv': 'Tyst bil',
    'en': 'Quiet car',
    'fr': 'Voiture calme',
  },
  String colour = '#2563EB',
}) => {
  'on': on,
  'always': always,
  'preset': ?preset,
  'text': text,
  'colour': colour,
};

RiderConfigCategory _category(String id, {Object? badge}) {
  final config = RiderAppConfig.fromJson({
    ..._json(_released),
    'catalog': {
      'categories': [
        {
          'id': id,
          'label': id,
          'seats': 4,
          'sort': 1,
          'badge': ?badge,
        },
      ],
    },
  })!;
  return config.categories.single;
}

RideCatalogItem _item(String id, {Object? badge}) =>
    RideCatalogController.fromConfig([
      _category(id, badge: badge),
    ], RideSelectionRepository.builtInRides).single;

double _ratio(Color a, Color b) => contrastRatio(a, b);

void main() {
  setUpAll(() => L10n.use('en'));
  tearDownAll(() => L10n.use('en'));

  test('badge_off_shows_nothing_test', () {
    final ride = _item('comfort', badge: _badge(on: false));
    expect(ride.badgeFromServer, isTrue);
    expect(ride.badgeOn, isFalse);
    expect(ride.badge, isNull);
    for (final code in ['sv', 'en', 'fr']) {
      expect(rideBadgeTextFor(ride, code), isNull);
    }
  });

  test('badge_on_shows_word_in_app_language_test', () {
    final ride = _item('comfort', badge: _badge(always: true));
    expect(ride.badgeOn, isTrue);
    expect(ride.badgeAlways, isTrue);
    expect(rideBadgeTextFor(ride, 'sv'), 'TYST BIL');
    expect(rideBadgeTextFor(ride, 'en'), 'QUIET CAR');
    expect(rideBadgeTextFor(ride, 'fr'), 'VOITURE CALME');
    // French capitals keep their accents.
    final fr = _item(
      'economy',
      badge: _badge(
        text: const {'sv': 'Rekommenderad', 'en': 'Recommended', 'fr': 'Recommandé'},
      ),
    );
    expect(rideBadgeTextFor(fr, 'fr'), 'RECOMMANDÉ');
  });

  test('badge_absent_falls_back_to_builtin_test', () {
    final economy = _item('economy');
    expect(economy.badgeFromServer, isFalse);
    expect(economy.badge, 'RECOMMENDED');
    expect(economy.badgeOn, isTrue);
    expect(rideBadgeTextFor(economy, 'en'), 'RECOMMENDED');
    final priority = _item('priority');
    expect(priority.badge, 'FASTER');
    expect(rideBadgeTextFor(priority, 'en'), 'FASTER');
    final comfort = _item('comfort');
    expect(comfort.badgeOn, isFalse);
    expect(rideBadgeTextFor(comfort, 'en'), isNull);
  });

  test('badge_three_cases_test', () {
    // 1. object on:true -> the server's word, never the built-in.
    final on = _item('economy', badge: _badge());
    expect(on.badgeFromServer, isTrue);
    expect(rideBadgeTextFor(on, 'en'), 'QUIET CAR');
    // 2. object on:false -> nothing, never the built-in RECOMMENDED.
    final off = _item('economy', badge: _badge(on: false));
    expect(off.badgeFromServer, isTrue);
    expect(off.badge, isNull);
    expect(rideBadgeTextFor(off, 'en'), isNull);
    // 3. no object -> the built-in RECOMMENDED / FASTER as today.
    expect(rideBadgeTextFor(_item('economy'), 'en'), 'RECOMMENDED');
    expect(rideBadgeTextFor(_item('priority'), 'en'), 'FASTER');
  });

  test('badge_ink_black_000000_test', () {
    expect(badgeInkFor(const Color(0xFFFFFFFF)), const Color(0xFF000000));
    expect(badgeInkFor(const Color(0xFFF2F2F2)), const Color(0xFF000000));
    expect(badgeInkFor(const Color(0xFFFACC15)), const Color(0xFF000000));
    expect(badgeInkFor(const Color(0xFF2563EB)), const Color(0xFFFFFFFF));
  });

  test('badge_outline_low_contrast_test', () {
    const tile = Color(0xFFFFFFFF);
    expect(badgeNeedsOutline(const Color(0xFFFFFFFF), tile: tile), isTrue);
    expect(badgeNeedsOutline(const Color(0xFFF2F2F2), tile: tile), isTrue);
    expect(badgeNeedsOutline(const Color(0xFF2563EB), tile: tile), isFalse);
  });

  test('config_parse_released_compat_fixture_test', () {
    final old = RiderAppConfig.fromJson(_json(_released))!;
    final now = RiderAppConfig.fromJson(_json(_compat))!;
    expect(now.zoneId, old.zoneId);
    expect(now.currency, old.currency);
    expect(now.timeZone, old.timeZone);
    expect(now.publishedAt, old.publishedAt);
    expect(now.version, old.version);
    expect(now.categories.length, old.categories.length);
    for (var i = 0; i < old.categories.length; i++) {
      final a = old.categories[i];
      final b = now.categories[i];
      expect(b.id, a.id);
      expect(b.label, a.label);
      expect(b.seats, a.seats);
      expect(b.sort, a.sort);
      expect(b.line, a.line);
      expect(a.badge, isNull, reason: 'released config has no badge');
    }
    final byId = {for (final c in now.categories) c.id: c};
    expect(byId['economy']!.badge!.on, isTrue);
    expect(byId['economy']!.badge!.always, isTrue);
    expect(byId['economy']!.badge!.preset, 'recommended');
    expect(byId['comfort']!.badge!.on, isFalse);
    expect(byId['priority']!.badge!.always, isFalse);
    expect(byId['premium']!.badge, isNull);
    // The catalog the screen reads: old fields unchanged.
    final oldItems = RideCatalogController.fromConfig(
      old.categories,
      RideSelectionRepository.builtInRides,
      currency: old.currency,
    );
    final newItems = RideCatalogController.fromConfig(
      now.categories,
      RideSelectionRepository.builtInRides,
      currency: now.currency,
    );
    for (var i = 0; i < oldItems.length; i++) {
      expect(newItems[i].id, oldItems[i].id);
      expect(newItems[i].name, oldItems[i].name);
      expect(newItems[i].price, oldItems[i].price);
      expect(newItems[i].seats, oldItems[i].seats);
      expect(newItems[i].image, oldItems[i].image);
    }
  });

  test('badge_bad_hex_falls_back_to_blue_test', () {
    for (final bad in ['pink', '#FFF', '#GGGGGG', '2563EB', '#12345G', '']) {
      final ride = _item('comfort', badge: _badge(colour: bad));
      expect(ride.badgeOn, isTrue, reason: bad);
      expect(ride.badgeColour, isNull, reason: bad);
      expect(badgeColourOf(ride.badgeColour), kBadgeDefaultColour);
    }
    expect(kBadgeDefaultColour, const Color(0xFF2563EB));
    final mixed = _item('comfort', badge: _badge(colour: '#1a2B3c'));
    expect(mixed.badgeColour, '#1A2B3C');
    expect(badgeColourOf(mixed.badgeColour), const Color(0xFF1A2B3C));
  });

  test('badge_ink_auto_contrast_4_5_test', () {
    final picks = <int>[
      0xFF2563EB,
      0xFFFFFFFF,
      0xFFF2F2F2,
      0xFF777777,
      0xFF808080,
      0xFF000000,
    ];
    for (var r = 0; r <= 255; r += 17) {
      for (var g = 0; g <= 255; g += 17) {
        for (var b = 0; b <= 255; b += 17) {
          picks.add(0xFF000000 | (r << 16) | (g << 8) | b);
        }
      }
    }
    for (final value in picks) {
      final colour = Color(value);
      final ink = badgeInkFor(colour);
      expect(
        ink == const Color(0xFF000000) || ink == const Color(0xFFFFFFFF),
        isTrue,
      );
      expect(
        _ratio(colour, ink),
        greaterThanOrEqualTo(4.5),
        reason: value.toRadixString(16),
      );
    }
  });

  test('badge_cache_round_trip_test', () async {
    final cache = MemoryRideCatalogCache();
    final row = {
      'id': 'economy',
      'name': 'Movera',
      'price': 300,
      'etaMin': 4,
      'seats': 4,
      'badge': _badge(always: true, colour: '#f2f2f2'),
    };
    await cache.write([jsonDecode(jsonEncode(row)) as Map<String, dynamic>]);
    final rows = await cache.read();
    final ride = RideCatalogJson.parseAll(rows!).single;
    expect(ride.badgeFromServer, isTrue);
    expect(ride.badgeOn, isTrue);
    expect(ride.badgeAlways, isTrue);
    expect(ride.badgeColour, '#F2F2F2');
    expect(rideBadgeTextFor(ride, 'sv'), 'TYST BIL');
    // A legacy string badge still reads as before.
    final legacy = RideCatalogJson.parse({
      ...row,
      'badge': 'RECOMMENDED',
    })!;
    expect(legacy.badge, 'RECOMMENDED');
    expect(legacy.badgeFromServer, isFalse);
    expect(rideBadgeTextFor(legacy, 'en'), 'RECOMMENDED');
  });
}
