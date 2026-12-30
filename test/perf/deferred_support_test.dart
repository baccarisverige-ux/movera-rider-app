import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/shared/widgets/deferred_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A3-4 (27 Dec 2026): the support pages, with the AI's part of the chat, are
/// loaded the first time they open, through lib/app/deferred_screens.dart,
/// in the same way as Wallet, Ride history and Chat (LT-4).
///
/// Train C (2026-12-30, Phase 69 count): these cases open the pages through
/// their loader and check what is shown. The rule that no file outside
/// lib/features/support/presentation/ imports a support page directly, and
/// that only lib/app/deferred_screens.dart defers one, is checked in
/// test/architecture/guard_test.dart ('layer imports respect boundaries ...').
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadDeferredScreens();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // By name: the page classes are reached only through deferred imports.
  Finder screenNamed(String name) => find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == name,
    skipOffstage: false,
  );

  Future<void> open(WidgetTester tester, Widget Function() screen) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const ValueKey('open'),
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => screen())),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pump();
    // The page is opened by the loader, never built straight away.
    expect(find.byType(DeferredScreen, skipOffstage: false), findsOneWidget);
    final loading = find.byKey(
      const ValueKey('deferred-screen-loading'),
      skipOffstage: false,
    );
    for (var i = 0; i < 20 && loading.evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(loading, findsNothing);
    expect(tester.takeException(), isNull);
    // The page shown is the one the loader built.
    expect(find.byType(DeferredScreen, skipOffstage: false), findsOneWidget);
  }

  test('every support page is opened by the loader', () {
    for (final screen in <Widget>[
      supportHomeScreen(),
      supportMessagesScreen(),
      helpArticleScreen(title: 't', body: 'b'),
    ]) {
      expect(screen, isA<DeferredScreen>());
    }
  });

  testWidgets('Support opens through its loader', (tester) async {
    await open(tester, supportHomeScreen);
    expect(screenNamed('SupportHome'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a help article opens through its loader', (tester) async {
    await open(
      tester,
      () => helpArticleScreen(title: 'Lost item', body: 'Write to us.'),
    );
    expect(screenNamed('HelpArticle'), findsOneWidget);
    expect(find.text('Write to us.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
