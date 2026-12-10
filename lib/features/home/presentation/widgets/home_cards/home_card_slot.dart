import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/content/rider_content.dart';
import 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_card_story.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_wide_card.dart';

export 'package:movera_rider/features/home/presentation/widgets/advance_booking_card.dart';

/// HOME CARDS F1: Home's one-line swap (`AdvanceBookingCard(` ->
/// `homeCardSlot(`, same arguments). With the build switch OFF this IS
/// today's card (same widget, same key: the tree does not change); with it
/// ON, the slot.
Widget homeCardSlot({
  Key? key,
  required VoidCallback onOpenSchedule,
  VoidCallback? onOpenPlanRide,
}) => HomeCardsSettings.enabled
    ? HomeCardSlot(
        key: key,
        onOpenSchedule: onOpenSchedule,
        onOpenPlanRide: onOpenPlanRide,
      )
    : AdvanceBookingCard(key: key, onOpenSchedule: onOpenSchedule);

/// HOME CARDS H1/H5/H6 + K-R: the Plan ahead slot. Exactly today's space
/// (today's card is laid out unseen under the cards, so the slot has its
/// height and shrinks with the same fit rule). Not served / no card / every
/// picture failed -> today's Plan ahead card. One card -> that card alone
/// (no bars, no timer). Two or more -> the story. The admin's ON rider
/// banners (Content) follow the default cards; the old banner row is then
/// not drawn (`ContentBanners.drawnOnHome`).
class HomeCardSlot extends StatefulWidget {
  const HomeCardSlot({
    super.key,
    required this.onOpenSchedule,
    this.onOpenPlanRide,
    this.onOpenSafety,
    this.onOpenPromotionDetails,
    this.banners,
  });

  final VoidCallback onOpenSchedule;
  final VoidCallback? onOpenPlanRide;
  final VoidCallback? onOpenSafety;
  final VoidCallback? onOpenPromotionDetails;

  /// The Content banners; null = the app's (AppScope content).
  final List<ContentItem>? banners;

  /// Today's banner colour (`ContentBanner`).
  static const bannerColour = Color(0xFFEAF2F8);

  @override
  State<HomeCardSlot> createState() => _HomeCardSlotState();
}

class _HomeCardSlotState extends State<HomeCardSlot> {
  /// Cards whose picture failed: left out of the story.
  final Set<String> _failed = {};

  static HomeCard? _bannerCard(ContentItem item) {
    final image = item.image;
    final https = image != null && Uri.tryParse(image)?.scheme == 'https';
    return HomeCard(
      id: 'banner:${item.slot}',
      kind: HomeCardKind.banner,
      order: 1 << 20,
      title: {for (final l in HomeCard.langs) l: item.title},
      body: {for (final l in HomeCard.langs) l: item.textIn(l)},
      button: const {},
      // Today's banner has no tap target: no button.
      action: null,
      colour: HomeCardSlot.bannerColour,
      imageUrl: https ? image : null,
      alt: {for (final l in HomeCard.langs) l: item.title},
      bannerId: item.slot,
    );
  }

  List<HomeCard> _cards(HomeCardsConfig config, List<ContentItem> banners) {
    final bookLater = HomeCardsSettings.bookLaterOn();
    final cards = [
      for (final c in config.cards)
        if (bookLater || c.kind != HomeCardKind.planAhead) c,
    ];
    final sent = {for (final c in cards) ?c.bannerId};
    for (final b in banners) {
      if (sent.contains(b.slot)) continue;
      if (_bannerCard(b) case final card?) cards.add(card);
    }
    return [
      for (final c in cards)
        if (!_failed.contains(c.id)) c,
    ];
  }

  VoidCallback? _actionFor(HomeCard card) => switch (card.action) {
    HomeCardAction.openSchedule => widget.onOpenSchedule,
    HomeCardAction.openPlanRide => widget.onOpenPlanRide,
    HomeCardAction.openSafety => widget.onOpenSafety,
    HomeCardAction.openPromotionDetails => widget.onOpenPromotionDetails,
    HomeCardAction.openBannerDetails || null => null,
  };

  void _pictureFailed(HomeCard card) {
    if (!mounted || _failed.contains(card.id)) return;
    setState(() => _failed.add(card.id));
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.banners == null ? AppScope.instance.content : null;
    return ListenableBuilder(
      listenable: Listenable.merge([HomeCardsSettings.config, ?content]),
      builder: (context, _) {
        final config = HomeCardsSettings.config.value;
        final today = AdvanceBookingCard(onOpenSchedule: widget.onOpenSchedule);
        if (config == null || !HomeCardsSettings.serving) return today;
        final cards = _cards(config, widget.banners ?? content!.banners);
        if (cards.isEmpty) return today;
        final Widget shown;
        if (cards.length == 1) {
          final card = cards.single;
          shown = HomeWideCard(
            key: ValueKey('home-card-${card.id}'),
            card: card,
            onAction: _actionFor(card),
            onPictureFailed: () => _pictureFailed(card),
          );
        } else {
          shown = HomeCardStory(
            cards: cards,
            actionFor: _actionFor,
            secondsPerCard: config.storySeconds,
            switchMs: config.switchMs,
            onPictureFailed: _pictureFailed,
          );
        }
        return Stack(
          children: [
            // Today's card, unseen: gives the slot today's height (and its
            // fit shrink) whatever the texts.
            Visibility(
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: AdvanceBookingCard(onOpenSchedule: () {}),
            ),
            Positioned.fill(child: shown),
          ],
        );
      },
    );
  }
}
