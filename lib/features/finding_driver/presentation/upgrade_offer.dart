import 'dart:async';

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_look.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/features/home/presentation/widgets/premium_top_actions.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// v0.18.186 (contract.json#upgradeWhileSearching; owner 2026-11-29
/// "Everything now", upgrade rule, correction "Premium ask to add money"):
/// the server's short-lived upgrade price (POST /trips/{tripId}/upgrade-quote).
/// Every number here is the server's; the app adds nothing.
class UpgradeQuote {
  const UpgradeQuote({
    required this.kind,
    required this.fromCategoryId,
    this.toCategoryId,
    this.upgradeQuoteId,
    this.fare,
    this.difference,
    this.etaMinutes,
    this.expiresAt,
    this.validitySeconds = 30,
    this.popupSeconds,
    this.popupSound = false,
  });

  /// v0.18.191 (contract.json#cancelFreeAnyTime.popup): the floating card's
  /// count-down seconds from the server (DispatchDocument.upgradePopup);
  /// null = no popup (the cancel sheet's ask, or an older server).
  final int? popupSeconds;

  /// v0.18.191: one soft sound when the floating card appears.
  final bool popupSound;

  /// `category` (switch) or `raise` (add price: the raise card).
  final String kind;
  final String fromCategoryId;
  final String? toCategoryId;
  final String? upgradeQuoteId;
  final Money? fare;
  final Money? difference;
  final int? etaMinutes;
  final DateTime? expiresAt;
  final int validitySeconds;

  bool get isRaise => kind == 'raise';

  /// PROMOTIONS price (0.18.213): this offer counted from what the rider
  /// pays: the new [fare] less the trip's Movera discount [discountMinor]
  /// (never below 0); [difference] is the server's, unchanged. The offer
  /// itself without a discount. Only what is shown: the switch is asked by
  /// [upgradeQuoteId].
  UpgradeQuote paying(int discountMinor) {
    final full = fare;
    if (discountMinor <= 0 || full == null) return this;
    final pay = full.amountMinor - discountMinor;
    return UpgradeQuote(
      kind: kind,
      fromCategoryId: fromCategoryId,
      toCategoryId: toCategoryId,
      upgradeQuoteId: upgradeQuoteId,
      fare: Money(pay < 0 ? 0 : pay, full.currency),
      difference: difference,
      etaMinutes: etaMinutes,
      expiresAt: expiresAt,
      validitySeconds: validitySeconds,
      popupSeconds: popupSeconds,
      popupSound: popupSound,
    );
  }

  static Money? _money(Object? raw) {
    if (raw is! Map) return null;
    return Money.tryMinor(raw['amountMinor'], raw['currency']);
  }

  /// Null for an answer the app cannot use (never a made-up price).
  static UpgradeQuote? fromJson(Map<String, dynamic> json) {
    final kind = json['kind'];
    final from = json['fromCategoryId'];
    if (from is! String) return null;
    if (kind == 'raise') {
      return UpgradeQuote(kind: 'raise', fromCategoryId: from);
    }
    if (kind != 'category') return null;
    final to = json['toCategoryId'];
    final id = json['upgradeQuoteId'];
    final fare = _money(json['fare']);
    final diff = _money(json['difference']);
    final expires = DateTime.tryParse('${json['expiresAt']}');
    if (to is! String || id is! String || fare == null || diff == null) {
      return null;
    }
    if (expires == null) return null;
    final eta = json['etaMinutes'];
    final valid = json['validitySeconds'];
    return UpgradeQuote(
      kind: 'category',
      fromCategoryId: from,
      toCategoryId: to,
      upgradeQuoteId: id,
      fare: fare,
      difference: diff,
      etaMinutes: eta is num ? eta.toInt() : null,
      expiresAt: expires.toUtc(),
      validitySeconds: valid is num ? valid.toInt() : 30,
      popupSeconds: switch (json['popup']) {
        {'seconds': final num s} when s >= 1 => s.toInt(),
        _ => null,
      },
      popupSound: switch (json['popup']) {
        {'sound': final bool on} => on,
        _ => false,
      },
    );
  }

