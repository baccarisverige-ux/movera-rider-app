import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// What lies under the address card on Home (owner, "New rider design"):
/// "For you" (round pictures), "More for you" (photo cards), then the ride
/// cards. Every one of them opens something the app already has, but for
/// "Gift card": that one is only shown until it is built (owner 2027-01-02).
class HomeForYou extends StatelessWidget {
  const HomeForYou({
    super.key,
    required this.onSchedule,
    required this.onAirport,
    this.onSomeone,
    required this.onRide,
    required this.onSafety,
    required this.onPlaces,
    required this.onPayment,
  });

  final VoidCallback onSchedule;
  final VoidCallback onAirport;

  /// Books for someone else; null where the zone does not have it.
  final VoidCallback? onSomeone;

  /// Starts a booking with this ride category chosen.
  final ValueChanged<String> onRide;
  final VoidCallback onSafety;
  final VoidCallback onPlaces;
  final VoidCallback onPayment;

  static const String _dir = 'assets/images/rider_home';

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(l10n.homeForYou),
        SizedBox(height: s(8)),
        _Strip(
          key: const ValueKey('home-for-you'),
          left: s(8),
          children: [
            _Round(
              key: const ValueKey('home-for-you-schedule'),
              label: l10n.homeBookTime,
              onTap: onSchedule,
              picture: Center(
                child: Transform.translate(
                  offset: Offset(0, -s(.7)),
                  child: HomeCalendar(
                    size: s(44 * .7),
                    word: '12',
                    number: true,
                  ),
                ),
              ),
            ),
            _Round(
              key: const ValueKey('home-for-you-gift'),
              label: l10n.homeGiftCard,
              onTap: null,
              picture: _Shaded(
                shadeTop: 53.96,
                shadeWidth: 34.2,
                child: Image.asset('$_dir/gift.webp', width: s(45 * .7)),
              ),
            ),
            if (onSomeone case final onSomeone?)
              _Round(
                key: const ValueKey('home-for-you-someone'),
                label: l10n.homeBookForSomeone,
                onTap: onSomeone,
                picture: _Shaded(
                  shadeTop: 57.3,
                  shadeWidth: 18.46,
                  child: Image.asset(
                    '$_dir/someone.webp',
                    width: s(24.29 * .7),
                  ),
                ),
              ),
            _Round(
              key: const ValueKey('home-for-you-airport'),
              label: l10n.homeAirport,
              onTap: onAirport,
              picture: Center(
                child: Image.asset('$_dir/airport.webp', width: s(80 * .7)),
              ),
            ),
            _Round(
              key: const ValueKey('home-for-you-delivery'),
              label: l10n.homeDelivery,
              onTap: () => onRide('delivery'),
              picture: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    top: s(40 + 12.23 * .7),
                    child: _Shade(
                      width: s(56 * .7),
                      height: s(6 * .7),
                      blur: s(3.5 * .7),
                      color: const Color(0x4D0F141C),
                    ),
                  ),
                  Image.asset('$_dir/courier.webp', width: s(49)),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: s(26)),
        _Heading(l10n.homeMoreForYou),
        SizedBox(height: s(15)),
        _Strip(
          key: const ValueKey('home-more-for-you'),
          left: s(20),
          gap: s(12),
          children: [
            _PhotoCard(
              key: const ValueKey('home-more-safety'),
              picture: '$_dir/safety.webp',
              title: l10n.homeSafety,
              body: l10n.homeSafetyBody,
              onTap: onSafety,
            ),
            _PhotoCard(
              key: const ValueKey('home-more-places'),
              picture: '$_dir/places.webp',
              title: l10n.homeYourPlaces,
              body: l10n.homeYourPlacesBody,
              onTap: onPlaces,
            ),
            _PhotoCard(
              key: const ValueKey('home-more-payment'),
              picture: '$_dir/payment.webp',
              title: l10n.navPayment,
              body: l10n.homePaymentBody,
              onTap: onPayment,
            ),
          ],
        ),
        SizedBox(height: s(32)),
        _Strip(
          key: const ValueKey('home-ride-cards'),
          left: s(20),
          gap: s(12),
          children: [
            _RideCard(
              key: const ValueKey('home-ride-electric'),
              picture: '$_dir/electric.webp',
              pictureAt: const Rect.fromLTWH(112, 29, 244, 133.2),
              title: l10n.homeRideElectric,
              body: l10n.homeRideElectricBody,
              onTap: () => onRide('electric'),
            ),
            _RideCard(
              key: const ValueKey('home-ride-xl'),
              picture: '$_dir/xl.webp',
              pictureAt: const Rect.fromLTWH(132, 18, 222, 140.6),
              title: 'XL',
              body: l10n.homeRideXlBody,
              onTap: () => onRide('xl'),
            ),
            _RideCard(
              key: const ValueKey('home-ride-premium'),
              picture: '$_dir/premium.webp',
              pictureAt: const Rect.fromLTWH(112, 41, 244, 120),
              title: 'Premium',
              body: l10n.homeRidePremiumBody,
              onTap: () => onRide('premium'),
            ),
          ],
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: HomeDesign.side),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: HomeDesign.display(20, weight: FontWeight.w600, spacing: -.45),
      ),
    ),
  );
}

