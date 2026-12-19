import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_selection/presentation/card_debt_quote_line.dart';

/// Wave 2 picture d-7: one line under the method row, info icon first, the
/// contract's quoteLine words (owner Q3=A), at 320 / 375 / 430 px, scale 1.3.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets('d-7 line at $width px, text scale 1.3', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: CardDebtQuoteLine(
                rideId: 'economy',
                debt: Money(17900, 'SEK'),
              ),
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('card-debt-quote-line-info')),
        findsOneWidget,
      );
      expect(
        find.textContaining('It is charged together with this ride.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
