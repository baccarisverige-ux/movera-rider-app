import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';
import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/features/promotions/application/rider_promotion_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_picture.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// A ride's price before and after the promotion, in kr.
typedef PromotionPrice = ({double original, double discounted});

/// One ride category as the details sheet lists it.
class PromotionCategory {
  const PromotionCategory({
    required this.id,
    required this.name,
    this.imageKey,
    this.glyph,
  });

  final String id;
  final String name;

  /// The catalog's picture keys, for the same car as on the ride row.
  final String? imageKey;
  final String? glyph;
}

/// Rides left, validity, per-category prices and rules of the promotion.
/// Look: owner 2026-12-22, job-10-approved-info-page.png (plan job 10).
///
/// Opened from the promo ticket on the categories screen with the current
/// quotes, so every category shows its price with the promotion; opened
/// elsewhere (Pay with) without prices it only says which categories are
/// included.
class PromotionDetailsSheet extends StatelessWidget {
  const PromotionDetailsSheet({
    super.key,
    required this.promotion,
    required this.categories,
    this.prices = const {},
    this.now,
    this.currency = Money.defaultCurrency,
    this.cap,
  });

  static const Color _ink = Color(0xFF000000);
  static const Color _muted = Color(0xFF6D6D6D);
  static const Color _green = Color(0xFF347F54);
  static const Color _greenSoft = Color(0xFFE4EFE8);
  static const Color _line = Color(0xFFE0E0E2);
  static const Color _warn = Color(0xFFB4452B);

  final RiderPromotion promotion;
  final List<PromotionCategory> categories;

  /// Current quote prices by category id; empty when no destination is set.
  final Map<String, PromotionPrice> prices;

  /// ISO-4217 code of [prices] (the pickup's zone).
  final String currency;

  /// Q10: the most a promotion takes off one trip in this zone, set by
  /// Admin per country (`RiderAppConfig.promoCap`), in [currency]. Null:
  /// no cap is set, and none is shown.
  final Money? cap;

  /// Clock for the "days left" line; tests pin it.
  final DateTime? now;

  /// Opens the sheet. [categories] default to the live ride catalog
  /// ([catalog], else the app's); [prices] are the current quotes when the
  /// caller has them.
  static Future<void> open(
    BuildContext context,
    RiderPromotion promotion, {
    List<PromotionCategory>? categories,
    Map<String, PromotionPrice> prices = const {},
    String? currency,
    RideCatalogController? catalog,
  }) async {
    // rider-61: the categories Select Ride offers (loaded at start-up from
    // the server, else the cache), not the built-in fallback list with the
    // ones admin may switch on later.
    final list =
        categories ??
        [
          for (final ride in (catalog ?? AppScope.instance.catalog).current)
            PromotionCategory(
              id: ride.id,
              name: ride.name,
              imageKey: ride.image,
              glyph: ride.glyph,
            ),
        ];
    // Without a trip, the zone the rider is in decides the money.
    final code = currency ?? (await currentRiderZone()).currency;
    Money? cap;
    try {
      cap = (await AppScope.instance.riderConfig.forTrip(
        currency: code,
      ))?.promoCap;
    } catch (_) {
      cap = null;
    }
    if (!context.mounted) return;
    return MoveraSheet.show<void>(
      context: context,
      barrierColor: const Color(0x66000000),
      builder: (_) => RiderSheetGround(
        radius: 0,
        child: PromotionDetailsSheet(
          promotion: promotion,
          categories: list,
          prices: prices,
          currency: code,
          cap: cap,
        ),
      ),
    );
  }

  /// "30 Nov 2026" in the app language.
  static String _date(DateTime d) => L10n.formatDate(d, 'd MMM y');

