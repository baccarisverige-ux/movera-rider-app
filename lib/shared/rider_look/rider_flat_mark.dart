import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'rider_sticker.dart';

/// The flat marks of the new design (owner 2027-01-02): no outline in white,
/// no colours but the green of the note. Each in the size of his pictures.
enum RiderFlatMark {
  /// Pay in car.
  cash(Size(26, 18)),

  /// Paying as Business / Personal.
  business(Size(27, 27)),
  person(Size(27, 27)),

  /// Movera's own mark, without the yellow.
  credit(Size(26, 26)),

  /// A plain plus, no circle.
  plus(Size(16, 16)),

  /// Two arrows: the wallet has no activity yet.
  toAndFrom(Size(46, 39), 'to_and_from');

  const RiderFlatMark(this.size, [this._file]);

  final Size size;
  final String? _file;

  String get asset => riderLookAsset('flat_${_file ?? name}');
}

/// A [RiderFlatMark]. Only a drawing: a screen reader hears its row.
class RiderFlatIcon extends StatelessWidget {
  const RiderFlatIcon(this.mark, {super.key, this.scale = 1});

  final RiderFlatMark mark;
  final double scale;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    mark.asset,
    width: mark.size.width * scale,
    height: mark.size.height * scale,
    excludeFromSemantics: true,
  );
}
