import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// P3 (owner W4b; contract v0.18.228 debtWallet.texts.quoteLine): under a
/// ride's price on Choose your ride, the unpaid card rides this ride takes
/// when it is paid by card, Apple Pay or Google Pay (Quote.cardDebt; the
/// controller gives it only for those methods). Never in the price.
class CardDebtQuoteLine extends StatelessWidget {
  const CardDebtQuoteLine({
    super.key,
    required this.rideId,
    required this.debt,
  });

  final String rideId;
  final Money debt;

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('select-ride-card-debt-$rideId'),
    padding: const EdgeInsets.only(top: 4),
    // Wave 2 picture d-7: the info icon, then the contract's quoteLine
    // (owner Q3=A: contract words, not the picture's).
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1, right: 6),
          child: Icon(
            Icons.info_outline_rounded,
            key: ValueKey('card-debt-quote-line-info'),
            size: 15,
            color: Color(0xFF5C656C),
          ),
        ),
        Expanded(
          child: Text(
            context.l10n.cardDebtQuoteLine(formatMoney(debt)),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            // The same look as the walletDebt line above it.
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF5C656C),
            ),
          ),
        ),
      ],
    ),
  );
}