  /// "Valid until 30 Nov 2026 · 48 days left", "Ends today" or "Expired".
  static String validityText(RiderPromotion promotion, DateTime now) {
    final ends = promotion.endsAt?.toLocal();
    if (ends == null) return L10n.current.noEndDate;
    if (!now.isBefore(ends)) return L10n.current.expiredOn(_date(ends));
    // rider-u158: calendar days. Two local midnights are 23 h apart
    // across spring-forward, and inDays rounded that down a day.
    final today = DateTime.utc(now.year, now.month, now.day);
    final last = DateTime.utc(ends.year, ends.month, ends.day);
    final days = last.difference(today).inDays;
    if (days <= 0) return L10n.current.endsToday;
    return L10n.current.validUntilDays(_date(ends), days);
  }

  /// The most one ride gets: the promotion's own limit, which the server
  /// counts with, when the answer says its currency; else the zone's ([cap],
  /// Q10). Null: no limit known, none is shown.
  Money? get _limit {
    final own = promotion.maxDiscountMinor;
    if (own != null && own > 0 && promotion.currency == currency) {
      return Money(own, currency);
    }
    return cap != null && cap!.currency == currency ? cap : null;
  }

  /// The date line of the approved picture; "Ends today", "Expired ..." and
  /// "No end date" as before.
  static String _validLine(RiderPromotion promotion, DateTime now) {
    final ends = promotion.endsAt?.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    if (ends == null ||
        !now.isBefore(ends) ||
        DateTime(ends.year, ends.month, ends.day) == today) {
      return validityText(promotion, now);
    }
    return L10n.current.promoInfoValidUntil(_date(ends));
  }

  String _kr(double major) =>
      formatMoney(Money.fromLegacyMajor(major, currency));

