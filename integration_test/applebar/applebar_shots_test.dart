import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_sheet_scroll.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';
import 'package:movera_rider/shared/widgets/responsive_size.dart';

/// APPLEBAR simulator proof (Fable): Home on the iOS 26 simulator with the
/// real UITabBar. At each state it prints "APPLEBAR_SHOT name" and waits,
/// so the workflow (.github/workflows/applebar-sim-shots.yml) takes a
/// screenshot with simctl; it also prints the bar's numbers vs today's bar.
/// Not part of the unit suite; run only by that workflow.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<void> wait(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 50));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  void numbers(WidgetTester t, String state) {
    final media = MediaQuery.of(t.element(find.byType(Home)));
    final size = media.size;
    final inset = media.padding.bottom;
    // Today's bar (home_tab_bar.dart): slot left/right 30w, bottom at
    // barGap(inset), 62h tall, drawn at 84% from its bottom centre.
    final slotW = size.width - 2 * 30 * ResSize.w;
    final oldW = slotW * 0.84;
    final oldH = 62 * ResSize.h * 0.84;
    final oldGap = HomeSheetScroll.barGap(inset);
    final oldSide = (size.width - oldW) / 2;
    final frame = find.byKey(const ValueKey('native-glass-frame'));
    String fmt(double v) => v.toStringAsFixed(2);
    var line =
        'APPLEBAR_NUMBERS $state screen ${fmt(size.width)}x${fmt(size.height)} '
        'safeBottom ${fmt(inset)} | old bottomGap ${fmt(oldGap)} '
        'height ${fmt(oldH)} sides ${fmt(oldSide)}';
    if (frame.evaluate().isNotEmpty) {
      final box = t.getRect(frame);
      const m = NativeGlassTabBar.margin;
      final bar = Rect.fromLTRB(
        box.left + m,
        box.top + m,
        box.right - m,
        box.bottom,
      );
      line +=
          ' | new bottomGap ${fmt(size.height - bar.bottom)} '
          'height ${fmt(bar.height)} left ${fmt(bar.left)} '
          'right ${fmt(size.width - bar.right)} '
          'reported ${HomeSheetScroll.reportedBarHeight.value}';
    } else {
      line += ' | native bar NOT shown (fallback: today\'s bar)';
    }
    // ignore: avoid_print
    print(line);
  }

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 1500);
    numbers(t, name);
    // ignore: avoid_print
    print('APPLEBAR_SHOT $name');
    await wait(t, 4000); // the workflow takes the screenshot now
  }

  void nativeTap(int index) {
    const codec = StandardMethodCodec();
    for (var id = 0; id < 50; id++) {
      ServicesBinding.instance.channelBuffers.push(
        'movera/glass_tab_bar_$id',
        codec.encodeMethodCall(MethodCall('tap', index)),
        (_) {},
      );
    }
  }

  testWidgets('APPLEBAR simulator shots', (t) async {
    await NativeGlassTabBar.warmUp();
    // ignore: avoid_print
    print('APPLEBAR_SUPPORTED ${NativeGlassTabBar.supported}');
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, __) =>
            MaterialApp(navigatorKey: moveraNavigatorKey, home: const Home()),
      ),
    );
    await wait(t, 6000);
    final toggle = find.bySemanticsLabel('Toggle home panel').first;
    await shot(t, 'home-down');
    await t.tap(toggle);
    await shot(t, 'home-middle');
    await t.tap(toggle);
    await shot(t, 'home-full');
    await t.tap(toggle);
    await wait(t, 1500);
    final tabs = {'payment': 1, 'account': 3};
    for (final e in tabs.entries) {
      if (find.byType(NativeGlassTabBar).evaluate().isNotEmpty) {
        nativeTap(e.value);
      } else {
        await t.tap(find.text(e.key == 'payment' ? 'Payment' : 'Account').last);
      }
      await shot(t, e.key);
    }
    // ignore: avoid_print
    print('APPLEBAR_DONE ${jsonEncode({'ok': true})}');
  });
}
