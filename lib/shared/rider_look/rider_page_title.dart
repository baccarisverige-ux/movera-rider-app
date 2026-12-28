import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';

import 'rider_look_colors.dart';
import 'rider_sticker.dart';

/// The big title of a page on the blue, the grey line under it and the
/// sticker at the right. The words come first: with large text or a narrow
/// phone they wrap beside the sticker, never under it.
class RiderPageTitle extends StatelessWidget {
  const RiderPageTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.sticker,
    this.stickerSize = 160 / 3,
  });

  final String title;
  final String? subtitle;
  final RiderSticker? sticker;
  final double stickerSize;

  static final titleStyle = moveraFont(
    fontSize: 76 / 3,
    fontWeight: FontWeight.w600,
    letterSpacing: -2 / 3,
    height: 92 / 76,
    color: RiderLook.ink,
  );
  static final subtitleStyle = moveraFont(
    fontSize: 38 / 3,
    height: 58 / 38,
    letterSpacing: 0,
    color: RiderLook.pageSubtitle,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(header: true, child: Text(title, style: titleStyle)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: subtitleStyle),
              ],
            ],
          ),
        ),
        if (sticker != null) ...[
          const SizedBox(width: 12),
          RiderStickerIcon(sticker!, size: stickerSize),
        ],
      ],
    ),
  );
}
