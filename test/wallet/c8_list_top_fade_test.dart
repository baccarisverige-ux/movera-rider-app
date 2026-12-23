import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Job C8 (session A 19:22): on Wallet & Payments, a list scrolled under
/// the two tabs showed the cut half of a line right under them. While a
/// list is scrolled, its top 16 pt (32 at 2.0) fade into the white, so a cut
/// letter is hidden cleanly; at the top of the list nothing covers it.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final fade = find.byKey(const ValueKey('wallet-list-top-fade'));

  for (final tab in [0, 1]) {
    testWidgets('tab $tab: the fade shows only while the list is scrolled', (
      t,
    ) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(
                c,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: WalletAndPaymentsScreen(initialTab: tab),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(fade, findsNothing);
      await t.dragFrom(const Offset(195, 600), const Offset(0, -80));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(fade, findsOne);
      // Right under the tabs, over the list's top edge, never on a tab.
      final tabs = t.getRect(find.byKey(const ValueKey('wallet-tab-track')));
      final rect = t.getRect(fade);
      expect(rect.top, greaterThanOrEqualTo(tabs.bottom));
      expect(rect.height, 32); // 16 pt at 1.0, x 2 at text 2.0.
      await t.dragFrom(const Offset(195, 400), const Offset(0, 600));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(fade, findsNothing);
    });
  }
}
