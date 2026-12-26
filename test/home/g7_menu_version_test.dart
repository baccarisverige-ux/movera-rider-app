// BQ-V46 (G7, REMINDERS 42). Owner 2026-11-11 (set 2, "App version + build
// number inside both apps": "Yes, both apps (Rec.)",
// Rules decisions/session-2026-11-06.md:961): the app shows its real
// version and build number. The side menu showed its own hard-coded
// "Movera Rider v1.0.0"; now it reads the build (MOVERA_APP_VERSION, the
// same source as the Account "Version x (build)" line):
// "Movera Rider 1.4.0 (583)". Since 2026-12-26 (version-small-1.png) only
// the number, very small, and nowhere else in the app.
// Fail-before: the menu said "Movera Rider v1.0.0" whatever was installed.
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/constants/app_version.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/profile/presentation/app_version_line.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => L10n.use('en'));

  test('the short version reads "1.4.0 (583)", "1.4.0", "dev"', () {
    expect(AppVersionLine.short('1.4.0+583'), '1.4.0 (583)');
    expect(AppVersionLine.short('1.4.0'), '1.4.0');
    expect(AppVersionLine.short('dev'), 'dev');
  });

  testWidgets('the last line of the menu, under Sign out, in the middle: only '
      'the number, very small and light grey', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => const MaterialApp(home: RiderMenuPage()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final line = find.byKey(const ValueKey<String>('menu-app-version'));
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -2000),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final text = tester.widget<Text>(line);
    // A test build has no version of its own.
    expect(text.data, AppVersionLine.short(appVersion));
    expect(find.textContaining('Movera Rider'), findsNothing);
    expect(text.style!.fontSize, 9);
    expect(text.style!.color, const Color(0xFFA9AEB8));
    final box = tester.getRect(line);
    expect(box.center.dx, closeTo(201, .5));
    // version-small-1.png: 36 under the middle of Sign out.
    final out = tester.getRect(find.text('Sign out'));
    expect(box.center.dy - out.center.dy, closeTo(36, 1.5));
    expect(box.bottom, lessThan(874));
  });
}
