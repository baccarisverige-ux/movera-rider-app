import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/destination_search/domain/place_suggestion.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';

/// AIRPORT-TERMINAL (owner 2026-12-14, confirmed mockups in Rules
/// mockups/airport-select-airline-2026-12-14): the airport sheet's parts,
/// in the rider look (2026-12-24, ov-airport.png).

const airportInk = RiderLook.ink;
const airportMuted = RiderTripLook.muted;
const _hairline = Color(0xFFE9EBEF);

TextStyle airportText(
  double size, {
  FontWeight w = FontWeight.w400,
  Color c = airportInk,
}) => moveraFont(fontSize: size, fontWeight: w, color: c);

/// "Terminal 2D", or "Terminals 2F, 2E" for an airline at several points.
String airlineTerminalText(AirportPickup airport, AirportAirline airline) {
  final labels = [for (final id in airline.pointIds) ?airport.point(id)?.label];
  if (labels.length == 1) return labels.single;
  final short = [
    for (final l in labels) l.replaceFirst(RegExp(r'^Terminals? '), ''),
  ];
  return L10n.current.airportTerminals(short.join(', '));
}

/// The Terminal | Airline switch: the selected pill is white on grey.
class AirportModeSwitch extends StatelessWidget {
  const AirportModeSwitch({
    super.key,
    required this.airline,
    required this.onChanged,
  });

  final bool airline;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool value, Key key) {
      final on = airline == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 34,
              alignment: Alignment.center,
              decoration: on
                  ? BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(17),
                      boxShadow: const [
                        BoxShadow(
                          color: RiderLook.cardShadow,
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    )
                  : null,
              child: Text(
                label,
                style: airportText(
                  14,
                  w: FontWeight.w600,
                  c: on ? airportInk : airportMuted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          seg(
            context.l10n.airportTerminalTab,
            false,
            const ValueKey('airport-tab-terminal'),
          ),
          seg(
            context.l10n.airportAirlineTab,
            true,
            const ValueKey('airport-tab-airline'),
          ),
        ],
      ),
    );
  }
}

/// The terminal wheel: 3D (perspective, rows curve and fade), the selected
/// row bold black on a light blue pill; a tick sound and a light haptic per row.
class AirportTerminalWheel extends StatelessWidget {
  const AirportTerminalWheel({
    super.key,
    required this.controller,
    required this.points,
    required this.selected,
    required this.onChanged,
  });

  final FixedExtentScrollController controller;
  final List<AirportPoint> points;
  final int selected;
  final ValueChanged<int> onChanged;

  /// The row tick: the system click sound and a light haptic (owner
  /// 2026-12-14 "tick tick tick, like the iPhone picker").
  static void tick() {
    SystemSound.play(SystemSoundType.click);
    HapticFeedback.selectionClick();
  }

  /// Coordinator 2026-12-14: the wheel does not turn round (no name shown
  /// twice); like the iPhone picker the chosen row sits in the middle and
  /// the space after the last row stays empty.
  bool get loops => false;

  /// The raw wheel item nearest to [current] that shows point [index].
  static int rawFor(int current, int index, int count, {required bool loops}) {
    if (!loops) return index;
    final at = current % count;
    var delta = index - at;
    if (delta > count / 2) delta -= count;
    if (delta < -count / 2) delta += count;
    return current + delta;
  }

