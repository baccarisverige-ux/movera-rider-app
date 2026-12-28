import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/finding_driver/presentation/late_cancel_question.dart';

/// The short late-cancel question closes only itself, as "Cancel ride?" does
/// (cancel_sheet_closes_only_itself_test.dart).
void main() {
  testWidgets('a driver found under another page closes only the question', (
    tester,
  ) async {
    final matched = ValueNotifier<bool>(false);
    addTearDown(matched.dispose);
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => answer = await showLateCancelQuestion(
                  context,
                  note: 'the note',
                  commit: () async => true,
                  driverMatched: matched,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('the note'), findsOneWidget);

    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('page on top')),
      ),
    );
    await tester.pumpAndSettle();

    matched.value = true;
    await tester.pumpAndSettle();
    expect(find.text('page on top'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(answer, isFalse);

    nav.pop();
    await tester.pumpAndSettle();
    expect(find.text('the note'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });
}
