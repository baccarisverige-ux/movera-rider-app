import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Owner 2026-11-30 (approved sheet-v12.png, contract v0.18.192
/// `contract.json#searchingSheet.sheet`): the search progress line.
/// Rider look (owner 2026-12-24): the light blue on a light grey track.
const searchGreen = RiderLook.blue;

/// The search screen's text style (owner 2026-12-23, decision 298): no wide
/// letters. A text without its own spacing took .1 to .5 from the Material
/// theme; here every text names its own, a hair tight.
TextStyle searchText({
  required double size,
  FontWeight weight = FontWeight.w400,
  double? spacing,
  Color? color,
  double? height,
}) => moveraFont(
  fontSize: size,
  fontWeight: weight,
  letterSpacing: spacing ?? moveraTightSpacing(size, weight) ?? -.1,
  color: color,
  height: height,
);

/// Takes the theme's wide letters from every text below that names no
/// spacing itself (the banner, the offer card, a game).
class SearchTextScope extends StatelessWidget {
  const SearchTextScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    style: const TextStyle(letterSpacing: 0),
    child: child,
  );
}

class SearchProgressLine extends StatelessWidget {
  const SearchProgressLine({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    key: const ValueKey('search-progress-line'),
    borderRadius: BorderRadius.circular(99),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 4,
      backgroundColor: RiderLook.track,
      color: searchGreen,
    ),
  );
}

/// "Add money for faster pickup" (owner text + pencil icon 2026-12-03, box
/// 2026-12-22 add-money-box-en.png; contract.json#searchingSheet.raise): one
/// white box under the address card, closed by default; a tap opens the
/// zone's steps as chips and a black "Raise". The price stands in
/// Ride details, not here (decision 295).
class RaiseBidRow extends StatefulWidget {
  const RaiseBidRow({
    super.key,
    required this.steps,
    required this.stepLabel,
    required this.onRaise,
    this.maxIncrease,
    this.busy = false,
    this.initiallyOpen = false,
    this.onOpened,
  });

  /// The rider opened the row: the host makes room, given where the open
  /// row will end on the screen ([RaiseBidRowState.openEnd]).
  final ValueChanged<double>? onOpened;

  /// Whole units of the trip currency (default +20/+40/+60).
  final List<int> steps;
  final String Function(int step) stepLabel;
  final ValueChanged<int> onRaise;

  /// The largest raise the server allows now (null = no known limit).
  final double? maxIncrease;
  final bool busy;
  final bool initiallyOpen;

  /// The steps the row shows.
  static Iterable<int> shownSteps(List<int> steps) => steps.take(3);

  static bool allowed(int step, double? maxIncrease) =>
      maxIncrease == null || step <= maxIncrease + 0.001;

  /// Job 15 (B10): at least one shown step fits under the limit. When none
  /// fits, every button would be grey: the screen shows no row.
  static bool usable(List<int> steps, double? maxIncrease) =>
      shownSteps(steps).any((step) => allowed(step, maxIncrease));

  @override
  State<RaiseBidRow> createState() => RaiseBidRowState();
}

class RaiseBidRowState extends State<RaiseBidRow> {
  late bool _open = widget.initiallyOpen;
  int? _picked;
  final GlobalKey _headKey = GlobalKey();
  final GlobalKey _stepsKey = GlobalKey();

  /// Where the open row ends on the screen (grown out or not); null while
  /// it is closed.
  double? get openEnd {
    final head = _headKey.currentContext?.findRenderObject();
    final steps = _stepsKey.currentContext?.findRenderObject();
    if (!_open || head is! RenderBox || steps is! RenderBox) return null;
    if (!head.hasSize || !steps.hasSize) return null;
    // From the head down: the steps themselves still move while the row
    // grows. Then the row's own padding and line.
    final under = head.localToGlobal(Offset(0, head.size.height)).dy;
    return under + steps.size.height + 9;
  }

  /// Opens the row (Ride details, "Add money"); open already: room is made
  /// for it again.
  void open() {
    _open = false;
    _toggle();
  }

