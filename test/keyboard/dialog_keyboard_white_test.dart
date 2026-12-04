import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/presentation/add_tip.dart';

// Owner 2026-12-04 (Fable D): behind the keyboard of the tip dialog the
// glass keyboard must sample white, not the dialog's dark barrier.
class _CustomAllowed extends RideCompleteController {
  @override
  Future<TipRules> tipRules({String? rideId}) async =>
      const TipRules(customAmount: true, customMax: Money(20000, 'SEK'));
}

const _underlay = ValueKey('keyboard-white-underlay');

Future<void> _open(WidgetTester tester, double inset) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = FakeViewPadding(bottom: inset);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MoveraScreenUtilInit(
      builder: (_, _) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RideCompletedAddTip(controller: _CustomAllowed()),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('tip-custom')));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('keyboard up: a white box covers exactly the bottom 300 pt', (
    tester,
  ) async {
    await _open(tester, 300);
    final box = find.byKey(_underlay);
    expect(box, findsOneWidget);
    expect(tester.getRect(box), const Rect.fromLTRB(0, 544, 390, 844));
    expect(tester.widget<ColoredBox>(box).color, Colors.white);
    final dialog = tester.getRect(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(Material),
          )
          .first,
    );
    // ignore: avoid_print
    print('tip dialog rect (keyboard 300): $dialog');
    expect(dialog.bottom, lessThanOrEqualTo(544));
    expect(dialog.center.dx, 195);
  });

  testWidgets('no keyboard: the white box has no height', (tester) async {
    await _open(tester, 0);
    final box = find.byKey(_underlay);
    expect(box, findsOneWidget);
    expect(tester.getSize(box).height, 0);
  });
}