  /// Seconds left from [now] (never below 0).
  int secondsLeft(DateTime now) {
    final at = expiresAt;
    if (at == null) return 0;
    final left = at.difference(now.toUtc()).inMilliseconds / 1000;
    return left <= 0 ? 0 : left.ceil();
  }
}

/// Owner 2026-11-29 ("make some blue colors here on the cadre and the
/// electricity logo"): the app's existing blue (the Home pin blue).
const Color upgradeBlue = PremiumTopActions.pinBlue;

String _plus(Money m) => '+${formatMoney(m)}';

String _clock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// The card on the searching sheet (mockup b): "Snabbare upphämtning?",
/// category · price · ETA and a black "Byt".
class UpgradeSearchCard extends StatelessWidget {
  const UpgradeSearchCard({
    super.key,
    required this.quote,
    required this.categoryName,
    required this.onSwitch,
  });

  final UpgradeQuote quote;
  final String categoryName;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final price = formatMoney(quote.fare!);
    final line = quote.etaMinutes == null
        ? l10n.scUpgradeCardLineNoEta(categoryName, price)
        : l10n.scUpgradeCardLine(categoryName, price, '${quote.etaMinutes}');
    return Container(
      key: const ValueKey('upgrade-search-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: upgradeBlue, width: 1.5),
      ),
      child: Row(
        children: [
          const _BoltBox(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.scUpgradeCardTitle,
                  style: moveraFont(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: CancelLook.ink,
                  ),
                ),
                Text(
                  line,
                  style: moveraFont(fontSize: 12.5, color: CancelLook.grey),
                ),
              ],
            ),
          ),
          _SwitchPill(onTap: onSwitch),
        ],
      ),
    );
  }
}

/// The card on the "taking long" cancel sheet (mockup d2): the offer, the
/// "Gäller 0:30" count-down from the server's expiresAt and a bar.
class UpgradeCountdownCard extends StatefulWidget {
  const UpgradeCountdownCard({
    super.key,
    required this.quote,
    required this.categoryName,
    required this.onSwitch,
    this.onExpired,
    this.clock,
    this.showCountdown = true,
  });

  /// Owner 2026-11-30 ("On avboka resan without time counting"): false on
  /// the cancel sheet: no "Valid 0:30" chip and no bar; Switch stays on (an
  /// expired price is answered by the server with a fresh one).
  final bool showCountdown;

  final UpgradeQuote quote;
  final String categoryName;
  final VoidCallback onSwitch;
  final VoidCallback? onExpired;

  /// A seam for tests and screenshots.
  final DateTime Function()? clock;

  @override
  State<UpgradeCountdownCard> createState() => _UpgradeCountdownCardState();
}

