import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/data/safety_data_sources.dart';
import 'package:movera_rider/features/safety/data/safety_repository.dart';
import 'package:movera_rider/features/safety/data/safety_store.dart';
import 'package:movera_rider/features/safety/presentation/safety_hub.dart';
import 'package:movera_rider/features/safety/presentation/trip_share_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Audit fix (owner "Yes, fix now"): after the rider comes back from a Safety
/// page, the hub reloads in the background; the rows must take taps at once,
/// not only after the reload ends (up to ~2 min on a slow network).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    SafetyStore.resetShared();
    SafetyRepository.resetShared();
    SafetyController.resetShared();
    ServerFeatures.clear();
  });
  tearDown(ServerFeatures.clear);

  const staging = AppEnv(
    flavor: AppFlavor.staging,
    apiBaseUrl: 'https://api.example.test',
  );

  http.Response ok(http.Request r) => http.Response(
    jsonEncode(
      r.url.path == '/api/v1/rider/profile'
          ? {
              'riderId': 'rdr_1',
              'firstName': 'Anna',
              'status': 'active',
              'version': 1,
              'outstanding': null,
              'safety': {'pinAlways': false},
            }
          : {'items': <Object>[], 'updatedAt': null},
    ),
    200,
    headers: {'content-type': 'application/json'},
  );

  testWidgets('back from Nödkontakter while reload is pending: '
      '"Dela resestatus" still opens', (t) async {
    t.view.physicalSize = const Size(393, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    L10n.use('sv');
    addTearDown(() => L10n.use('en'));

    var hang = false;
    final never = Completer<http.Response>();
    final ctl = SafetyController(
      session: SafetyStore(
        local: PreferencesSafetyLocalDataSource(memoryOnly: true),
        api: ApiClient(
          client: MockClient((r) async => hang ? never.future : ok(r)),
          env: staging,
        ),
      ),
    );
    await ctl.load();
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('sv'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SafetyHub(controller: ctl),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.text(L10n.current.safetyContactsTitle));
    await t.pumpAndSettle();
    hang = true;
    Navigator.of(t.element(find.byType(Scaffold).last)).pop();
    // Let the back animation finish; the reload stays pending.
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(ModalRoute.of(t.element(find.byType(SafetyHub)))!.isCurrent, isTrue);

    await t.tap(find.text(L10n.current.safetyShareTitle).first);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TripSharePage), findsOneWidget);

    // Let the hung reload time out so no timer is left behind.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 5));
  });
}
