import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/features/home/presentation/widgets/lens_tab_bar.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';

import '../ride_selection/real_fonts.dart';

/// LENS-BAR pictures at 402x874 (3x), real Inter: Home selected, Account
/// selected, pressed on Home, and a mid-move frame (Home -> Account).
/// Opt-in with LENS_SHOTS (output folder); skipped otherwise, so CI never
/// writes files.
final String? _dir = Platform.environment['LENS_SHOTS'];

const _labels = ['Home', 'Payment', 'Activity', 'Account'];
const _icons = [
  (AppAssets.navHomeOutline, AppAssets.navHomeFilled),
  (AppAssets.navCardOutline, AppAssets.navCardFilled),
  (AppAssets.navActivityClock, AppAssets.navActivityClockFilled),
  (AppAssets.navAccountOutline, AppAssets.navAccountFilled),
];

class _Screen extends StatefulWidget {
  const _Screen({required this.start});
  final int start;
  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  late int selected = widget.start;
  @override
  Widget build(BuildContext context) => MoveraScreenUtilInit(
    builder: (_, __) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Inter_regular'),
      home: Scaffold(
        backgroundColor: const Color(0xFFEFF0F2),
        body: Stack(
          children: [
            Positioned(
              left: 30,
              right: 30,
              bottom: 34 + 8,
              height: 63,
              child: LensTabBar(
                barWidth: 295,
                selectedIndex: selected,
                entries: [
                  for (var i = 0; i < 4; i++)
                    LiquidGlassNavEntry(
                      iconAsset: _icons[i].$1,
                      selectedIconAsset: _icons[i].$2,
                      selectedIconInColor: true,
                      label: _labels[i],
                      onTap: () => setState(() => selected = i),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _shot(WidgetTester t, GlobalKey key, String name) async {
  final render =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await render.toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<GlobalKey> _pump(WidgetTester t, int start) async {
  t.view.physicalSize = const Size(402, 874);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final key = GlobalKey();
  await t.pumpWidget(
    RepaintBoundary(
      key: key,
      child: _Screen(start: start),
    ),
  );
  // Let the SVGs load.
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump(const Duration(milliseconds: 50));
  }
  return key;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (_dir != null) await loadRealFonts();
  });

  testWidgets('home selected', skip: _dir == null, (t) async {
    final key = await _pump(t, 0);
    await _shot(t, key, 'lens_home_selected_402x874');
  });

  testWidgets('account selected', skip: _dir == null, (t) async {
    final key = await _pump(t, 3);
    await _shot(t, key, 'lens_account_selected_402x874');
  });

  testWidgets('pressed on home, and mid-move to account', skip: _dir == null, (
    t,
  ) async {
    final key = await _pump(t, 0);
    final g = await t.startGesture(t.getCenter(find.text('Home')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    await _shot(t, key, 'lens_home_pressed_402x874');
    await g.up();
    await t.pump();
    // Tap Account and catch the glide about 150 ms in.
    await t.pumpAndSettle();
    await t.tap(find.text('Account'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 50));
    await _shot(t, key, 'lens_mid_move_150ms_402x874');
    await t.pump(const Duration(milliseconds: 100));
    await _shot(t, key, 'lens_mid_move_250ms_402x874');
    await t.pumpAndSettle();
  });
}
