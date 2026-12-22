import 'package:flutter/material.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// The small quiet ring in the place of a Payment row's arrow while its page
/// is on its way: as large as the arrow ([size]), so nothing moves.
class PaymentOpeningRing extends StatelessWidget {
  const PaymentOpeningRing({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: CircularProgressIndicator(
        strokeWidth: 1.8,
        color: const Color(0xFF8A8F94),
        semanticsLabel: context.l10n.loaderTitle,
      ),
    ),
  );
}
