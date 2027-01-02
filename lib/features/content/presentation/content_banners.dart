import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/core/content/rider_content_controller.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The rider banners published from the admin's Content page (slots
/// rider-banner-1 … 6, contract v0.10.0 §19), in the rider's language, each
/// with its https image when it has one. Expired ones are hidden. Nothing
/// is drawn when there is none.
class ContentBanners extends StatelessWidget {
  const ContentBanners({super.key, required this.controller});

  final RiderContentController controller;

  static const height = 112.0;

  /// HOME CARDS K-R: while Home cards are served the ON banners are cards
  /// in the Plan ahead slot, so this row is not drawn (widget and data
  /// kept). OFF: exactly as before.
  static bool get drawnOnHome => !HomeCardsSettings.serving;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, HomeCardsSettings.config]),
      builder: (context, _) {
        final banners = controller.banners;
        if (banners.isEmpty || !drawnOnHome) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SizedBox(
            height: height,
            child: ListView.separated(
              key: const Key('content-banners'),
              scrollDirection: Axis.horizontal,
              itemCount: banners.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) =>
                  ContentBanner(item: banners[i], wide: banners.length == 1),
            ),
          ),
        );
      },
    );
  }
}

class ContentBanner extends StatelessWidget {
  const ContentBanner({super.key, required this.item, this.wide = false});

  final ContentItem item;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final image = item.image;
    return Container(
      key: ValueKey('content-banner-${item.slot}'),
      width: wide ? width - 40 : width * 0.78,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(RiderLook.cardRadius),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: moveraFont(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: RiderLook.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.textIn(L10n.code),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: moveraFont(
                      fontSize: 12,
                      height: 1.3,
                      color: RiderLook.sheetSubtitle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (image != null)
            SizedBox(
              width: 96,
              height: double.infinity,
              child: Image.network(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );
  }
}
