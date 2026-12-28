import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/home.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plan job 10 (B13, second point): the app asks for the promotion when
/// Home is built and never again, also not when the rider comes back.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('back from the background asks for the promotion again', (
    t,
  ) async {
    final log = <String>[];
    final print = debugPrint;
    debugPrint = (m, {wrapWidth}) => log.add(m ?? '');
    addTearDown(() => debugPrint = print);
    int asked() => log.where((l) => l.contains('/promotions/active')).length;
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(builder: (_, _) => MaterialApp(home: Home())),
    );
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    final atStart = asked();
    for (final s in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump(const Duration(minutes: 10));
    for (final s in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    for (var i = 0; i < 30; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    final after = asked();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    debugPrint = print;
    expect(atStart, 1, reason: 'set-up: asked once at start');
    expect(after, greaterThan(1), reason: 'asked again on coming back');
  });
}
