import 'package:flutter/material.dart';
import 'package:movera_rider/core/constants/appfontweight.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_layout.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_text_widget.dart';

/// Where the cards' pictures come from (tests swap the provider).
abstract final class HomeCardImages {
  /// Today's Plan ahead picture: the Plan ahead card's picture, and every
  /// card's picture until its own has loaded.
  static const fallbackAsset = 'assets/images/advance_booking_driver.webp';

  static ImageProvider Function(String url) provider = _network;
  static ImageProvider _network(String url) => NetworkImage(url);

  @visibleForTesting
  static void debugReset() => provider = _network;
}

/// HOME CARDS H2: one wide card. Title (2 lines) + text + pill button on
/// the left, picture on the right (~42 %, cover-cropped in a fixed box),
/// the card's colour, today's card radius. It fills the box it is given
/// (the slot keeps today's Plan ahead height).
class HomeWideCard extends StatelessWidget {
  const HomeWideCard({
    super.key,
    required this.card,
    this.onAction,
    this.zoom = 0,
    this.onPictureFailed,
  });

  final HomeCard card;

  /// Null: no button (no screen wired for the card's action).
  final VoidCallback? onAction;

  /// 0..1, the very slow picture zoom (0 with reduce motion).
  final double zoom;
  final VoidCallback? onPictureFailed;

  @override
  Widget build(BuildContext context) {
    final lang = L10n.code;
    final ink = HomeCardInk.on(card.colour);
    final radius = BorderRadius.circular(HomeSheetLayout.cardRadius);
    final title = card.titleIn(lang);
    final body = card.bodyIn(lang);
    return Semantics(
      container: true,
      button: onAction != null,
      label: '$title. $body',
      onTap: onAction,
      excludeSemantics: false,
      child: GestureDetector(
        onTap: onAction,
        behavior: HitTestBehavior.opaque,
        child: ClipRRect(
          borderRadius: radius,
          child: ColoredBox(
            color: card.colour,
            child: LayoutBuilder(
              builder: (context, box) {
                final roomy = box.maxHeight >= 130;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 58,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ExcludeSemantics(
                              child: TextWidget(
                                text: title,
                                color: ink,
                                fontSize: 17,
                                fontWeight: fwBold,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (roomy) ...[
                              const SizedBox(height: 4),
                              ExcludeSemantics(
                                child: TextWidget(
                                  text: body,
                                  color: ink.withValues(alpha: 0.86),
                                  fontSize: 11.5,
                                  fontWeight: fwNormal,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            const Spacer(),
                            if (onAction != null)
                              _Pill(
                                label: card.buttonIn(lang),
                                background: ink,
                                ink: card.colour,
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 42,
                      child: _Picture(
                        card: card,
                        lang: lang,
                        zoom: zoom,
                        onFailed: onPictureFailed,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.background,
    required this.ink,
  });

  final String label;
  final Color background;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('home-card-button'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: ExcludeSemantics(
        child: TextWidget(
          text: label,
          color: ink,
          fontSize: 12.5,
          fontWeight: fwSemiBold,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({
    required this.card,
    required this.lang,
    required this.zoom,
    this.onFailed,
  });

  final HomeCard card;
  final String lang;
  final double zoom;
  final VoidCallback? onFailed;

  @override
  Widget build(BuildContext context) {
    final fallback = Image.asset(
      HomeCardImages.fallbackAsset,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      cacheWidth: 600,
    );
    final url = card.imageUrl;
    Widget picture;
    if (url == null) {
      // A default card with no picture shows its colour; Plan ahead keeps
      // today's picture.
      picture = card.kind == HomeCardKind.planAhead
          ? fallback
          : const SizedBox.expand();
    } else {
      picture = Semantics(
        container: true,
        image: true,
        label: card.altIn(lang),
        child: Image(
          image: HomeCardImages.provider(
            card.imageVersion > 0 ? '$url?v=${card.imageVersion}' : url,
          ),
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          frameBuilder: (context, child, frame, sync) =>
              frame == null && !sync ? fallback : child,
          errorBuilder: (context, error, stack) {
            if (onFailed != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) => onFailed!());
            }
            return fallback;
          },
        ),
      );
    }
    return ClipRect(
      child: Transform.scale(
        scale: 1 + 0.04 * zoom.clamp(0.0, 1.0),
        child: SizedBox.expand(child: picture),
      ),
    );
  }
}
