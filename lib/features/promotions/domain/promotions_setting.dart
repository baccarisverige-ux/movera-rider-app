/// PROMOTIONS a4 (plan/PROMOTIONS-STEPS-S2.md P5): the ONE setting
/// `promotions.enabled`, stored in each country's settings document, default
/// OFF in every country (OFF until the accountant answers there). OFF = the
/// app exactly as today: no voucher field, no hint, no promotions asked for.
class PromotionsSetting {
  const PromotionsSetting({this.enabled = false});

  static const off = PromotionsSetting();

  final bool enabled;

  /// Reads `promotions.enabled` from the country settings document. Anything
  /// but a literal `true` (absent, an older server, a malformed value) is OFF.
  factory PromotionsSetting.fromWire(Object? document) => switch (document) {
    {'promotions': {'enabled': true}} => const PromotionsSetting(enabled: true),
    _ => off,
  };
}
