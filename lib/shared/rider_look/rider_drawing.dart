import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'rider_sticker.dart';

/// More of the approved drawings, in the same hand as the [RiderSticker]s:
/// the kinds of place and the lines of a booked ride.
enum RiderDrawing {
  gym,
  mall,
  school,
  airport,
  fork,
  target,
  bags,
  cardFront('card_front');

  const RiderDrawing([this._file]);

  final String? _file;

  String get asset => riderLookAsset(_file ?? name);
}

/// A drawing in the place of an old icon. The old icon's [box] keeps every
/// other thing where it was; the drawing has air around it and is painted
/// [size] points big over the middle of that box.
class RiderIconSpot extends StatelessWidget {
  const RiderIconSpot(this.asset, {super.key, required this.box, this.size});

  RiderIconSpot.sticker(
    RiderSticker sticker, {
    super.key,
    required this.box,
    this.size,
  }) : asset = sticker.asset;

  /// From [RiderSticker.asset] or [RiderDrawing.asset].
  final String asset;
  final double box;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final drawn = size ?? box;
    return SizedBox.square(
      dimension: box,
      child: OverflowBox(
        maxWidth: drawn,
        maxHeight: drawn,
        child: SvgPicture.asset(
          asset,
          width: drawn,
          height: drawn,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
