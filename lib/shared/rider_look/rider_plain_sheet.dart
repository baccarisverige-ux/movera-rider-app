import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';
import 'rider_sky.dart' show riderSheetGround;
import 'rider_sticker.dart' show RiderPicture, riderLookAsset;

/// The parts of the approved white sheets and pages (payment, blocked):
/// no blue, a grey line at the top and grey words.
abstract final class RiderPlain {
  /// The grey words under a title.
  static const words = Color(0xFF5C656C);

  /// The reason under "Your account is blocked".
  static const strong = Color(0xFF3A414A);

  /// The loading bars on a grey card and the light that runs over them.
  static const bar = RiderLook.cardLine;
  static const barLight = RiderLook.card;

  /// A button that cannot be used yet, and its words.
  static const off = Color(0xFFE9ECF2);
  static const offWords = Color(0xFF9AA1AD);

  /// A hint in a grey field and the ring of an empty choice: dark enough to
  /// read on [RiderLook.card] (4.5:1).
  static const hint = RiderLook.muted;

  /// Red words, and the round red button of a call.
  static const red = Color(0xFFD93A2F);
  static const callRed = Color(0xFFE8493F);

  /// The pale grey sky inside a drawing (Cscene.js): no blue ground.
  static const scene = Color(0xFFEEF1F6);
  static const sceneEnd = Color(0xFFFBFCFE);

  static const top = BorderRadius.vertical(top: Radius.circular(26));
}

/// The kit's ground of a sheet over the map ([riderSheetGround]): what the
/// owner says about the top of a sheet is changed there and nowhere else.
class RiderSheetGround extends StatelessWidget {
  const RiderSheetGround({super.key, required this.child, this.radius = 28});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: riderSheetGround(radius: radius),
    // A tap still shows on the ground.
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// The grey line at the top of a white sheet.
class RiderSheetLine extends StatelessWidget {
  const RiderSheetLine({super.key, required this.below});

  /// The room under the line.
  final double below;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.only(bottom: below),
      child: const DecoratedBox(
        decoration: ShapeDecoration(
          color: RiderLook.handle,
          shape: StadiumBorder(),
        ),
        child: SizedBox(width: 40, height: 4),
      ),
    ),
  );
}

/// The drawings of these pages. Only pictures: a screen reader hears the
/// words beside them.
enum RiderPlainDrawing {
  cardDeclined('card_declined'),
  accountBlocked('account_blocked'),
  accountPaused('account_paused'),
  calendar('calendar'),

  /// The blue car on a square field, so that it stays inside its box.
  car('car'),
  music('music'),
  warning('warning'),
  done('done'),
  cup('cup'),
  verified('verified'),
  update('update'),
  bank('bank'),

  /// The town of [RiderPicture.city] in light grey.
  city('city'),

  /// The wide scene of "Your ride is taking longer" (224 x 82).
  longRide('long_ride');

  const RiderPlainDrawing(this._file);

  final String _file;

  String get asset => riderLookAsset('plain_$_file');

  Widget picture(double size) => SvgPicture.asset(
    asset,
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

/// A drawing a little larger than its [room]: it has a white edge of its own,
/// and the words beside it keep the place they had beside the old icon.
class RiderSmallDrawing extends StatelessWidget {
  const RiderSmallDrawing(
    this.asset, {
    super.key,
    required this.size,
    required this.room,
  });

  final String asset;
  final double size;
  final double room;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: room,
    child: OverflowBox(
      minWidth: 0,
      minHeight: 0,
      maxWidth: size,
      maxHeight: size,
      child: SvgPicture.asset(
        asset,
        width: size,
        height: size,
        excludeFromSemantics: true,
      ),
    ),
  );
}

/// The marks of a route: the green dot of the pickup, the blue one of a stop
/// and the red square of the drop-off.
enum RiderRouteMark {
  pickup(Color(0xFF2F9E5B), 3),
  stop(RiderLook.blue, 3),
  dropoff(Color(0xFFF2705F), 2.5);

  const RiderRouteMark(this._fill, this._line);

  final Color _fill;
  final double _line;

  Widget get mark => SizedBox.square(
    dimension: 12,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: _fill,
        shape: this == dropoff ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: this == dropoff ? BorderRadius.circular(3) : null,
        border: Border.all(color: RiderLook.ink, width: _line),
      ),
    ),
  );
}

/// The town with the blue car, as wide as its room allows (282 x 113).
class RiderTownPicture extends StatelessWidget {
  const RiderTownPicture({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 282,
          height: 113,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [RiderPlain.scene, RiderPlain.sceneEnd],
                      ),
                    ),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: SvgPicture.asset(
                        RiderPlainDrawing.city.asset,
                        width: 282,
                        height: 282 / RiderPicture.city.aspectRatio,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 90,
                top: 60.6,
                child: RiderPlainDrawing.car.picture(56.4),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A grey round button that keeps its page's own button and states.
ButtonStyle riderGreyButtonStyle({required double fontSize}) =>
    OutlinedButton.styleFrom(
      backgroundColor: RiderLook.card,
      foregroundColor: RiderLook.ink,
      minimumSize: const Size.fromHeight(52),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      textStyle: moveraFont(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
    );