  void _toggle() {
    setState(() => _open = !_open);
    if (!_open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (openEnd case final end?) widget.onOpened?.call(end);
    });
  }

  bool _allowed(int step) => RaiseBidRow.allowed(step, widget.maxIncrease);

  /// The end of the closed row (also while it is open), with its padding and
  /// line, measured in [parent]; null before the first layout.
  double? closedEndIn(RenderBox parent) {
    final head = _headKey.currentContext?.findRenderObject();
    if (head is! RenderBox || !head.hasSize || !parent.hasSize) return null;
    return head
            .localToGlobal(Offset(0, head.size.height), ancestor: parent)
            .dy +
        9;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final steps = RaiseBidRow.shownSteps(widget.steps).toList();
    return AnimatedContainer(
      key: const ValueKey('raise-bid-row'),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RiderLook.cardFrame),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: const ValueKey('raise-bid-toggle'),
            borderRadius: BorderRadius.circular(12),
            onTap: _toggle,
            child: Row(
              key: _headKey,
              children: [
                const SizedBox.square(
                  dimension: 28,
                  child: Icon(Icons.border_color_rounded, size: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _WholeWords(
                    l10n.searchRaiseBid,
                    style: searchText(
                      size: 14,
                      weight: FontWeight.w600,
                      color: RiderLook.ink,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 280),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: RiderLook.muted,
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    key: _stepsKey,
                    padding: const EdgeInsets.only(top: 10),
                    child: _buttons([
                      for (final step in steps)
                        _Chip(
                          key: ValueKey('raise-bid-step-$step'),
                          label: widget.stepLabel(step),
                          picked: _picked == step,
                          enabled: !widget.busy && _allowed(step),
                          onTap: () => setState(() => _picked = step),
                        ),
                    ], _raiseButton(l10n)),
                  ),
          ),
        ],
      ),
    );
  }

  /// The steps and "Raise" on one line; two by two, or under each other,
  /// where an amount would not stand whole (a small phone, large text).
  Widget _buttons(List<_Chip> chips, Widget raise) => LayoutBuilder(
    builder: (context, box) {
      const gap = 8.0;
      final widest = [
        for (final chip in chips) _Chip.widthOf(context, chip.label),
      ].fold(0.0, math.max);
      final all = [...chips, raise];
      final inRow = [all.length, 2, 1].firstWhere(
        (n) => (box.maxWidth - gap * (n - 1)) / n >= widest,
        orElse: () => 1,
      );
      return Column(
        children: [
          for (var i = 0; i < all.length; i += inRow) ...[
            if (i > 0) const SizedBox(height: gap),
            Row(
              children: [
                for (var j = i; j < i + inRow && j < all.length; j++) ...[
                  if (j > i) const SizedBox(width: gap),
                  Expanded(child: all[j]),
                ],
              ],
            ),
          ],
        ],
      );
    },
  );

  Widget _raiseButton(AppLocalizations l10n) => SizedBox(
    height: _Chip.heightOf(context),
    child: FilledButton(
      key: const ValueKey('raise-bid-confirm'),
      style: FilledButton.styleFrom(
        backgroundColor: RiderLook.ink,
        disabledBackgroundColor: const Color(0xFFBDBDBD),
        shape: const StadiumBorder(),
        padding: EdgeInsets.zero,
      ),
      onPressed: _picked == null || widget.busy
          ? null
          : () {
              final step = _picked!;
              setState(() {
                _open = false;
                _picked = null;
              });
              widget.onRaise(step);
            },
      // Owner 2026-12-03: a long word (fr "Augmenter") is written smaller
      // to fit.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            l10n.searchRaiseButton,
            maxLines: 1,
            style: searchText(
              size: 13,
              weight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.label,
    required this.picked,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool picked;
  final bool enabled;
  final VoidCallback onTap;

  static TextStyle _style() =>
      searchText(size: 13, weight: FontWeight.w600, color: RiderLook.ink);

  /// 36, taller with large text.
  static double heightOf(BuildContext context) =>
      math.max(36, MediaQuery.textScalerOf(context).scale(13) * 1.25 + 12);

  /// The width [label] needs to stand whole, with the line around it.
  static double widthOf(BuildContext context, String label) =>
      _lineWidth(context, label, _style()) + 6;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: enabled ? 1 : 0.4,
    child: InkWell(
      onTap: enabled ? onTap : null,
      customBorder: const StadiumBorder(),
      child: Container(
        height: heightOf(context),
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: Colors.white,
          shape: StadiumBorder(
            side: BorderSide(
              color: picked ? RiderLook.blue : RiderLook.cardLine,
              width: picked ? 2 : 1.5,
            ),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, maxLines: 1, style: _style()),
        ),
      ),
    ),
  );
}

double _lineWidth(BuildContext context, String text, TextStyle style) {
  final line = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = line.width.ceilToDouble();
  line.dispose();
  return width;
}

/// A text that wraps between its words, never inside one: where the longest
/// word is wider than the line (large text on a small phone) it is written
/// just small enough.
class _WholeWords extends StatelessWidget {
  const _WholeWords(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final longest = [
        for (final word in text.split(' ')) _lineWidth(context, word, style),
      ].fold(0.0, math.max);
      final fits = longest <= box.maxWidth;
      return Text(
        text,
        style: fits
            ? style
            : style.copyWith(
                fontSize: style.fontSize! * box.maxWidth / (longest + 1),
              ),
      );
    },
  );
}

