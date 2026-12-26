import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The approved drawings (assets/images/rider_look): stickers with a black
/// outline and a white edge, and the pictures of the cards.
enum RiderSticker {
  bell,
  bin,
  book,
  bulb,

  /// Paying as Business (black leather); a saved place Work is [work].
  business,
  call,
  carHeadset('car'),
  car('car0'),
  card('card2'),
  cash,
  chat,
  check,
  clock('clk'),
  document('doc'),
  info('eye'),
  flag,
  food('fork'),
  gender('gen'),
  globe,
  gym,
  home('homei'),
  company('house'),
  leaf,
  lock,
  mail,
  mall,
  credit('mcr'),
  nameTag('name'),
  signOut('out'),
  person,
  phone,
  pin,
  pinPink('pink'),
  plane,
  apps('plug'),
  plus,
  people('ppl'),
  school,
  share,
  shield,
  star,
  starOff('star_off'),
  wallet,
  work,

  /// The Payments tab, the booking's Payment page and Home's favourites row
  /// only (owner 2026-12-26).
  plusWhite('plus_white'),

  /// Add Payment Method and Add card only (owner 2026-12-26).
  cardFine('card_fine');

  const RiderSticker([this._file]);

  final String? _file;

  String get asset => riderLookAsset(_file ?? name);

  /// The drawing of a saved place, by its type (home, work, gym, ...).
  static RiderSticker forPlace(String type) => switch (type) {
    'home' => home,
    'work' || 'office' => work,
    'gym' => gym,
    'mall' => mall,
    'school' => school,
    'airport' => plane,
    'family' => people,
    'restaurant' => food,
    _ => pin,
  };
}

/// The wide pictures (scenes 846 x 406, big ones 803 x 596).
enum RiderPicture {
  city('city', 1206 / 400),
  moveraRace('scene_movera_race', 846 / 406),
  payInTheCar('scene_pay_in_the_car', 846 / 406),
  saveYourPlaces('scene_save_your_places', 846 / 406),
  yourSafety('scene_your_safety', 846 / 406),
  bigAllSet('big_all_set', 803 / 596),
  bigCheckThePlate('big_check_the_plate', 803 / 596),
  bigPayInTheCar('big_pay_in_the_car', 803 / 596);

  const RiderPicture(this._file, this.aspectRatio);

  final String _file;
  final double aspectRatio;

  String get asset => riderLookAsset(_file);
}

String riderLookAsset(String name) => 'assets/images/rider_look/$name.svg';

/// One sticker, [size] points square. Only a drawing: a screen reader hears
/// the row or button it stands in.
class RiderStickerIcon extends StatelessWidget {
  const RiderStickerIcon(this.sticker, {super.key, this.size = 92 / 3});

  final RiderSticker sticker;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    sticker.asset,
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

/// A sticker in the place of a smaller old icon: it takes [room] points and
/// is painted [size] big over the free space around it, so nothing moves.
class RiderStickerInRoom extends StatelessWidget {
  const RiderStickerInRoom(
    this.sticker, {
    super.key,
    required this.room,
    required this.size,
  });

  final RiderSticker sticker;
  final double room;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: room,
    child: OverflowBox(
      maxWidth: size,
      maxHeight: size,
      child: RiderStickerIcon(sticker, size: size),
    ),
  );
}
