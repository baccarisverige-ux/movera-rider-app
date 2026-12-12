import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';

/// MOCKUP (owner 2026-12-12: "I wanted the size like Uber, but keep swipe
/// like today"): the searching cards as a horizontal swipe, one card at a
/// time with the next one peeking at the edge, each card big: a tall
/// picture (2/3 of the card) edge to edge with rounded top corners, then a
/// big bold title and one short line on a white card with a thin border.
/// No button inside: a tap on the card opens what its button opened.
/// Drawn only by the Finding your driver mockup look.
class SearchingBigCarousel extends StatefulWidget {
  const SearchingBigCarousel({
    super.key,
    required this.cards,
    required this.lang,
    required this.onAction,
    this.cardHeight = 420,
  });

  final List<SearchingCardSettings> cards;
  final String lang;
  final ValueChanged<String> onAction;
  final double cardHeight;

  @override
  State<SearchingBigCarousel> createState() => _SearchingBigCarouselState();
}

class _SearchingBigCarouselState extends State<SearchingBigCarousel> {
  final PageController _pages = PageController(viewportFraction: 0.9);
  int _index = 0;

  static const Color _ink = Color(0xFF111111);
  static const Color _grey = Color(0xFF6E6E73);
  static const Color _line = Color(0xFFE6E6EA);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Widget _card(SearchingCardSettings card) {
    final picture = widget.cardHeight * 2 / 3;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: _line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('searching-big-card-${card.id}'),
          onTap: () => widget.onAction(card.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: picture,
                child: searchingImage(
                  card.image,
                  Image.asset(
                    SearchingCardStack.builtInImages[card.id] ??
                        SearchingCardStack.builtInImages['safety']!,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.titleIn(widget.lang),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        card.textIn(widget.lang),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.roboto(
                          fontSize: 15,
                          height: 1.3,
                          color: _grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    if (cards.isEmpty) return const SizedBox.shrink();
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Column(
        key: const ValueKey('searching-big-carousel'),
        children: [
          SizedBox(
            height: widget.cardHeight,
            child: PageView.builder(
              controller: _pages,
              padEnds: false,
              itemCount: cards.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => _card(cards[i]),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < cards.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _index
                        ? const Color(0xFF111111)
                        : const Color(0xFFCFD5DB),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
