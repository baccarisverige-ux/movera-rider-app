import 'package:flutter/material.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

/// Job C9: a quiet grey block that keeps a part's room while it is not
/// known yet (no words).
class PaymentQuietBlock extends StatelessWidget {
  const PaymentQuietBlock({
    super.key,
    required this.height,
    this.width = double.infinity,
    this.radius = 12,
  });

  final double height;
  final double width;
  final double radius;

  static const color = RiderLook.card;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: RiderCardGround.maybeOf(context) ?? color,
        borderRadius: BorderRadius.circular(radius),
      ),
      foregroundDecoration: RiderCardGround.lineOf(context, radius),
    ),
  );
}

/// Job C9: the Payments tab at its very first opening, until the parts that
/// set its layout are known: "Paying as", Movera balance and the methods
/// as quiet blocks in their places.
class PaymentQuietLayout extends StatelessWidget {
  const PaymentQuietLayout({super.key, this.business = true});

  /// The "Paying as" card is shown (the Business profile is on).
  final bool business;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('payments-quiet-layout'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (business) ...[
        const PaymentQuietBlock(height: 54),
        const SizedBox(height: 21),
      ],
      const PaymentQuietBlock(height: 20, width: 140, radius: 6),
      const SizedBox(height: 14),
      const PaymentQuietBlock(height: 36),
      const SizedBox(height: 35),
      const PaymentQuietBlock(height: 22, width: 170, radius: 6),
      const SizedBox(height: 16),
      for (var i = 0; i < 3; i++) ...[
        const PaymentQuietBlock(height: 48),
        const SizedBox(height: 16),
      ],
    ],
  );
}
