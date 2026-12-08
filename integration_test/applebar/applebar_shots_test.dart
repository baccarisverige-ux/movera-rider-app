import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

import 'applebar_base_shots_test.dart';

/// APPLEBAR simulator proof on this branch: the generic shots
/// (applebar_base_shots_test.dart) plus, at each state, the one bar top
/// (NativeGlassTabBar.barTop, from Swift's measure) and the content end.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('APPLEBAR simulator shots', (t) async {
    await NativeGlassTabBar.warmUp();
    // ignore: avoid_print
    print('APPLEBAR_SUPPORTED ${NativeGlassTabBar.supported}');
    await applebarShots(
      t,
      shot: (name) async {
        await applebarWait(t, 1500);
        final media = MediaQuery.of(t.element(find.byType(Home)));
        final inset = media.padding.bottom;
        String f(double v) => v.toStringAsFixed(2);
        final sheet = find.byKey(const ValueKey('home-sheet-surface'));
        // ignore: avoid_print
        print(
          'APPLEBAR_NUMBERS $name screen ${f(media.size.width)}x'
          '${f(media.size.height)} safeBottom ${f(inset)} | barTop '
          '${NativeGlassTabBar.barTop.value == null ? 'today\'s bar' : 'measured'} '
          '${f(HomeSheetScroll.barTopFromBottom(inset))} from the bottom | '
          'content end ${f(HomeSheetScroll.contentEndFromBottom(inset))}'
          '${sheet.evaluate().isEmpty ? '' : ' | sheet top ${f(t.getRect(sheet.first).top)}'}',
        );
        // ignore: avoid_print
        print('APPLEBAR_SHOT $name');
        await applebarMark(
          name,
          state: () => sheet.evaluate().isEmpty
              ? 'no sheet'
              : 'sheet top ${f(t.getRect(sheet.first).top)}',
        );
        await applebarWait(t, 1000);
      },
    );
    // ignore: avoid_print
    print('APPLEBAR_DONE');
  });
}
