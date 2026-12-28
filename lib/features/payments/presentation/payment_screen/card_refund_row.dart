import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_page.dart';

/// Job 13 (owner 2026-12-22, picture job-13-approved-row.png): a refund that
/// goes back to the card, one plain row in "Movera balance": a card with an
/// arrow back, "3,00 kr refunded to your card." and grey "It can take 5–10
/// days." Information only: no tap, no arrow, no choice (Fable C1).
class CardRefundRow extends StatelessWidget {
  const CardRefundRow({
    super.key,
    required this.amount,
    this.loweredDebt = false,
    this.methodName,
    this.givenBack = false,
  });

  /// What went back to the card, with its currency's decimals.
  final Money amount;

  /// The rest of the refund lowered what was owed for the ride: one more
  /// grey line says so.
  final bool loweredDebt;

  /// Contract v0.18.258 (refundDestinationCardRow.method): Apple Pay or
  /// Google Pay names itself; null keeps "your card".
  final String? methodName;

  /// Contract v0.18.293 (refundDestinationCardRow.givenBack): Movera gave
  /// the money back another way. Its own words: no card, no wallet name, no
  /// days.
  final bool givenBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MergeSemantics(
      child: RiderFreeRow(
        minHeight: 54,
        leading: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: RiderLook.cardLine),
          ),
          child: givenBack
              ? const Icon(Icons.undo_rounded, size: 18, color: RiderLook.ink)
              : const CustomPaint(painter: _CardBackPainter()),
        ),
        children: [
          Text(
            givenBack
                ? l10n.cardRefundRowGivenBack(formatMoneyFull(amount))
                : methodName == null
                ? l10n.cardRefundRowTitle(formatMoneyFull(amount))
                : l10n.cardRefundRowTitleMethod(
                    formatMoneyFull(amount),
                    methodName!,
                  ),
            style: RiderRow.titleStyle.copyWith(fontSize: 43 / 3),
          ),
          const SizedBox(height: 2),
          Text(
            givenBack
                ? l10n.cardRefundRowGivenBackHelp
                : l10n.cardRefundRowDays,
            style: RiderRow.subtitleStyle,
          ),
          if (loweredDebt && !givenBack) ...[
            const SizedBox(height: 2),
            Text(l10n.cardRefundRowRest, style: RiderRow.subtitleStyle),
          ],
        ],
      ),
    );
  }
}

/// A card with an arrow back, drawn on a 24 × 24 grid.
class _CardBackPainter extends CustomPainter {
  const _CardBackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const side = 20.0;
    canvas
      ..translate((size.width - side) / 2, (size.height - side) / 2)
      ..scale(side / 24);
    final line = Paint()
      ..color = RiderLook.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const corner = Radius.circular(2);
    final path = Path()
      ..moveTo(21, 11)
      ..lineTo(21, 7.5)
      ..arcToPoint(const Offset(19, 5.5), radius: corner, clockwise: false)
      ..lineTo(5, 5.5)
      ..arcToPoint(const Offset(3, 7.5), radius: corner, clockwise: false)
      ..lineTo(3, 16.5)
      ..arcToPoint(const Offset(5, 18.5), radius: corner, clockwise: false)
      ..lineTo(10, 18.5)
      ..moveTo(3, 9.7)
      ..lineTo(21, 9.7)
      ..moveTo(21, 17)
      ..lineTo(14, 17)
      ..moveTo(16.6, 14.2)
      ..lineTo(13.8, 17)
      ..lineTo(16.6, 19.8);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(_CardBackPainter old) => false;
}
