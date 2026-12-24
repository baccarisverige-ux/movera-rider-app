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
  const border = BorderSide(color: Color(0xFFE1E6EE));
  TextStyle hint() =>
      GoogleFonts.roboto(fontSize: 17, color: const Color(0xFF8A909B));
  final iPhone = defaultTargetPlatform == TargetPlatform.iOS;
  return GestureDetector(
    key: standInComplete,
    onTap: () => onComplete(true),
    child: Container(
      // iPhone (job 15): three rows of 40 with their lines (Stripe's own
      // snapshot, 124) and the line kept for an error text under them.
      height: iPhone ? 124 : cardInputHeight(defaultTargetPlatform),
      margin: EdgeInsets.only(bottom: iPhone ? cardInputErrorLine : 0),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFFDDE1E8), width: 2),
        borderRadius: BorderRadius.circular(13),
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
          if (iPhone)
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: const BoxDecoration(border: Border(top: border)),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Sweden',
                        style: hint().copyWith(color: const Color(0xFF1B1C20)),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Color(0xFF8A909B),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
