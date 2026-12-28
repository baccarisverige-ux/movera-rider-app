import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/features/active_ride/application/long_ride_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// "Your ride is taking longer than expected" (picture Da10) and "End the
/// ride here?" (picture Db5) in one sheet. It only shows [controller] and
/// says what was tapped; it never closes itself.
class LongRideSheet extends StatefulWidget {
  const LongRideSheet({
    super.key,
    required this.controller,
    required this.onChoice,
  });

  final LongRideController controller;
  final ValueChanged<LongRideChoice> onChoice;

  @override
  State<LongRideSheet> createState() => _LongRideSheetState();
}

class _LongRideSheetState extends State<LongRideSheet> {
  static const _ink = RiderLook.ink;
  static const _grey = RiderPlain.words;
  static const _soft = RiderLook.card;
  static const _red = Color(0xFFD93A2F);

  bool _ending = false;

  void _show({required bool ending}) {
    widget.controller.clearTrouble();
    setState(() => _ending = ending);
  }

  @override
  Widget build(BuildContext context) => RiderSheetGround(
    child: MoveraSheet(
      color: Colors.transparent,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final question = widget.controller.question;
          if (question == null) return const SizedBox.shrink();
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.86,
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                6,
                16,
                20 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _ending ? _end(question) : _ask(question),
              ),
            ),
          );
        },
      ),
    ),
  );

  List<Widget> _ask(TripLongRide question) {
    final l10n = context.l10n;
    final max = formatMoneyFull(question.maxPrice);
    final title = question.byDistance && !question.byTime
        ? l10n.longRideTitleKm
        : l10n.longRideTitle;
    final subtitle = switch ((question.byTime, question.byDistance)) {
      (true, true) => l10n.longRideSubtitleBoth,
      (true, false) => l10n.longRideSubtitle,
      (false, true) => l10n.longRideSubtitleKm,
      (false, false) => null,
    };
    return [
      ExcludeSemantics(
        child: Center(
          // The scene, in the room of the picture before it.
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SvgPicture.asset(
              RiderPlainDrawing.longRide.asset,
              width: 230,
              height: 230 * 262 / 690,
              fit: BoxFit.cover,
            ),
          ),
        ),
      ),
      const SizedBox(height: 6),
      _title(title),
      if (subtitle != null) ...[const SizedBox(height: 2), _text(subtitle)],
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: RiderLook.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // The new price has more room, so it stays on one line on a
            // narrow phone too.
            Flexible(
              flex: 2,
              child: _price(
                l10n.longRideNow,
                formatMoneyFull(question.agreedPrice),
                old: true,
              ),
            ),
            const SizedBox(width: 16),
            const ExcludeSemantics(
              child: Icon(Icons.arrow_right_alt, size: 18, color: _grey),
            ),
            const SizedBox(width: 16),
            Flexible(
              flex: 3,
              child: _price(l10n.longRideNewPrice, l10n.longRideUpTo(max)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _button(
        key: 'long-ride-accept',
        label: l10n.longRideAccept(max),
        color: _ink,
        ink: Colors.white,
        tall: true,
        busy: LongRideChoice.accept,
        onTap: () => widget.onChoice(LongRideChoice.accept),
      ),
      const SizedBox(height: 8),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _button(
                key: 'long-ride-continue',
                label: l10n.longRideContinue,
                color: _soft,
                ink: _ink,
                busy: LongRideChoice.goOn,
                onTap: () => widget.onChoice(LongRideChoice.goOn),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _button(
                key: 'long-ride-end',
                label: l10n.longRideEnd,
                color: _soft,
                ink: _red,
                onTap: () => _show(ending: true),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _trouble() ??
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const _InfoMark(size: 16),
              const SizedBox(width: 6),
              Flexible(child: _small(l10n.longRideInfo, 12)),
            ],
          ),
    ];
  }

  List<Widget> _end(TripLongRide question) {
    final l10n = context.l10n;
    return [
      const SizedBox(height: 6),
      _title(l10n.longRideEndTitle),
      const SizedBox(height: 6),
      _text(l10n.longRideEndText),
      const SizedBox(height: 16),
      _button(
        key: 'long-ride-end-confirm',
        label: l10n.longRideEnd,
        color: _red,
        ink: Colors.white,
        tall: true,
        busy: LongRideChoice.end,
        onTap: () => widget.onChoice(LongRideChoice.end),
      ),
      const SizedBox(height: 8),
      _button(
        key: 'long-ride-back',
        label: l10n.longRideGoBack,
        color: _soft,
        ink: _ink,
        onTap: () => _show(ending: false),
      ),
      const SizedBox(height: 12),
      if (_trouble() case final trouble?) ...[
        trouble,
        const SizedBox(height: 8),
      ],
      Row(
        children: [
          const _InfoMark(size: 14),
          const SizedBox(width: 6),
          Expanded(
            child: _small(
              l10n.longRideEndContinueText(
                formatMoneyFull(question.agreedPrice),
              ),
              11,
            ),
          ),
          const SizedBox(width: 6),
          _button(
            key: 'long-ride-end-continue',
            label: l10n.longRideEndContinue,
            color: const Color(0xFF1A8F3C),
            ink: Colors.white,
            chip: true,
            busy: LongRideChoice.goOn,
            onTap: () => widget.onChoice(LongRideChoice.goOn),
          ),
        ],
      ),
    ];
  }

  Widget _title(String text) => Semantics(
    header: true,
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 16.5,
        height: 22 / 16.5,
        fontWeight: FontWeight.w600,
        color: _ink,
      ),
    ),
  );

  Widget _text(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 12.5, height: 1.44, color: _grey),
  );

  Widget _small(String text, double size) => Text(
    text,
    style: TextStyle(fontSize: size, height: 1.4, color: _grey),
  );

  Widget _price(String label, String amount, {bool old = false}) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(fontSize: 11, color: _grey)),
      const SizedBox(height: 2),
      Text(
        amount,
        textAlign: TextAlign.center,
        style: old
            ? const TextStyle(
                fontSize: 15,
                color: _grey,
                decoration: TextDecoration.lineThrough,
              )
            : const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
      ),
    ],
  );

  /// The last tap did not work: why, where the rider looks for it.
  Widget? _trouble() {
    final trouble = widget.controller.trouble;
    if (trouble == null) return null;
    return Semantics(
      liveRegion: true,
      child: Text(
        trouble == LongRideTrouble.offline
            ? context.l10n.errOffline
            : context.l10n.routeCouldNotReach,
        key: const ValueKey('long-ride-trouble'),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: _red),
      ),
    );
  }

  Widget _button({
    required String key,
    required String label,
    required Color color,
    required Color ink,
    required VoidCallback onTap,
    bool tall = false,
    bool chip = false,
    LongRideChoice? busy,
  }) {
    final sent = widget.controller.busy;
    final mine = sent != null && sent == busy;
    final radius = BorderRadius.circular(40);
    final button = Opacity(
      opacity: sent == null || mine ? 1 : 0.5,
      child: Material(
        color: color,
        borderRadius: radius,
        child: InkWell(
          key: ValueKey(key),
          borderRadius: radius,
          onTap: sent == null ? onTap : null,
          child: Container(
            constraints: BoxConstraints(
              minHeight: chip
                  ? 28
                  : tall
                  ? 44
                  : 40,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: chip ? 12 : 10,
              vertical: chip ? 4 : 8,
            ),
            alignment: chip ? null : Alignment.center,
            child: mine
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ink,
                    ),
                  )
                : Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: chip
                          ? 12
                          : tall
                          ? 15
                          : 14,
                      fontWeight: tall || chip
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: ink,
                    ),
                  ),
          ),
        ),
      ),
    );
    return Semantics(button: true, enabled: sent == null, child: button);
  }
}

/// The yellow "!" of the picture.
class _InfoMark extends StatelessWidget {
  const _InfoMark({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => RiderSmallDrawing(
    RiderPlainDrawing.warning.asset,
    size: size + 5,
    room: size,
  );
}