class _UpgradeCountdownCardState extends State<UpgradeCountdownCard> {
  Timer? _timer;
  bool _told = false;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (widget.quote.secondsLeft(_now()) == 0 && !_told) {
        _told = true;
        widget.onExpired?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final q = widget.quote;
    final left = q.secondsLeft(_now());
    final share = q.validitySeconds <= 0
        ? 0.0
        : (left / q.validitySeconds).clamp(0.0, 1.0);
    final price = formatMoney(q.fare!);
    if (!widget.showCountdown) return _compact(context, q, price);
    return Container(
      key: const ValueKey('upgrade-countdown-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: upgradeBlue, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _BoltBox(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.scTakingLongUpgrade(
                        widget.categoryName,
                        _plus(q.difference!),
                      ),
                      style: moveraFont(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: CancelLook.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      q.etaMinutes == null
                          ? l10n.scTakingLongNewPriceNoEta(price)
                          : l10n.scTakingLongNewPrice(price, '${q.etaMinutes}'),
                      style: moveraFont(fontSize: 12.5, color: CancelLook.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (widget.showCountdown)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: CancelLook.box,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _CalmPulse(
                        key: ValueKey('upgrade-timer'),
                        to: 1.12,
                        child: Icon(Icons.timer_outlined, size: 15),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.scOfferValid(_clock(left)),
                        key: const ValueKey('upgrade-countdown'),
                        style: moveraFont(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: CancelLook.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              const Spacer(),
              _SwitchPill(
                onTap: left > 0 || !widget.showCountdown
                    ? widget.onSwitch
                    : null,
              ),
            ],
          ),
          if (widget.showCountdown) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: share,
                minHeight: 3,
                backgroundColor: const Color(0xFFEEF0F1),
                color: upgradeBlue,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Bug 2026-11-30 (owner v3 look, upgrade-popup-v3-en.png): the cancel
  /// sheet's card is compact: a plain blue bolt (no filled tile), the
  /// offer line, then the new price with Switch on the same row; no timer.
  Widget _compact(BuildContext context, UpgradeQuote q, String price) {
    final l10n = context.l10n;
    return Container(
      key: const ValueKey('upgrade-countdown-card'),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: upgradeBlue, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const _CalmPulse(
            key: ValueKey('upgrade-bolt'),
            child: Icon(
              Icons.bolt_rounded,
              key: ValueKey('upgrade-bolt-plain'),
              size: 24,
              color: upgradeBlue,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.scTakingLongUpgrade(
                    widget.categoryName,
                    _plus(q.difference!),
                  ),
                  style: moveraFont(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: CancelLook.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  q.etaMinutes == null
                      ? l10n.scTakingLongNewPriceNoEta(price)
                      : l10n.scTakingLongNewPrice(price, '${q.etaMinutes}'),
                  style: moveraFont(fontSize: 12.5, color: CancelLook.grey),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _SwitchPill(onTap: widget.onSwitch),
        ],
      ),
    );
  }
}

/// Owner 2026-11-29 ("very light animation on the electricity logo", "the
/// Gäller 0:19 make animation also there, light"): a calm pulse, scale 1.0 to
/// [to] and back over about 1.6 s (easeInOut). The bolt and the count-down's
/// timer icon use it, in step. No animation when the system asks for reduced
/// motion (MediaQuery.disableAnimations); the controller is disposed with the
/// card.
class _CalmPulse extends StatefulWidget {
  const _CalmPulse({super.key, required this.child, this.to = 1.06});

  final Widget child;
  final double to;

  @override
  State<_CalmPulse> createState() => _CalmPulseState();
}

class _CalmPulseState extends State<_CalmPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  /// One turn of [_pulse] = up and down again, so its value alone says both
  /// where in the pulse the icon is and which way it moves.
  late final Animation<double> _scale = _pulse
      .drive(
        TweenSequence<double>([
          TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 1),
          TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: 1),
        ]),
      )
      .drive(CurveTween(curve: Curves.easeInOut))
      .drive(Tween<double>(begin: 1, end: widget.to));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      // In step with every other pulse on screen: the phase comes from the
      // frame's time, the same for all of one frame (the clock moves on
      // while the frame is built), not from when this widget appeared.
      final frame = SchedulerBinding.instance.currentSystemFrameTimeStamp;
      _pulse.value = (frame.inMilliseconds % 1600) / 1600;
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

/// The blue bolt square, with the calm pulse.
class _BoltBox extends StatelessWidget {
  const _BoltBox();

  @override
  Widget build(BuildContext context) {
    return _CalmPulse(
      key: const ValueKey('upgrade-bolt'),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: upgradeBlue,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.bolt_rounded, size: 20, color: Colors.white),
      ),
    );
  }
}

class _SwitchPill extends StatelessWidget {
  const _SwitchPill({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 38),
      child: FilledButton(
        key: const ValueKey('upgrade-switch'),
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: upgradeBlue,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: const StadiumBorder(),
        ),
        child: Text(
          context.l10n.scUpgradeSwitch,
          style: moveraFont(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Mockup c: "Byt till {category}?" with the old price struck through, the
/// new price, the difference, the pickup ETA and "Betala i bilen" (or
/// [paymentName], the ride's other method). True when the rider tapped
/// "Byt till {category}".
Future<bool> showUpgradeConfirmSheet(
  BuildContext context, {
  required UpgradeQuote quote,
  required String fromName,
  required String toName,
  required Money currentFare,
  String? paymentName,
  ValueListenable<String?>? paymentNames,
}) async {
  final ok = await MoveraSheet.show<bool>(
    context: context,
    builder: (_) => UpgradeConfirmSheet(
      quote: quote,
      fromName: fromName,
      toName: toName,
      currentFare: currentFare,
      paymentName: paymentName,
      paymentNames: paymentNames,
    ),
  );
  return ok == true;
}

class UpgradeConfirmSheet extends StatelessWidget {
  const UpgradeConfirmSheet({
    super.key,
    required this.quote,
    required this.fromName,
    required this.toName,
    required this.currentFare,
    this.paymentName,
    this.paymentNames,
  });

  final UpgradeQuote quote;
  final String fromName;
  final String toName;
  final Money currentFare;

  /// Plan job 2: the ride's payment method; null = Pay in the car.
  final String? paymentName;

  /// Row L-CATEGORY-SHEET-OLD-METHOD: the method's name as it changes
  /// while the sheet is open (another phone); wins over [paymentName].
  final ValueListenable<String?>? paymentNames;

  @override
  Widget build(BuildContext context) {
    final names = paymentNames;
    if (names == null) return _build(context, paymentName);
    return ValueListenableBuilder<String?>(
      valueListenable: names,
      builder: (context, name, _) => _build(context, name),
    );
  }

  Widget _build(BuildContext context, String? paymentName) {
    final l10n = context.l10n;
    final inset = MediaQuery.paddingOf(context).bottom;
    Widget row(
      String a,
      String b, {
      bool strong = false,
      bool strike = false,
      bool last = false,
    }) => Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFF0F1F2))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              a,
              style: moveraFont(
                fontSize: strong ? 15 : 14,
                fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
                color: strong ? CancelLook.ink : CancelLook.grey,
              ),
            ),
          ),
          Text(
            b,
            style: moveraFont(
              fontSize: strong ? 15 : 14,
              fontWeight: strong || last ? FontWeight.w600 : FontWeight.w400,
              color: strike ? const Color(0xFF9AA0A5) : CancelLook.ink,
              decoration: strike ? TextDecoration.lineThrough : null,
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CancelSheetHeader(
            title: l10n.scUpgradeConfirmTitle(toName),
            subtitle: l10n.scUpgradeConfirmBody,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CancelLook.line, width: 1.5),
            ),
            child: Column(
              children: [
                row(fromName, formatMoney(currentFare), strike: true),
                row(toName, formatMoney(quote.fare!), strong: true),
                row(
                  l10n.scUpgradeDifference,
                  _plus(quote.difference!),
                  last: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.schedule_rounded, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  switch ((quote.etaMinutes, paymentName)) {
                    (null, null) => l10n.scUpgradePickupLineNoEta,
                    (null, final name?) => name,
                    (final eta?, null) => l10n.scUpgradePickupLine('$eta'),
                    (final eta?, final name?) => l10n.scUpgradePickupLineMethod(
                      '$eta',
                      name,
                    ),
                  },
                  style: moveraFont(
                    fontSize: 13,
                    color: const Color(0xFF3C4146),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          CancelMainButton(
            key: const ValueKey('upgrade-confirm'),
            label: l10n.scUpgradeConfirmButton(toName),
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 4),
          CancelTextButton(
            key: const ValueKey('upgrade-keep'),
            label: l10n.scUpgradeKeep,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
  }
}

/// A category id as the rider reads it: the contract seed's label
/// (contract.json#categories.labels), translated where the app translates it.
String upgradeCategoryName(String id) => rideNameFor(switch (id) {
  'economy' => 'Movera',
  'comfort' => 'Comfort',
  'premium' => 'Premium',
  'priority' => 'Priority',
  'xl' => 'Movera XL',
  'electric' => 'Electric',
  'pet' => 'Movera Pet',
  'child_seat' => 'Kids seat',
  _ => id,
});

/// v0.18.191 (contract.json#cancelFreeAnyTime.popup; owner 2026-11-30
/// mockup v3 "Yes, build", Rules plan/screens-2026-11-29/
/// cancel-adjust-pickup/upgrade-popup-v3-*.png): the floating card over the
/// search map: a plain blue bolt in a light circle, the offer line, the new
/// price and ETA, a count-down to [until], a flat Switch and a small X.
/// Simple, white, one soft shadow; the button has no shadow.
class UpgradePopupCard extends StatefulWidget {
  const UpgradePopupCard({
    super.key,
    required this.quote,
    required this.categoryName,
    required this.until,
    required this.seconds,
    required this.onSwitch,
    required this.onClose,
    this.clock,
    this.image,
  });

  /// v0.18.192 (contract.json#searchingSheet.popup): the admin's picture
  /// (https link or data URL); null = the built-in clock picture.
  final String? image;

  final UpgradeQuote quote;
  final String categoryName;
  final DateTime until;
  final int seconds;
  final VoidCallback onSwitch;
  final VoidCallback onClose;
  final DateTime Function()? clock;

  @override
  State<UpgradePopupCard> createState() => _UpgradePopupCardState();
}

class _UpgradePopupCardState extends State<UpgradePopupCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final q = widget.quote;
    final now = (widget.clock ?? DateTime.now)();
    final ms = widget.until.difference(now).inMilliseconds;
    final left = ms <= 0 ? 0 : (ms / 1000).ceil();
    final share = widget.seconds <= 0
        ? 0.0
        : (left / widget.seconds).clamp(0.0, 1.0);
    final price = formatMoney(q.fare!);
    // Owner 2026-11-30 (approved popup-clock-sv.png, contract v0.18.192
    // contract.json#searchingSheet.popup): the clock picture with a light
    // white fade top-left, no coloured border, a thin light edge and a strong
    // soft shadow; black text, blue bolt, blue Byt, timer pill, blue line.
    return Container(
      key: const ValueKey('upgrade-popup'),
      constraints: const BoxConstraints(minHeight: 230),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x14000000)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
          BoxShadow(
            color: Color(0x47000000),
            blurRadius: 40,
            offset: Offset(0, 18),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: searchingImage(
              widget.image,
              Image.asset(
                'assets/images/searching/popup_clock.jpg',
                key: const ValueKey('upgrade-popup-image'),
                fit: BoxFit.cover,
                alignment: const Alignment(0.5, 0),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment(0.4, 0.4),
                  colors: [Color(0xA6FFFFFF), Color(0x00FFFFFF)],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Owner 2026-11-30: a plain blue bolt, no tile.
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.bolt_rounded,
                        key: ValueKey('upgrade-popup-bolt'),
                        color: upgradeBlue,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 230),
                        alignment: Alignment.topLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.scTakingLongUpgrade(
                                widget.categoryName,
                                _plus(q.difference!),
                              ),
                              style: moveraFont(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                                color: const Color(0xFF111111),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              q.etaMinutes == null
                                  ? l10n.scTakingLongNewPriceNoEta(price)
                                  : l10n.scTakingLongNewPrice(
                                      price,
                                      '${q.etaMinutes}',
                                    ),
                              style: moveraFont(
                                fontSize: 12.5,
                                color: const Color(0xFF444444),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Semantics(
                      button: true,
                      label: MaterialLocalizations.of(context).closeButtonLabel,
                      child: InkResponse(
                        key: const ValueKey('upgrade-popup-close'),
                        onTap: widget.onClose,
                        radius: 20,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0x14000000),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: Color(0xFF111111),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 72),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xB8FFFFFF),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.timer_outlined,
                            size: 15,
                            color: upgradeBlue,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            l10n.scOfferValid(_clock(left)),
                            key: const ValueKey('upgrade-popup-countdown'),
                            style: moveraFont(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF111111),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 40),
                      child: FilledButton(
                        key: const ValueKey('upgrade-popup-switch'),
                        onPressed: widget.onSwitch,
                        style: FilledButton.styleFrom(
                          backgroundColor: upgradeBlue,
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          l10n.scUpgradeSwitch,
                          style: moveraFont(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: share,
                    minHeight: 4,
                    backgroundColor: const Color(0x59FFFFFF),
                    color: upgradeBlue,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
