import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/add_card/card_input_slot.dart';

/// Payment screens D-3 (Fable Q4): Stripe's card form is a native view that
/// does not draw in widget tests. This stand-in takes the same frame (Stripe's
/// own default height per platform) and the picture's placeholders; a tap on
/// it says "complete", as Stripe's field would.
const standInComplete = ValueKey('stand-in-card-complete');

Widget standInCardInput(BuildContext context, ValueChanged<bool> onComplete) {
  const border = BorderSide(color: Color(0xFFD1D1D6));
  TextStyle hint() =>
      GoogleFonts.roboto(fontSize: 17, color: const Color(0xFF8E8E93));
  return GestureDetector(
    key: standInComplete,
    onTap: () => onComplete(true),
    child: Container(
      height: cardInputHeight(defaultTargetPlatform),
      decoration: BoxDecoration(
        border: Border.fromBorderSide(border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Expanded(
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: const BoxDecoration(border: Border(bottom: border)),
              child: Text('Card number', style: hint()),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: const BoxDecoration(
                      border: Border(right: border),
                    ),
                    child: Text('MM / YY', style: hint()),
                  ),
                ),
                Expanded(
                  child: Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text('CVC', style: hint()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
