// Matrix run (2026-12-15): after a row was chosen on Plan your ride the
// chips row came back without "For me" for one frame: the new pill waited
// for the same feature answer again.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/guest_booking/presentation/for_me_pill.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a pill built again shows "For me" on its first frame', (
    tester,
  ) async {
    final on = Future.value(true);
    Widget app(Key key) => MaterialApp(
      home: Scaffold(
        body: ForMePill(key: key, on: on, style: const TextStyle()),
      ),
    );
    await tester.pumpWidget(app(const ValueKey(1)));
    await tester.pump();
    expect(find.text('For me'), findsOneWidget);
    // The chips row again (a new pill, the same answer): no blank frame.
    await tester.pumpWidget(app(const ValueKey(2)));
    expect(find.text('For me'), findsOneWidget);
  });
}
