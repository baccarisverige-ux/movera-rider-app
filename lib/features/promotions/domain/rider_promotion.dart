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
    this.rideTypes = const [],
    this.rules = const [],
    this.card,
  });

  final String id;
  final String title;
  final int percentOff;
  final int ridesLeft;
  final int ridesTotal;
  final DateTime? endsAt;
  final int? maxDiscountMinor;

  /// Ride category ids the promotion applies to. Empty means every category.
  final List<String> rideTypes;
  final List<String> rules;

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
    return RiderPromotion(
      id: id,
      title: title.trim(),
      percentOff: percent.toInt(),
      ridesLeft: left.toInt(),
      ridesTotal: total is num ? total.toInt() : left.toInt(),
      endsAt: ends is String ? DateTime.tryParse(ends) : null,
      maxDiscountMinor: max is num ? max.toInt() : null,
      rideTypes: rideTypes is List
          ? rideTypes.whereType<String>().toList()
          : const [],
      rules: rules is List ? rules.whereType<String>().toList() : const [],
      card: PromotionCard.fromJson(json['card']),
    );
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
