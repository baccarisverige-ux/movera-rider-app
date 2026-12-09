// PROMOTIONS a4 (P2/P3): the voucher code field. New widget, not mounted on
// Choose a ride yet (b6). Setting OFF hides it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/promotions/presentation/voucher_code_field.dart';
import 'package:movera_rider/l10n/l10n.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('setting OFF: no field', (tester) async {
    await tester.pumpWidget(
      _app(VoucherCodeField(enabled: false, onApply: (_) {}, onRemove: () {})),
    );
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('typing a code and Apply sends it trimmed, upper case', (
    tester,
  ) async {
    String? applied;
    await tester.pumpWidget(
      _app(
        VoucherCodeField(
          enabled: true,
          onApply: (code) => applied = code,
          onRemove: () {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '  spring10 ');
    await tester.tap(find.text('Apply'));
    expect(applied, 'SPRING10');
  });

  testWidgets('an empty code is not sent', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _app(
        VoucherCodeField(
          enabled: true,
          onApply: (_) => calls++,
          onRemove: () {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Apply'));
    expect(calls, 0);
  });

  testWidgets('an applied code shows Remove, which removes it', (
    tester,
  ) async {
    var removed = false;
    await tester.pumpWidget(
      _app(
        VoucherCodeField(
          enabled: true,
          appliedCode: 'SPRING10',
          onApply: (_) {},
          onRemove: () => removed = true,
        ),
      ),
    );
    expect(find.text('SPRING10'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    expect(removed, isTrue);
  });
}