/// The address card (contract.json#searchingSheet.addressCard): category
/// label + small "+ Stopp" chip, "Möt vid pickup", "Betalning: Betala i
/// bilen" (no price, decision 295), round ••• (the ride menu, which holds Cancel).
class SearchAddressCard extends StatelessWidget {
  const SearchAddressCard({
    super.key,
    required this.category,
    required this.meetAt,
    required this.payLine,
    required this.onAddStop,
    required this.onMenu,
  });

  final String category;
  final String meetAt;
  final String payLine;
  final VoidCallback? onAddStop;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      key: const ValueKey('search-address-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(RiderLook.chosenRadius),
        border: Border.all(color: RiderLook.cardFrame),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      category,
                      style: searchText(
                        size: 13,
                        weight: FontWeight.w500,
                        color: RiderLook.sheetSubtitle,
                      ),
                    ),
                    if (onAddStop != null) ...[
                      Semantics(
                        button: true,
                        label: l10n.addStop,
                        onTap: onAddStop,
                        excludeSemantics: true,
                        child: InkWell(
                          key: const ValueKey('search-add-stop-chip'),
                          onTap: onAddStop,
                          customBorder: const StadiumBorder(),
                          child: const _AddStopChip(),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                // L-SEARCH-LARGE-CUTS: the whole meeting place, between its
                // words, at every text size (no "…" after two lines).
                _WholeWords(
                  meetAt,
                  style: searchText(
                    size: 16,
                    weight: FontWeight.w700,
                    spacing: -.45,
                    color: RiderLook.ink,
                  ),
                ),
                Text(
                  payLine,
                  style: searchText(
                    size: 13,
                    weight: FontWeight.w500,
                    color: RiderLook.sheetSubtitle,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: true,
            label: l10n.searchMoreMenu,
            // The way to Cancel: a screen reader can press it too.
            onTap: onMenu,
            excludeSemantics: true,
            child: InkWell(
              key: const ValueKey('search-more-menu'),
              onTap: onMenu,
              customBorder: const CircleBorder(),
              child: Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: searchButtonGrey,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.more_horiz_rounded,
                  size: 22,
                  color: RiderLook.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The soft grey of the ••• button.
const Color searchButtonGrey = RiderLook.card;

/// The "+ Stop" button, design A in the rider look: light grey, no line, 26 pt high, fully
/// round, a drawn 9 pt plus, medium weight.
class _AddStopChip extends StatelessWidget {
  const _AddStopChip();

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 26),
    padding: const EdgeInsets.only(left: 9, right: 11),
    decoration: const ShapeDecoration(
      color: RiderLook.softButton,
      shape: StadiumBorder(),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CustomPaint(size: Size.square(9), painter: _PlusPainter()),
        const SizedBox(width: 5),
        Text(
          context.l10n.searchAddStopChip,
          style: searchText(
            size: 12.8,
            weight: FontWeight.w600,
            color: RiderLook.blueTextOnGrey,
          ),
        ),
      ],
    ),
  );
}

class _PlusPainter extends CustomPainter {
  const _PlusPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = RiderLook.blueTextOnGrey
      ..strokeWidth = size.width * 0.15
      ..strokeCap = StrokeCap.round;
    final (mid, a, b) = (size.width / 2, size.width * .1, size.width * .9);
    canvas
      ..drawLine(Offset(mid, a), Offset(mid, b), paint)
      ..drawLine(Offset(a, mid), Offset(b, mid), paint);
  }

  @override
  bool shouldRepaint(_PlusPainter old) => false;
}

/// "Så funkar det" on the Betala i bilen card.
Future<void> showPayInCarInfo(BuildContext context) {
  final l10n = context.l10n;
  return MoveraSheet.show<void>(
    context: context,
    builder: (context) => DecoratedBox(
      decoration: riderSheetGround(radius: MoveraTokens.radiusSheet),
      child: SafeArea(
        child: Padding(
          key: const ValueKey('pay-in-car-info'),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.payInCarInfoTitle,
                style: searchText(
                  size: 20,
                  weight: FontWeight.w700,
                  color: RiderLook.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.payInCarInfoBody,
                style: searchText(
                  size: 14,
                  color: RiderLook.sheetSubtitle,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              ButtonMinHeight(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: RiderLook.ink,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    l10n.payInCarInfoOk,
                    style: searchText(size: 14, weight: FontWeight.w500),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
