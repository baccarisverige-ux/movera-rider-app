import 'package:flutter/material.dart';
import 'package:movera_rider/features/payments/presentation/payment_opening_ring.dart';

import 'ride_details_style.dart';

/// c4: one 48 px receipt row, grey label on the left, value on the right,
/// a "›" when the row opens something. A hairline above it.
class RideDetailsRow extends StatelessWidget {
  const RideDetailsRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
    this.leading,
    this.opening = false,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  /// An icon before the label (the kept "Move pickup" row).
  final Widget? leading;

  /// What the row opens is on its way: a small ring in the place of "›".
  final bool opening;

  /// The room the label has beside the value: a third of the row, as the
  /// value takes two (the arrow first taken off).
  double _labelRoom(double width) =>
      (width - (onTap != null ? 28 : 0) - (leading != null ? 28 : 0)) / 3;

  /// Row L-DETAILS-LABEL-BREAKS: true when a word of the label is wider
  /// than its room beside the value (large text, a narrow phone): it would
  /// break inside the word, so the label takes its own line.
  bool _labelOnItsOwnLine(BuildContext context, double width) {
    if (value.isEmpty) return false;
    final room = _labelRoom(width);
    final style = DefaultTextStyle.of(
      context,
    ).style.merge(RideDetailsStyle.labelText());
    final scaler = MediaQuery.textScalerOf(context);
    for (final word in label.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final wide = painter.width > room;
      painter.dispose();
      if (wide) return true;
    }
    return false;
  }

  Widget _arrow() => opening
      ? const PaymentOpeningRing(
          key: ValueKey('ride-details-row-opening'),
          size: 20,
        )
      : const Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: RideDetailsStyle.ink,
        );

  @override
  Widget build(BuildContext context) {
    final row = LayoutBuilder(
      builder: (context, constraints) =>
          _labelOnItsOwnLine(context, constraints.maxWidth)
          ? _stacked()
          : _sideBySide(),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RideDetailsStyle.hairline)),
      ),
      child: onTap == null
          ? row
          : InkWell(
              onTap: onTap,
              // Owner: no tap circles, the real look.
              splashFactory: NoSplash.splashFactory,
              highlightColor: Colors.transparent,
              child: row,
            ),
    );
  }

  Widget _sideBySide() => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: RideDetailsStyle.rowHeight),
    child: Row(
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 10)],
        Expanded(
          child: Text(
            label,
            style: value.isEmpty
                ? RideDetailsStyle.value()
                : RideDetailsStyle.labelText(),
          ),
        ),
        if (value.isNotEmpty)
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: RideDetailsStyle.value(),
            ),
          ),
        if (onTap != null) ...[const SizedBox(width: 8), _arrow()],
      ],
    ),
  );

  /// The label on its own line, the value (and the arrow) under it on the
  /// right.
  Widget _stacked() => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: RideDetailsStyle.rowHeight),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(child: Text(label, style: RideDetailsStyle.labelText())),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RideDetailsStyle.value(),
                ),
              ),
              if (onTap != null) ...[const SizedBox(width: 8), _arrow()],
            ],
          ),
        ],
      ),
    ),
  );
}
