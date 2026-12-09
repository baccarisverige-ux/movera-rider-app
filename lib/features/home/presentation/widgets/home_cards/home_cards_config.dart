import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';

/// HOME CARDS (Lane C job 2, contract 0.18.211 `RiderAppConfig.homeCards`):
/// the rider's local adapter. The config parser's one-line hook
/// (`HomeCardsSettings.applyRiderConfig(json)`) waits for job 1's rider PR;
/// until then nothing sets [HomeCardsSettings.config] and Home is today's.
///
/// Every value is read defensively: a bad card is dropped; a missing or bad
/// block means "not served" (= today's Plan ahead card).
enum HomeCardKind { planAhead, standard, banner }

/// The fixed tap targets (Fable F4): no free link anywhere.
enum HomeCardAction {
  openSchedule,
  openPlanRide,
  openSafety,
  openPromotionDetails,
  openBannerDetails,
}

class HomeCard {
  const HomeCard({
    required this.id,
    required this.kind,
    required this.order,
    required this.title,
    required this.body,
    required this.button,
    required this.action,
    required this.colour,
    this.imageUrl,
    this.imageVersion = 0,
    this.alt = const {},
    this.bannerId,
  });

  static const langs = ['sv', 'en', 'fr'];

  final String id;
  final HomeCardKind kind;
  final int order;
  final Map<String, String> title;
  final Map<String, String> body;
  final Map<String, String> button;
  final HomeCardAction? action;
  final Color colour;

  /// An https picture (the server's resized copy); null = no picture (the
  /// Plan ahead card then uses today's picture).
  final String? imageUrl;
  final int imageVersion;
  final Map<String, String> alt;
  final String? bannerId;

  static String _pick(Map<String, String> m, String lang) =>
      m[lang] ?? m['en'] ?? (m.isEmpty ? '' : m.values.first);
  String titleIn(String lang) => _pick(title, lang);
  String bodyIn(String lang) => _pick(body, lang);
  String buttonIn(String lang) => _pick(button, lang);
  String altIn(String lang) => _pick(alt, lang);

  static const _kinds = {
    'plan_ahead': HomeCardKind.planAhead,
    'default': HomeCardKind.standard,
    'banner': HomeCardKind.banner,
  };

  static const _actions = {
    'open_schedule': HomeCardAction.openSchedule,
    'open_plan_ride': HomeCardAction.openPlanRide,
    'open_safety': HomeCardAction.openSafety,
    'open_promotion_details': HomeCardAction.openPromotionDetails,
    'open_banner_details': HomeCardAction.openBannerDetails,
  };

  static Map<String, String>? _langs(Object? raw, {int max = 200}) {
    if (raw is! Map) return null;
    final out = <String, String>{};
    for (final l in langs) {
      final v = raw[l];
      if (v is! String || v.trim().isEmpty || v.length > max) return null;
      out[l] = v;
    }
    return out;
  }

  static Color? _hex(Object? raw) {
    if (raw is! String) return null;
    final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(raw);
    if (m == null) return null;
    return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
  }

  /// One card, or null when anything required is missing or bad.
  static HomeCard? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final kind = _kinds[json['kind']];
    final title = _langs(json['title'], max: 40);
    final body = _langs(json['body'], max: 80);
    final button = _langs(json['button'], max: 20);
    final action = _actions[json['action']];
    final colour = _hex(json['colour']);
    if (id is! String || id.isEmpty || kind == null) return null;
    if (title == null || body == null || button == null) return null;
    if (action == null || colour == null) return null;
    final bannerId = json['bannerId'];
    if (kind == HomeCardKind.banner &&
        (bannerId is! String || bannerId.isEmpty)) {
      return null;
    }
    final image = json['imageUrl'];
    Map<String, String> alt = const {};
    if (image != null) {
      final uri = image is String ? Uri.tryParse(image) : null;
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
        return null;
      }
      // F5: alt text in sv/en/fr is required with a picture.
      final a = _langs(json['alt']);
      if (a == null) return null;
      alt = a;
    }
    final order = json['order'];
    final version = json['imageVersion'];
    return HomeCard(
      id: id,
      kind: kind,
      order: order is int ? order : 0,
      title: title,
      body: body,
      button: button,
      action: action,
      colour: colour,
      imageUrl: image as String?,
      imageVersion: version is int ? version : 0,
      alt: alt,
      bannerId: bannerId is String ? bannerId : null,
    );
  }
}

class HomeCardsConfig {
  const HomeCardsConfig({
    this.serve = false,
    this.storySeconds = 4,
    this.switchMs = 900,
    this.cards = const [],
  });

  final bool serve;
  final int storySeconds;
  final int switchMs;

  /// Only ON cards, sorted by order.
  final List<HomeCard> cards;

  static HomeCardsConfig? fromJson(Object? json) {
    if (json is! Map) return null;
    final seconds = json['storySeconds'];
    final ms = json['switchMs'];
    final raw = json['cards'];
    final cards = <HomeCard>[
      if (raw is List)
        for (final c in raw)
          if (c is Map && c['on'] != false)
            if (HomeCard.fromJson(c) case final card?) card,
    ]..sort((a, b) => a.order.compareTo(b.order));
    return HomeCardsConfig(
      serve: json['serve'] == true,
      storySeconds: seconds is int && seconds >= 1 && seconds <= 30
          ? seconds
          : 4,
      switchMs: ms is int && ms >= 0 && ms <= 3000 ? ms : 900,
      cards: List.unmodifiable(cards),
    );
  }
}

/// The local adapter: the build switch and the zone's served block.
abstract final class HomeCardsSettings {
  /// The build switch. OFF: Home is exactly today's (the slot is never
  /// built). Turned on by `--dart-define=MOVERA_HOME_CARDS=true` once the
  /// server's `home.cards.serve` ships.
  static bool enabled = const bool.fromEnvironment('MOVERA_HOME_CARDS');

  /// The zone's `homeCards` block as last read; null = not served.
  static final ValueNotifier<HomeCardsConfig?> config = ValueNotifier(null);

  /// Book for later in this zone (the Plan ahead card leaves the story when
  /// it is off).
  static bool Function() bookLaterOn = _bookLaterOn;
  static bool _bookLaterOn() => FeatureFlags.current.enableScheduledRide;

  /// The parser hook (one line in the rider config parser, after job 1).
  static void applyRiderConfig(Map<String, Object?> riderConfig) =>
      config.value = HomeCardsConfig.fromJson(riderConfig['homeCards']);

  /// True when the slot draws cards instead of today's card.
  static bool get serving => enabled && (config.value?.serve ?? false);

  @visibleForTesting
  static void debugReset() {
    enabled = const bool.fromEnvironment('MOVERA_HOME_CARDS');
    config.value = null;
    bookLaterOn = _bookLaterOn;
  }
}

/// F5: the card's text ink, black or white, by the badge ink rule (the one
/// with at least 4.5:1 on the card colour; black when both pass).
abstract final class HomeCardInk {
  static const black = Color(0xFF000000);
  static const white = Color(0xFFFFFFFF);

  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  static Color on(Color background) =>
      contrast(black, background) >= contrast(white, background)
      ? black
      : white;
}
