import 'package:flutter/material.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_methods_body.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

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
  });

  /// What went back to the card, with its currency's decimals.
  final Money amount;

  /// The rest of the refund lowered what was owed for the ride: one more
  /// grey line says so.
  final bool loweredDebt;

  /// Contract v0.18.258 (refundDestinationCardRow.method): Apple Pay or
  /// Google Pay names itself; null keeps "your card".
  final String? methodName;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFE3E5E8)),
                ),
                child: const CustomPaint(painter: _CardBackPainter()),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      methodName == null
                          ? l10n.cardRefundRowTitle(formatMoneyFull(amount))
                          : l10n.cardRefundRowTitleMethod(
                              formatMoneyFull(amount),
                              methodName!,
                            ),
                      style: paymentText(13.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.cardRefundRowDays,
                      style: paymentText(12, color: const Color(0xFF6E6E73)),
                    ),
                    if (loweredDebt) ...[
                      const SizedBox(height: 2),
                      Text(
                        l10n.cardRefundRowRest,
                        style: paymentText(12, color: const Color(0xFF6E6E73)),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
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
      ..color = const Color(0xFF111111)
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
