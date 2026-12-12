import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Owner 2026-12-12 (MOCKUP ONLY): "Recent places" in place of Home's "Your
/// month" + "Start your journey": the rider's last 2-3 destinations (name and
/// a short address); one tap starts a booking to that place. In the confirm
/// sheet's Option A style (ink, one grey, hairlines, one blue accent, Roboto
/// 400 / 600). Hidden with no history. Three looks to choose from.
enum RecentPlacesLook { rows, card, tiles }

/// Which section Home shows under "Schedule a ride" (Fable step 0 rules):
/// a. one recent place or more: "Recent" only, at most 3, never mixed with
///    Popular; b. no recent place: "Popular" (the country's list from the
///    server), at most 3; c. neither: the old "Your month" + "Start your
///    journey" sections, as today (Rule 21).
enum HomePlacesSection { recent, popular, old }

HomePlacesSection homePlacesSectionFor({
  required List<String> recent,
  required List<String> popular,
}) {
  bool any(List<String> l) => l.any((a) => a.trim().isNotEmpty);
  if (any(recent)) return HomePlacesSection.recent;
  if (any(popular)) return HomePlacesSection.popular;
  return HomePlacesSection.old;
}

const Color _ink = Color(0xFF111111);
const Color _grey = Color(0xFF6E6E73);
const Color _hair = Color(0xFFECECEE);
const Color _wash = Color(0xFFF5F5F7);
const Color _accent = Color(0xFF1A4FD6);

TextStyle _t(double size, {bool strong = false, Color color = _ink}) =>
    GoogleFonts.roboto(
      fontSize: size,
      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
      color: color,
      height: 1.25,
    );

/// A recent address as a name (up to the first comma) and the rest.
({String name, String detail}) splitRecentAddress(String address) {
  final text = address.trim();
  final comma = text.indexOf(',');
  if (comma < 0) return (name: text, detail: '');
  return (
    name: text.substring(0, comma).trim(),
    detail: text.substring(comma + 1).trim(),
  );
}

class HomeRecentPlaces extends StatelessWidget {
  const HomeRecentPlaces({
    super.key,
    required this.look,
    required this.addresses,
    required this.onTap,
    this.title = 'Recent',
    this.popular = false,
  });

  /// The "Popular" list (no history yet): a pin, not the clock.
  final bool popular;

  final RecentPlacesLook look;

  /// The last destinations, newest first; at most three are shown.
  final List<String> addresses;
  final void Function(String address) onTap;
  final String title;

  @override
  Widget build(BuildContext context) {
    final places = addresses.where((a) => a.trim().isNotEmpty).take(3).toList();
    if (places.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('home-recent-places'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(title, style: _t(16, strong: true)),
        ),
        switch (look) {
          RecentPlacesLook.rows => _rows(places),
          RecentPlacesLook.card => _card(_rows(places, inCard: true)),
          RecentPlacesLook.tiles => _tiles(places),
        },
      ],
    );
  }

  Widget _icon({bool soft = true}) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: soft ? _wash : Colors.white,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: Icon(
      popular ? Icons.place_outlined : Icons.schedule_rounded,
      size: 17,
      color: _grey,
    ),
  );

  Widget _rows(List<String> places, {bool inCard = false}) => Column(
    children: [
      for (var i = 0; i < places.length; i++) ...[
        if (i > 0)
          Container(
            height: 1,
            margin: const EdgeInsets.only(left: 46),
            color: _hair,
          ),
        InkWell(
          key: ValueKey('home-recent-$i'),
          onTap: () => onTap(places[i]),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: 11,
              horizontal: inCard ? 14 : 0,
            ),
            child: Row(
              children: [
                _icon(),
                const SizedBox(width: 14),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final p = splitRecentAddress(places[i]);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // A long name: two lines at most, then "…".
                          Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _t(15),
                          ),
                          if (p.detail.isNotEmpty)
                            Text(
                              p.detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _t(12.5, color: _grey),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: Color(0xFFB0B0B5),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  Widget _card(Widget child) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x12000000),
          blurRadius: 14,
          offset: Offset(0, 3),
        ),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(color: Colors.white, child: child),
  );

  Widget _tiles(List<String> places) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < places.length; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: Material(
            color: _wash,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: ValueKey('home-recent-$i'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => onTap(places[i]),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: SizedBox(
                  height: 92,
                  child: Builder(
                    builder: (_) {
                      final p = splitRecentAddress(places[i]);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.place_outlined,
                            size: 20,
                            color: _accent,
                          ),
                          const Spacer(),
                          Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _t(14, strong: true),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _t(12, color: _grey),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}