  TextStyle _t(double size, {FontWeight w = FontWeight.w400, Color c = _ink}) =>
      moveraFont(fontSize: size, fontWeight: w, color: c);

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.current;
    final clock = now ?? DateTime.now();
    final ends = promotion.endsAt;
    final expired = ends != null && !clock.isBefore(ends);
    final usedUp = promotion.ridesLeft <= 0;
    final left = promotion.ridesLeft.clamp(0, promotion.ridesTotal);
    final used = (promotion.ridesTotal - left).clamp(0, 999);
    final inset = MediaQuery.paddingOf(context).bottom;
    final limit = _limit;
    // The title is the promotion's own; one that does not say the percent
    // gets it on the line below, as before.
    final titleSaysPercent = promotion.title.contains(
      RegExp('(^|\\D)${promotion.percentOff}\\s?%'),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD6D6D8),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Icon(Icons.local_offer_rounded, size: 24, color: _green),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      promotion.title,
                      style: _t(23, w: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    titleSaysPercent
                        ? l10n.promoInfoRidesLeft('$left', promotion.ridesTotal)
                        : l10n.promoOffLeftOf(
                            '${promotion.percentOff}',
                            '$left',
                            '${promotion.ridesTotal}',
                          ),
                    style: _t(14.5, c: _muted),
                  ),
                ),
                if (expired || usedUp) ...[
                  const SizedBox(width: 10),
                  Text(
                    expired ? l10n.expired : l10n.allUsed,
                    style: _t(14.5, w: FontWeight.w500, c: _muted),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: promotion.ridesTotal == 0
                    ? 0
                    : used / promotion.ridesTotal,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
                backgroundColor: _greenSoft,
                color: _green,
              ),
            ),
            const SizedBox(height: 20),
            _meta(
              Icons.schedule_rounded,
              _validLine(promotion, clock),
              color: expired ? _warn : _ink,
            ),
            if (limit != null) ...[
              const SizedBox(height: 14),
              _meta(null, l10n.promoInfoUpTo(formatMoney(limit))),
            ],
            const SizedBox(height: 24),
            // One physical pixel.
            Container(
              key: const ValueKey('promotion-details-line'),
              height: 1 / MediaQuery.devicePixelRatioOf(context),
              color: _line,
            ),
            const SizedBox(height: 20),
            Text(l10n.promoInfoPrices, style: _t(16.5, w: FontWeight.w500)),
            const SizedBox(height: 4),
            for (final category in categories) _categoryRow(context, category),
            if (prices.isEmpty) ...[
              const SizedBox(height: 8),
              Text(l10n.pricesAfterDestination, style: _t(13, c: _muted)),
            ],
            if (promotion.rules.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (final rule in promotion.rules)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $rule', style: _t(13, c: _muted)),
                ),
            ],
            const SizedBox(height: 18),
            ButtonMinHeight(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                key: const ValueKey('promotion-details-close'),
                style: FilledButton.styleFrom(
                  backgroundColor: _ink,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  l10n.gotIt,
                  style: _t(17, w: FontWeight.w500, c: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A line with its thin icon ([icon] null: the percent sign in a ring).
  Widget _meta(IconData? icon, String text, {Color color = _ink}) => Row(
    children: [
      if (icon == null)
        CustomPaint(size: const Size(19, 19), painter: _PercentRing(color))
      else
        Icon(icon, size: 19, color: color),
      const SizedBox(width: 12),
      Expanded(
        child: Text(text, style: _t(15, c: color)),
      ),
    ],
  );

  Widget _categoryRow(BuildContext context, PromotionCategory category) {
    final included = promotion.appliesTo(category.id);
    final price = prices[category.id];
    final Widget trailing;
    if (price == null) {
      trailing = Text(
        included ? L10n.current.included : L10n.current.notIncluded,
        style: _t(
          14,
          w: included ? FontWeight.w500 : FontWeight.w400,
          c: included ? _green : _muted,
        ),
      );
    } else if (!included || price.discounted >= price.original) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_kr(price.original), style: _t(16, w: FontWeight.w500)),
          const SizedBox(width: 10),
          Text(L10n.current.notIncluded, style: _t(13, c: _muted)),
        ],
      );
    } else {
      trailing = Semantics(
        label: L10n.current.wasNowPromo(
          _kr(price.original),
          _kr(price.discounted),
        ),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _kr(price.original),
                style: _t(
                  14,
                  c: _muted,
                ).copyWith(decoration: TextDecoration.lineThrough),
              ),
              const SizedBox(width: 10),
              Text(_kr(price.discounted), style: _t(16, w: FontWeight.w700)),
            ],
          ),
        ),
      );
    }
    final name = Text(
      rideNameFor(category.name),
      style: _t(15.5, w: FontWeight.w500, c: included ? _ink : _muted),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Row(
        children: [
          // The ride rows' own picture, its car 52 pt wide.
          SizedBox(
            width: RidePicture.width * 52 / 59,
            height: RidePicture.height * 52 / 59,
            child: FittedBox(
              child: RidePicture(
                rideId: category.id,
                imageKey: category.imageKey,
                glyph: category.glyph,
              ),
            ),
          ),
          const SizedBox(width: 9),
          // Large text: the price goes under the name, so no word is broken.
          if (MediaQuery.textScalerOf(context).scale(1) >= 1.6)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  name,
                  FittedBox(fit: BoxFit.scaleDown, child: trailing),
                  const SizedBox(height: 10),
                ],
              ),
            )
          else ...[
            Expanded(child: name),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.5,
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: trailing),
            ),
          ],
        ],
      ),
    );
  }
}

/// The approved picture's percent sign in a thin ring (20 x 20 drawing).
class _PercentRing extends CustomPainter {
  const _PercentRing(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas
      ..scale(size.width / 20)
      ..drawCircle(const Offset(10, 10), 7.8, line)
      ..drawLine(const Offset(7.2, 12.8), const Offset(12.8, 7.2), line)
      ..drawCircle(const Offset(7.6, 7.6), 0.9, line)
      ..drawCircle(const Offset(12.4, 12.4), 0.9, line);
  }

  @override
  bool shouldRepaint(_PercentRing old) => old.color != color;
}