/// A row that scrolls sideways; what stands out of a card is not cut.
class _Strip extends StatelessWidget {
  const _Strip({
    super.key,
    required this.left,
    required this.children,
    this.gap = 0,
  });

  final double left;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    physics: const ClampingScrollPhysics(),
    clipBehavior: Clip.none,
    padding: EdgeInsets.only(left: left, right: HomeDesign.side),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0 && gap > 0) SizedBox(width: gap),
          child,
        ],
      ],
    ),
  );
}

class _Tap extends StatelessWidget {
  const _Tap({
    required this.label,
    required this.onTap,
    required this.radius,
    required this.child,
  });

  final String label;
  final VoidCallback? onTap;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap == null ? null : true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: child,
      ),
    ),
  );
}

class _Round extends StatelessWidget {
  const _Round({
    super.key,
    required this.label,
    required this.picture,
    required this.onTap,
  });

  final String label;
  final Widget picture;

  /// Null: only shown.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    final text = MediaQuery.textScalerOf(context).scale(1);
    return _Tap(
      label: label,
      onTap: onTap,
      radius: s(20),
      child: SizedBox(
        width: s(88) * (text > 1.15 ? text * .87 : 1),
        child: Column(
          children: [
            SizedBox(width: s(80), height: s(68), child: _Lower(picture)),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: HomeDesign.text(
                11.7,
                weight: FontWeight.w500,
                color: const Color(0xFF47494E),
                spacing: -.05,
                height: 1.21,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A picture on its soft shade. The measures are the design's own, drawn
/// there at .7 in an 80 point circle.
class _Shaded extends StatelessWidget {
  const _Shaded({
    required this.shadeTop,
    required this.shadeWidth,
    required this.child,
  });

  final double shadeTop;
  final double shadeWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned(
          top: s(40 + (shadeTop - 40) * .7),
          child: _Shade(
            width: s(shadeWidth * .7),
            height: s(6 * .7),
            blur: s(3.5 * .7),
            color: const Color(0x420F141C),
          ),
        ),
        child,
      ],
    );
  }
}

/// The picture stands in the middle of an 80 point circle; the words begin
/// over its lower edge.
class _Lower extends StatelessWidget {
  const _Lower(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => OverflowBox(
    alignment: Alignment.topCenter,
    minHeight: HomeDesign.s(80),
    maxHeight: HomeDesign.s(80),
    child: child,
  );
}

/// A soft round shadow on the ground.
class _Shade extends StatelessWidget {
  const _Shade({
    required this.width,
    required this.height,
    required this.blur,
    required this.color,
  });

  final double width;
  final double height;
  final double blur;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: CustomPaint(painter: _ShadePainter(blur, color)),
  );
}

class _ShadePainter extends CustomPainter {
  const _ShadePainter(this.blur, this.color);

  final double blur;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawOval(
    Offset.zero & size,
    Paint()
      ..color = color
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur),
  );

  @override
  bool shouldRepaint(_ShadePainter old) =>
      old.blur != blur || old.color != color;
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    super.key,
    required this.picture,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final String picture;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    return _Tap(
      label: '$title, $body',
      onTap: onTap,
      radius: s(20),
      child: SizedBox(
        width: s(232),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: s(232),
              height: s(134),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: HomeDesign.line,
                borderRadius: BorderRadius.circular(s(20)),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(s(20)),
                border: Border.all(color: const Color(0x0D17181B)),
              ),
              child: OverflowBox(
                alignment: Alignment.topLeft,
                maxWidth: double.infinity,
                maxHeight: double.infinity,
                child: Transform.translate(
                  offset: Offset(-s(4), 0),
                  child: Image.asset(picture, width: s(242)),
                ),
              ),
            ),
            SizedBox(height: s(10)),
            Padding(
              padding: EdgeInsets.only(left: s(1)),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HomeDesign.display(
                  15.5,
                  weight: FontWeight.w600,
                  spacing: -.25,
                ),
              ),
            ),
            SizedBox(height: s(3.2)),
            Padding(
              padding: EdgeInsets.only(left: s(1)),
              child: Text(
                body,
                maxLines: MediaQuery.textScalerOf(context).scale(1) >= 1.6
                    ? 4
                    : 2,
                overflow: TextOverflow.ellipsis,
                style: HomeDesign.display(13, color: HomeDesign.tabGrey),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RideCard extends StatelessWidget {
  const _RideCard({
    super.key,
    required this.picture,
    required this.pictureAt,
    required this.title,
    required this.body,
    required this.onTap,
  });

  final String picture;

  /// Where the car stands, in design points from the card's corner.
  final Rect pictureAt;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = HomeDesign.s;
    final text = MediaQuery.textScalerOf(context).scale(1);
    // Large text: the card grows until the car, which keeps to its lower
    // edge, stands clear under the two lines.
    final words = 18 + (22 * 1.12 + 1.4 + 13.5 * 1.15) * text;
    final more =
        s(math.max(0, words - pictureAt.top)) *
        HomeDesign.clamp01((text - 1) / .3);
    final ground = pictureAt.bottom;
    return SizedBox(
      width: s(344),
      height: s(140) + more,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: SilverBox(
              radius: s(24),
              child: _Tap(
                label: '$title, $body, ${context.l10n.homeChoose}',
                onTap: onTap,
                radius: s(24),
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: s(pictureAt.left + 14),
                      top: s(ground - 19) + more,
                      child: _Shade(
                        width: s(pictureAt.width - 22),
                        height: s(24),
                        blur: s(12),
                        color: const Color(0x33141A24),
                      ),
                    ),
                    Positioned(
                      left: s(pictureAt.left + 40),
                      top: s(ground - 14) + more,
                      child: _Shade(
                        width: s(pictureAt.width - 72),
                        height: s(9),
                        blur: s(5),
                        color: const Color(0x6B0C121C),
                      ),
                    ),
                    Positioned(
                      left: s(pictureAt.left),
                      top: s(pictureAt.top) + more,
                      width: s(pictureAt.width),
                      child: Image.asset(picture),
                    ),
                    Positioned(
                      left: s(20),
                      right: s(20),
                      top: s(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: HomeDesign.display(
                              22,
                              weight: FontWeight.w600,
                              spacing: -.6,
                              height: 1.12,
                            ),
                          ),
                          SizedBox(height: s(1.4)),
                          Text(
                            body,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: HomeDesign.display(
                              13.5,
                              color: const Color(0xFF5F656D),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: s(20),
                      bottom: s(18),
                      child: Container(
                        constraints: BoxConstraints(minHeight: s(34)),
                        alignment: Alignment.center,
                        padding: EdgeInsets.symmetric(horizontal: s(16)),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(s(34)),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1217181B),
                              offset: Offset(0, 2),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: Text(
                          context.l10n.homeChoose,
                          style: HomeDesign.text(13.5, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
