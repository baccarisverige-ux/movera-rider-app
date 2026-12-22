import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/real_fonts.dart';

/// Plan job 19, F2 step 1: the blocked screen on a normal phone, for the
/// owner to see (made-up e-mail and phone).
void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets('picture: the blocked screen, English', (tester) async {
    const words = {'sv': 'x', 'en': 'x', 'fr': 'x'};
    const document = {'title': words, 'text': words};
    SharedPreferences.setMockInitialValues({
      PrefsLegalStore.textsKey('SE'): jsonEncode({
        'country': 'SE',
        'version': 1,
        'terms': document,
        'privacy': document,
        'company': {
          'supportEmail': 'help@example.com',
          'supportPhone': '+46 10 000 00 00',
        },
      }),
    });
    await tester.runAsync(() => AppScope.instance.legal.load());
    RiderModeration.current.value = RiderModeration.fromJson(const {
      'level': 'banned',
      'reason': 'Repeated cancellations',
    });
    addTearDown(() => RiderModeration.current.value = RiderModeration.none);
    tester.view.physicalSize = const Size(786, 1704);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final shot = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: shot,
        child: MoveraScreenUtilInit(
          builder: (_, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (_, child) => ModerationGate(child: child!),
            home: const Scaffold(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('help@example.com'), findsOneWidget);
    await expectLater(
      find.byKey(shot),
      matchesGoldenFile('goldens/job19_blocked_screen_en.png'),
    );
  });
}
