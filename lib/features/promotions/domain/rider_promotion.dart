/// The rider's active promotion, as the server sends it.
///
/// Promotions are created in the admin panel. The app never invents one: when
/// the server has nothing for this rider there is no [RiderPromotion] and the
/// ticket stays hidden.
class RiderPromotion {
  const RiderPromotion({
    required this.id,
    required this.title,
    required this.percentOff,
    required this.ridesLeft,
    required this.ridesTotal,
    this.endsAt,
    this.maxDiscountMinor,
    this.currency,
    this.rideTypes = const [],
    this.rules = const [],
    this.textColour = defaultTextColour,
    this.priceTagColour = defaultPriceTagColour,
    this.tagColour,
    this.designs = const [],
    this.minFareMinor,
    this.oneOfferPerRide = true,
    this.card,
  });

  /// Look defaults: black text; the price tag green #347F54 (owner
  /// 2026-12-22, the approved picture; was blue #2563EB). A colour the
  /// server sends always wins.
  static const defaultTextColour = 0xFF000000;
  static const defaultPriceTagColour = 0xFF347F54;

  final String id;
  final String title;
  final int percentOff;
  final int ridesLeft;
  final int ridesTotal;
  final DateTime? endsAt;
  final int? maxDiscountMinor;

  /// ISO-4217 code of [maxDiscountMinor]; null: an answer without it.
  final String? currency;

  /// Ride category ids the promotion applies to. Empty means every category.
  final List<String> rideTypes;
  final List<String> rules;

  /// PROMOTIONS a4 (contract 0.18.213 draft `look`): ARGB colours the admin
  /// chose; [defaultTextColour] / [defaultPriceTagColour] when absent.
  final int textColour;
  final int priceTagColour;

  /// The price tag colour the server sent (`look.tagColour`); null: none.
  final int? tagColour;

  /// The Home card designs of this promotion (`designs`), each on or off.
  final List<PromotionDesign> designs;

  /// Terms: the smallest fare the promotion applies to; null = any fare.
  final int? minFareMinor;

  /// Terms: one offer per ride (P1). The server never stacks; shown as text.
  final bool oneOfferPerRide;

  /// The designs the admin switched on, in their order.
  List<PromotionDesign> get shownDesigns => designs.where((d) => d.on).toList();

  /// Owner 2026-12-11 (Home promotion tab): the picture the admin made for
  /// this promotion, shown inside the opened tab; null: the app's own teal
  /// design.
  final PromotionCard? card;

  /// Whether a ride of category [rideId] gets this promotion's discount.
  bool appliesTo(String rideId) =>
      rideTypes.isEmpty || rideTypes.contains(rideId);

  bool isActiveAt(DateTime now) =>
      ridesLeft > 0 && (endsAt == null || now.isBefore(endsAt!));

  static RiderPromotion? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    final percent = json['percentOff'];
    final left = json['ridesLeft'];
    final total = json['ridesTotal'];
    if (id is! String || title is! String || title.trim().isEmpty) return null;
    if (percent is! num || left is! num) return null;
    final ends = json['endsAt'];
    final max = json['maxDiscountMinor'];
    final rules = json['rules'];
    final rideTypes = json['rideTypes'];
    final look = json['look'];
    final designs = json['designs'];
    final minFare = json['minFareMinor'];
    return RiderPromotion(
      id: id,
      title: title.trim(),
      percentOff: percent.toInt(),
      ridesLeft: left.toInt(),
      ridesTotal: total is num ? total.toInt() : left.toInt(),
      endsAt: ends is String ? DateTime.tryParse(ends) : null,
      maxDiscountMinor: max is num ? max.toInt() : null,
      currency: json['currency'] is String ? json['currency'] as String : null,
      rideTypes: rideTypes is List
          ? rideTypes.whereType<String>().toList()
          : const [],
      rules: rules is List ? rules.whereType<String>().toList() : const [],
      textColour:
          _look(look, 'bandColour') ??
          _look(look, 'textColour') ??
          defaultTextColour,
      priceTagColour:
          _look(look, 'tagColour') ??
          _look(look, 'priceTagColour') ??
          defaultPriceTagColour,
      tagColour: _look(look, 'tagColour'),
      designs: designs is List
          ? designs
                .map(PromotionDesign.fromJson)
                .whereType<PromotionDesign>()
                .toList()
          : const [],
      minFareMinor: minFare is num ? minFare.toInt() : null,
      oneOfferPerRide: json['oneOfferPerRide'] != false,
      card: PromotionCard.fromJson(json['card']),
    );
  }

  /// The server names them `bandColour` and `tagColour` (0.18.213); the
  /// draft's names are still read.
  static int? _look(Object? look, String name) =>
      _colour(look is Map ? look[name] : null);

  /// `#RRGGBB` as opaque ARGB, or null.
  static int? _colour(Object? raw) {
    if (raw is! String) return null;
    final hex = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(raw.trim());
    if (hex == null) return null;
    return 0xFF000000 | int.parse(hex.group(1)!, radix: 16);
  }
}

/// One Home card design of a promotion: the Home cards upload's media id
/// (no own upload pipeline) and whether the admin switched it on.
class PromotionDesign {
  const PromotionDesign({
    required this.id,
    required this.mediaId,
    this.on = true,
  });

  final String id;
  final String mediaId;
  final bool on;

  static PromotionDesign? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final media = json['mediaId'];
    if (id is! String || id.isEmpty || media is! String || media.isEmpty) {
      return null;
    }
    return PromotionDesign(id: id, mediaId: media, on: json['on'] != false);
  }
}

/// The promotion's picture (server `card`): `urls["3x"]` is a path on the
/// API origin, 360 x 300 px (120 x 100 pt at 3x).
class PromotionCard {
  const PromotionCard({
    required this.id,
    required this.url3x,
    this.alt = '',
    this.width = 360,
    this.height = 300,
  });

  final String id;

  /// Relative to the API origin (or a full https URL).
  final String url3x;
  final String alt;
  final int width;
  final int height;

  /// [url3x] on [origin] (the API base URL).
  Uri resolve(String origin) {
    final url = Uri.parse(url3x);
    if (url.hasScheme) return url;
    return Uri.parse(origin).resolveUri(url);
  }

  static PromotionCard? fromJson(Object? json) {
    if (json is! Map) return null;
    final urls = json['urls'];
    final url = urls is Map ? urls['3x'] : null;
    if (url is! String || url.trim().isEmpty) return null;
    final id = json['id'];
    final alt = json['alt'];
    final width = json['width'];
    final height = json['height'];
    return PromotionCard(
      id: id is String ? id : '',
      url3x: url.trim(),
      alt: alt is String ? alt : '',
      width: width is num ? width.toInt() : 360,
      height: height is num ? height.toInt() : 300,
    );
  }
}
