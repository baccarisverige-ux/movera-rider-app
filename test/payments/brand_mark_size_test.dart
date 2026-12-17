import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/payments/presentation/brand_marks/brand_mark.dart';

/// Fable D-3b logos fix: every official mark shows at the SAME visible width
/// in its 30×30 tile (SPEC "all logos 30x30 tiles, same size"); a file that
/// carries its own clear space (Google Pay) is scaled, never changed.
void main() {
  testWidgets(
    'Apple Pay and Google Pay marks: same visible width, tile 30×30',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BrandMarkTile('apple_pay'),
                BrandMarkTile('google_pay'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      double visible(String brand) =>
          tester.getSize(find.byKey(ValueKey('brand-mark-$brand'))).width *
          (brandMarkVisibleShare[brand] ?? 1);
      expect(
        visible('apple_pay'),
        moreOrLessEquals(BrandMarkTile.size, epsilon: 0.5),
      );
      expect(
        visible('google_pay'),
        moreOrLessEquals(visible('apple_pay'), epsilon: 0.5),
      );
      for (final tile in tester.widgetList(find.byType(BrandMarkTile))) {
        expect(tester.getSize(find.byWidget(tile)), const Size(30, 30));
      }
    },
  );
}
