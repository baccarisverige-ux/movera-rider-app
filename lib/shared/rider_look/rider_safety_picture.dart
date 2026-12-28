import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'rider_sticker.dart';

/// The approved drawings at the top of the safety pages, in the same hand as
/// the [RiderSticker]s.
enum RiderSafetyPicture {
  people('ppl'),
  plane('plane'),
  route('route'),
  lamp('lamp'),
  book('safety_book');

  const RiderSafetyPicture(this._file);

  final String _file;

  String get asset => riderLookAsset(_file);
}

/// One drawing, [size] points square. Only a drawing: a screen reader hears
/// the words under it.
class RiderSafetyArt extends StatelessWidget {
  const RiderSafetyArt(this.picture, {super.key, this.size = 96});

  final RiderSafetyPicture picture;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    picture.asset,
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}
