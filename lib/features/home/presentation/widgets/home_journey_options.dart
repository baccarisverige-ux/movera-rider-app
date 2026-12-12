import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_journey_section.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// Mockup texts that are not in the app yet ('Rides', 'Spent', 'Start your
/// journey') are English only; they become l10n keys when one is built.
///
/// Owner 2026-12-12 (MOCKUP ONLY, mockup before building): three calm
/// redesigns of Home's "Your month" card and "Start your journey" cards, in
/// the confirm sheet's Option A style: one palette (ink, one grey,
/// hairlines, one blue accent), two text weights (Roboto 400 / 600), one
/// card style, aligned left edges. Drawn only when
/// [HomeJourneySection.debugLook] is set (screenshots); the app draws the
/// section as it was.
enum HomeJourneyLook { a, b, c }

const Color _ink = Color(0xFF111111);
const Color _grey = Color(0xFF6E6E73);
const Color _hair = Color(0xFFECECEE);
const Color _wash = Color(0xFFF5F5F7);
const Color _accent = Color(0xFF1A4FD6);
const String _art = 'assets/images/menu';

TextStyle _t(double size, {bool strong = false, Color color = _ink}) =>
    GoogleFonts.roboto(
      fontSize: size,
      fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
      color: color,
      height: 1.25,
    );

/// One "Start your journey" entry.
class JourneyEntry {
  const JourneyEntry(this.title, this.picture, this.icon, this.onTap);

  final String title;
  final String picture;
  final IconData icon;
  final VoidCallback onTap;
}

/// The section in [look], with the month's [stats] ([known]: a history
/// read has succeeded) and the three [entries].
class HomeJourneyOption extends StatelessWidget {
  const HomeJourneyOption({
    super.key,
    required this.look,
    required this.stats,
    required this.known,
    required this.entries,
  });

  final HomeJourneyLook look;
  final MonthRideStats stats;
  final bool known;
  final List<JourneyEntry> entries;

  String get _rides => known ? '${stats.rides}' : '–';
  String get _spent => !known
      ? '–'
      : stats.spent.isEmpty
      ? '0'
      : stats.spent.map(formatMoney).join(' · ');
  String _co2(BuildContext context) =>
      context.l10n.homeCo2Kg(L10n.formatDecimal(stats.co2AvoidedKg));

  @override
  Widget build(BuildContext context) => switch (look) {
    HomeJourneyLook.a => _optionA(context),
    HomeJourneyLook.b => _optionB(context),
    HomeJourneyLook.c => _optionC(context),
  };

  Widget _title(String text) => Text(text, style: _t(16, strong: true));

  Widget _bars({double height = 28, double width = 72}) {
    final counts = stats.ridesPerWeek;
    final max = counts.fold<int>(0, (m, c) => c > m ? c : m);
    return SizedBox(
      width: width,
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < counts.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Container(
                height: max == 0
                    ? height * 0.15
                    : height * (0.15 + 0.85 * counts[i] / max),
                decoration: BoxDecoration(
                  color: counts[i] == 0 ? _hair : _accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String value, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: _t(18, strong: true)),
      const SizedBox(height: 2),
      Text(label, style: _t(12.5, color: _grey)),
    ],
  );

  Widget _hairline({double indent = 0}) => Container(
    height: 1,
    margin: EdgeInsets.only(left: indent),
    color: _hair,
  );

  Widget _chevron() => const Icon(
    Icons.chevron_right_rounded,
    size: 22,
    color: Color(0xFFB0B0B5),
  );

  // ---- A: flat list --------------------------------------------------------
  Widget _optionA(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: _title(context.l10n.homeYourMonth(stats.monthName))),
          _bars(),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(child: _stat(_rides, 'Rides')),
          Expanded(child: _stat(_spent, 'Spent')),
          Expanded(child: _stat(_co2(context), context.l10n.homeCo2Avoided)),
        ],
      ),
      const SizedBox(height: 16),
      _hairline(),
      const SizedBox(height: 16),
      _title('Start your journey'),
      const SizedBox(height: 4),
      for (var i = 0; i < entries.length; i++) ...[
        if (i > 0) _hairline(indent: 52),
        InkWell(
          onTap: entries[i].onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 40,
                  height: 32,
                  child: SvgPicture.asset(
                    '$_art/${entries[i].picture}.svg',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(entries[i].title, style: _t(15))),
                _chevron(),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  // ---- B: soft cards -------------------------------------------------------
  Widget _card(Widget child, {EdgeInsets? padding}) => Container(
    padding: padding ?? const EdgeInsets.all(16),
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
    child: child,
  );

  Widget _optionB(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(context.l10n.homeYourMonth(stats.monthName)),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: _stat(_rides, 'Rides')),
                Expanded(child: _stat(_spent, 'Spent')),
                _bars(height: 36, width: 80),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.eco_outlined, size: 16, color: _grey),
                const SizedBox(width: 6),
                Text(
                  '${_co2(context)} ${context.l10n.homeCo2Avoided}',
                  style: _t(12.5, color: _grey),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _title('Start your journey'),
      ),
      Row(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: entries[i].onTap,
                child: _card(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                  SizedBox(
                    height: 96,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Center(
                            child: SvgPicture.asset(
                              '$_art/${entries[i].picture}.svg',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          entries[i].title,
                          maxLines: 2,
                          style: _t(13, strong: true),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ],
  );

  // ---- C: minimal ----------------------------------------------------------
  Widget _optionC(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        context.l10n.homeYourMonth(stats.monthName),
        style: _t(13, color: _grey),
      ),
      const SizedBox(height: 4),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              known ? stats.pillText : '–',
              style: _t(20, strong: true),
            ),
          ),
          _bars(height: 24, width: 64),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        '${_co2(context)} ${context.l10n.homeCo2Avoided}',
        style: _t(12.5, color: _grey),
      ),
      const SizedBox(height: 24),
      Text('Start your journey', style: _t(13, color: _grey)),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in entries)
            Material(
              color: _wash,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: e.onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(e.icon, size: 18, color: _accent),
                      const SizedBox(width: 8),
                      Text(e.title, style: _t(14)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
}