  Widget _row(int i) {
    final n = points.length;
    var d = (i - selected).abs();
    if (loops) d = d < n - d ? d : n - d;
    return Center(
      child: Text(
        points[i].label,
        key: ValueKey('airport-wheel-${points[i].pointId}'),
        style: d == 0
            ? airportText(18, w: FontWeight.w600, c: airportInk)
            : airportText(
                16.5,
                c: d == 1 ? const Color(0xFF8A909B) : const Color(0xFFB4BAC4),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 180,
      child: Stack(
        children: [
          Center(
            child: Container(
              width: 202,
              height: 40,
              decoration: BoxDecoration(
                color: RiderLook.card,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          ListWheelScrollView.useDelegate(
            key: const ValueKey('airport-wheel'),
            controller: controller,
            itemExtent: 38,
            diameterRatio: 1.25,
            perspective: 0.004,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (raw) => onChanged(raw % points.length),
            childDelegate: loops
                ? ListWheelChildLoopingListDelegate(
                    children: [for (var i = 0; i < points.length; i++) _row(i)],
                  )
                : ListWheelChildBuilderDelegate(
                    childCount: points.length,
                    builder: (context, i) => _row(i),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The airline initials circle, in screen colours only (no logos).
class AirlineInitials extends StatelessWidget {
  const AirlineInitials({super.key, required this.airline});
  final AirportAirline airline;

  @override
  Widget build(BuildContext context) {
    final tone = airline.tone;
    return Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.fill,
        shape: BoxShape.circle,
        border: tone.border == null ? null : Border.all(color: tone.border!),
      ),
      child: Text(
        airline.initials,
        style: airportText(
          airline.initials.length > 2 ? 11 : 13,
          w: FontWeight.w600,
          c: tone.text,
        ),
      ),
    );
  }
}

/// The search field: grey, with a blue line while the rider types.
class AirlineSearchField extends StatefulWidget {
  const AirlineSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<AirlineSearchField> createState() => _AirlineSearchFieldState();
}

class _AirlineSearchFieldState extends State<AirlineSearchField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typing = _focus.hasFocus;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(
          color: typing ? RiderLook.fieldFrame : RiderLook.card,
          width: typing ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: airportMuted, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              keyboardAppearance: MoveraKeyboard.appearance,
              autocorrect: MoveraKeyboard.autocorrect,
              enableSuggestions: MoveraKeyboard.enableSuggestions,
              textInputAction: MoveraKeyboard.action,
              key: const ValueKey('airport-airline-search'),
              controller: widget.controller,
              focusNode: _focus,
              onChanged: widget.onChanged,
              style: airportText(15),
              cursorColor: RiderLook.blueText,
              decoration: InputDecoration.collapsed(
                hintText: context.l10n.airportSearchAirlines,
                hintStyle: airportText(15, c: const Color(0xFF6E6E73)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The airline list: Popular first (no query), then A-Z under letter
/// headers; a query filters by name.
class AirlineList extends StatelessWidget {
  const AirlineList({
    super.key,
    required this.airport,
    required this.query,
    required this.onTap,
    this.scroll,
  });

  final AirportPickup airport;
  final String query;
  final ValueChanged<AirportAirline> onTap;
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context) {
    final q = foldForSearch(query.trim());
    final all = [...airport.airlines]
      ..sort((a, b) => foldForSearch(a.name).compareTo(foldForSearch(b.name)));
    final rows = <Widget>[];
    if (q.isEmpty) {
      final popular = airport.airlines.where((a) => a.popular).toList();
      if (popular.isNotEmpty) {
        rows.add(_header(context.l10n.airportPopular));
        for (final a in popular) {
          rows.add(_row(a, 'popular'));
        }
      }
      String? letter;
      for (final a in all) {
        final l = a.name.characters.first.toUpperCase();
        if (l != letter) {
          letter = l;
          rows.add(_header(l));
        }
        rows.add(_row(a, 'az'));
      }
    } else {
      for (final a in all.where((a) => foldForSearch(a.name).contains(q))) {
        rows.add(_row(a, 'found'));
      }
      if (rows.isEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                context.l10n.airportNoAirline,
                style: airportText(14, c: airportMuted),
              ),
            ),
          ),
        );
      }
    }
    return ListView(
      key: const ValueKey('airport-airline-list'),
      controller: scroll,
      padding: EdgeInsets.zero,
      children: rows,
    );
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 4),
    child: Text(
      text,
      style: airportText(13, w: FontWeight.w600, c: airportMuted),
    ),
  );

  Widget _row(AirportAirline a, String section) => InkWell(
    key: ValueKey('airport-airline-$section-${a.airlineId}'),
    onTap: () => onTap(a),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _hairline)),
      ),
      child: Row(
        children: [
          AirlineInitials(airline: a),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.name, style: airportText(15.5, w: FontWeight.w500)),
                const SizedBox(height: 1),
                Text(
                  airlineTerminalText(airport, a),
                  style: airportText(13, c: airportMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The black Confirm button of the airport screen.
class AirportConfirmButton extends StatelessWidget {
  const AirportConfirmButton({
    super.key,
    required this.onPressed,
    this.label,
    this.busy = false,
  });
  final VoidCallback onPressed;
  final String? label;

  /// Fable item 5: the choice is on its way (the next screen opens over
  /// this one): a small spinner instead of the label, no second tap.
  final bool busy;

  @override
  Widget build(BuildContext context) => ButtonMinHeight(
    width: double.infinity,
    height: 52,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: RiderLook.ink,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
      ),
      onPressed: busy ? () {} : onPressed,
      child: busy
          ? const SizedBox(
              key: ValueKey('airport-confirm-busy'),
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white,
              ),
            )
          : Text(
              label ?? context.l10n.airportConfirm,
              style: airportText(16, w: FontWeight.w600, c: Colors.white),
            ),
    ),
  );
}

/// The pop-up on the same screen for an airline at several terminals:
/// "Choose your terminal", radio rows (blue selected), Confirm, Cancel.
Future<AirportPoint?> showAirlineTerminalPopup(
  BuildContext context,
  AirportPickup airport,
  AirportAirline airline,
) {
  final points = [for (final id in airline.pointIds) ?airport.point(id)];
  return showDialog<AirportPoint>(
    context: context,
    barrierColor: const Color(0x73141820),
    builder: (context) {
      var sel = 0;
      return StatefulBuilder(
        builder: (context, setState) => Dialog(
          key: const ValueKey('airport-terminal-popup'),
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(airline.name, style: airportText(18, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  context.l10n.airportChooseTerminal,
                  style: airportText(13, c: airportMuted),
                ),
                const SizedBox(height: 14),
                for (final (i, p) in points.indexed)
                  GestureDetector(
                    key: ValueKey('airport-popup-${p.pointId}'),
                    onTap: () => setState(() => sel = i),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 13,
                      ),
                      decoration: BoxDecoration(
                        color: i == sel ? RiderTripLook.chosen : RiderLook.card,
                        borderRadius: BorderRadius.circular(17),
                      ),
                      // Over the row, so choosing moves nothing.
                      foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(17),
                        border: i == sel
                            ? Border.all(color: RiderLook.blue, width: 2)
                            : null,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.label,
                              style: airportText(
                                15,
                                w: i == sel ? FontWeight.w500 : FontWeight.w400,
                              ),
                            ),
                          ),
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: i == sel
                                    ? RiderLook.blue
                                    : const Color(0xFFA9B2C0),
                                width: i == sel ? 6 : 2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                AirportConfirmButton(
                  key: const ValueKey('airport-popup-confirm'),
                  onPressed: () => Navigator.of(context).pop(points[sel]),
                ),
                Center(
                  child: TextButton(
                    key: const ValueKey('airport-popup-cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      context.l10n.airportCancel,
                      style: airportText(
                        14,
                        w: FontWeight.w500,
                        c: airportMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
