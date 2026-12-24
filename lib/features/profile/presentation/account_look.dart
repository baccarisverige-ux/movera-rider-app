import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/widgets/app_icon_asset.dart';

/// A row of the Account page as the approved picture draws it: the sticker,
/// the title and the arrow. [heard] is the line a screen reader also says
/// (it was shown under the title before the rider look).
class AccountLookRow extends StatelessWidget {
  const AccountLookRow({
    super.key,
    required this.sticker,
    required this.title,
    required this.heard,
    required this.onTap,
    this.value,
  });

  final RiderSticker sticker;
  final String title;
  final String heard;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$title\n$heard',
    onTap: onTap,
    child: ExcludeSemantics(
      child: RiderRow(
        sticker: sticker,
        title: title,
        value: value,
        onTap: onTap,
      ),
    ),
  );
}

/// The rider's photo, or the first letters of the name on slate; without a
/// name the person mark as before.
class AccountInitials extends StatelessWidget {
  const AccountInitials({
    super.key,
    required this.name,
    this.photoAsset,
    this.size = 104 / 3,
  });

  final String name;
  final String? photoAsset;
  final double size;

  /// "AB" for "Ada Berg", "A" for one name, empty without a name.
  static String of(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '';
    final first = words.first.characters.first;
    final last = words.length > 1 ? words.last.characters.first : '';
    return '$first$last'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final photo = photoAsset;
    final letters = of(name);
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: photo != null
              ? Image.asset(photo, fit: BoxFit.cover)
              : ColoredBox(
                  color: RiderLook.slate,
                  child: Center(
                    child: letters.isEmpty
                        ? AppIconAsset(
                            AppAssets.solarUserRounded,
                            size: size * .5,
                            color: Colors.white,
                          )
                        // A mark in a round of its own size.
                        : Text(
                            letters,
                            textScaler: TextScaler.noScaling,
                            style: moveraFont(
                              fontSize: size * .4,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
        ),
      ),
    );
  }
}
