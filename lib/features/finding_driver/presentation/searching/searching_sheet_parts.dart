import 'package:flutter/material.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

/// Owner 2026-11-30 (approved sheet-v12.png, contract v0.18.192
/// `contract.json#searchingSheet.sheet`): the search progress line.
/// Owner 2026-12-21 (pickup-card-font-approved.png): Movera blue.
const searchGreen = Color(0xFF2F4FE0);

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
      backgroundColor: const Color(0xFFEEF1F4),
      color: searchGreen,
    ),
  );
}

/// "Lägg till pengar för snabbare upphämtning · price" (owner text + pencil icon 2026-12-03; contract.json#searchingSheet.raise): one small
/// row, closed by default; a tap opens the zone's steps as chips and a black
/// "Höj" that raises by the picked step (POST raise-price as before).
class RaiseBidRow extends StatefulWidget {
  const RaiseBidRow({
    super.key,
    required this.priceText,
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

  final String priceText;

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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E6E6)),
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
                Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF1F3F5),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.border_color_rounded, size: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: l10n.searchRaiseBid,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(
                          // C5 (row L-ADD-MONEY-KR-WRAP): the amount and its
                          // "kr" never part (non-breaking spaces).
                          text:
                              '  ·  ${widget.priceText.replaceAll(' ', '\u00A0')}',
                          style: const TextStyle(
                            color: Color(0xFF666666),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                    style: moveraFont(
                      fontSize: 14,
                      color: const Color(0xFF111111),
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 280),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Color(0xFF999999),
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
                    child: Row(
                      children: [
                        for (final step in steps) ...[
                          Expanded(
                            child: _Chip(
                              key: ValueKey('raise-bid-step-$step'),
                              label: widget.stepLabel(step),
                              picked: _picked == step,
                              enabled: !widget.busy && _allowed(step),
                              onTap: () => setState(() => _picked = step),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: SizedBox(
                            height: 36,
                            child: FilledButton(
                              key: const ValueKey('raise-bid-confirm'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF111111),
                                disabledBackgroundColor: const Color(
                                  0xFFBDBDBD,
                                ),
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
                              // Owner 2026-12-03: a long word (fr
                              // "Augmenter") is written smaller to fit.
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    l10n.searchRaiseButton,
                                    maxLines: 1,
                                    style: moveraFont(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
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

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: enabled ? 1 : 0.4,
    child: InkWell(
      onTap: enabled ? onTap : null,
      customBorder: const StadiumBorder(),
      child: Container(
        height: 36,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          shape: StadiumBorder(
            side: BorderSide(
              color: picked ? const Color(0xFF111111) : const Color(0xFFDDDDDD),
              width: picked ? 2 : 1.5,
            ),
          ),
        ),
        child: Text(
          label,
          style: moveraFont(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF111111),
          ),
        ),
      ),
    ),
  );
}

/// The address card (contract.json#searchingSheet.addressCard): category
/// label + small "+ Stopp" chip, "Möt vid pickup", "Betala i bilen ·
/// price", round ••• (the ride menu, which holds Cancel).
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
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E6E6)),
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
                      style: moveraFont(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF111111),
                      ),
                    ),
                    if (onAddStop != null) ...[
                      Semantics(
                        button: true,
                        label: l10n.addStop,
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
                Text(
                  meetAt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: moveraFont(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: const Color(0xFF111111),
                  ),
                ),
                Text(
                  payLine,
                  style: moveraFont(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF2F4FE0),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: true,
            label: l10n.searchMoreMenu,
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
                child: const Icon(Icons.more_horiz_rounded, size: 22),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Owner 2026-12-22 (job 2, "Let's go with A"): the one soft grey of the
/// "+ Stop" and ••• buttons.
const Color searchButtonGrey = Color(0xFFF1F2F4);

/// The "+ Stop" button, design A: soft grey, no line, 26 pt high, fully
/// round, a drawn 9 pt plus, medium weight.
class _AddStopChip extends StatelessWidget {
  const _AddStopChip();

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 26),
    padding: const EdgeInsets.only(left: 9, right: 11),
    decoration: const ShapeDecoration(
      color: searchButtonGrey,
      shape: StadiumBorder(),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CustomPaint(size: Size.square(9), painter: _PlusPainter()),
        const SizedBox(width: 5),
        Text(
          context.l10n.searchAddStopChip,
          style: moveraFont(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF111111),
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
      ..color = const Color(0xFF111111)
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
    builder: (context) => SafeArea(
      child: Padding(
        key: const ValueKey('pay-in-car-info'),
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.payInCarInfoTitle,
              style: moveraFont(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.payInCarInfoBody,
              style: moveraFont(
                fontSize: 14,
                color: const Color(0xFF444444),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF111111),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.payInCarInfoOk),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
