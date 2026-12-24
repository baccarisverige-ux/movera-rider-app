import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';
import 'rider_sticker.dart' show riderLookAsset;

/// The parts of the approved white sheets and pages (payment, blocked):
/// no blue, a grey line at the top and grey words.
abstract final class RiderPlain {
  /// The grey words under a title.
  static const words = Color(0xFF5C656C);

  /// The reason under "Your account is blocked".
  static const strong = Color(0xFF3A414A);

  /// The loading bars on a grey card and the light that runs over them.
  static const bar = Color(0xFFDCE6F2);
  static const barLight = Color(0xFFE9EDF5);

  static const top = BorderRadius.vertical(top: Radius.circular(26));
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
          color: Color(0xFFD5D8DF),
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
  gym('gym'),
  school('school'),
  cup('cup'),
  verified('verified'),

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
