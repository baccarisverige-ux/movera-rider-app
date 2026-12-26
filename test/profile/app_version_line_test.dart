// Owner 2026-12-26 (version-small-1.png, "Yes, yes, yes, yes, yes. Fix"): the
// version stands only in the menu, not on the Account screen any more (it did
// since 2026-11-11, contract v0.18.66 §87).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/account_security_repository.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('en');
  });

  testWidgets('the Account screen shows no version', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const env = AppEnv(
      flavor: AppFlavor.test,
      apiBaseUrl: 'https://api.test.movera.invalid',
    );
    final security = AccountSecurityController(
      repository: AccountSecurityRepository(
        api: ApiClient(env: env, client: InProcessMockClient()),
      ),
    );
    await security.load();
    await tester.pumpWidget(
      MaterialApp(
        home: AccountHomePage(
          controller: ProfileController(
            store: ProfileRepository(storageKey: 'test_profile'),
          ),
          securityController: security,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Delete account'), 200);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.textContaining('Version'), findsNothing);
    expect(find.textContaining('dev'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('account-app-version')),
      findsNothing,
    );
  });

  test(
    'the test APK passes the real run number to the version line (not the fixed 100000/100001 build number)',
    () {
      final yml = File(
        '.github/workflows/android-test-apk.yml',
      ).readAsStringSync();
      expect(
        yml,
        contains(r'app_version="${app_version%%+*}+${GITHUB_RUN_NUMBER}"'),
      );
      expect(yml, contains(r'MOVERA_APP_VERSION="$app_version"'));
    },
  );
}
