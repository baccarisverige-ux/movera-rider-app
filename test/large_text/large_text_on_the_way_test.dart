import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_on_way_card.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';

/// M1 (row L-RIDER-LARGE-TEXT, the on-the-way screens): at 320 wide, in
/// Swedish, French and English, at text 1.6, 2.0 and 3.12, every text of
/// the driver-arrived sheet ("I'm on my way") and of the on-the-way card
/// (the names under Call and Chat, the car line) is whole.
const _driver = MatchedDriver(
  id: 'd1',
  firstName: 'Ali',
  rating: 4.9,
  tripCount: 120,
  vehicleMake: 'Volvo',
  vehicleModel: 'XC60',
  vehicleColor: 'Black',
  plate: 'ABC 123',
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required String language,
  required double text,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(320, 1400);
  addTearDown(tester.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await tester.pumpWidget(
    MaterialApp(
      theme: moveraTheme(),
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(text)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: child,
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

final _screens = <String, Widget Function()>{
  'arrived sheet': () => const DriverArrivedSheet(driver: _driver, pin: '4821'),
  'on-the-way card': () =>
      DriverOnWayCard(driver: _driver, onOpenProfile: () {}, onCall: () {}),
};

/// The faults of every screen and language at [text].
Future<List<String>> _faults(WidgetTester tester, double text) async {
  final faults = <String>[];
  for (final MapEntry(key: name, value: build) in _screens.entries) {
    for (final language in const ['sv', 'fr', 'en']) {
      final errors = await collectFlutterErrors(() async {
        await _pump(tester, build(), language: language, text: text);
        for (final f in faultsIn(tester, find.byType(Scaffold))) {
          faults.add('$name $language: $f');
        }
      });
      for (final e in errors) {
        faults.add('$name $language: ${e.split('\n').first}');
      }
    }
  }
  return faults;
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('on the way at 320, text $text: every text whole', (
      tester,
    ) async {
      final faults = await _faults(tester, text);
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
