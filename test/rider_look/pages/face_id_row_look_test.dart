import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/features/home/presentation/side_menu.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/account_security_repository.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../../auth/biometric_sign_in_v0_18_189_test.dart' show World;
import 'page_look.dart';

/// The Face ID / fingerprint switch the app promises ("You can turn it on
/// later in Settings"): one row in the menu and in Account, on the live app
/// too, where there is no Security page.
late World _world;
late ProfileController _profile;
late AccountSecurityController _security;

Future<void> _live() async {
  DemoFeatures.debugOverride = false;
  _world = World();
  BiometricSignIn.instance = _world.bio;
  addTearDown(() {
    DemoFeatures.debugOverride = null;
    BiometricSignIn.instance = null;
  });
  FlutterSecureStorage.setMockInitialValues({});
  final profile = AppScope.instance.profile;
  await profile.update(profile.profile.copyWith(name: 'Ada Berg'));
  _profile = ProfileController(store: ProfileRepository(storageKey: 'look'));
  await _profile.update(RiderProfileData.defaults().copyWith(name: 'Ada Berg'));
  _security = AccountSecurityController(
    built: false,
    repository: AccountSecurityRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.test,
          apiBaseUrl: 'https://api.test.movera.invalid',
        ),
        client: InProcessMockClient(),
      ),
    ),
  );
  await _security.load();
}

Widget _account() =>
    AccountHomePage(controller: _profile, securityController: _security);

void main() {
  final menu = LookPage(
    'menu_face_id',
    () => const RiderMenuPage(),
    before: _live,
    sky: RiderSky.menuPage,
    height: 1270,
  );
  final account = LookPage(
    'account_face_id',
    _account,
    before: _live,
    sky: const RiderSky.white(59),
    height: 940,
  );
  final row = find.text('Sign in with Face ID', skipOffstage: false);
  final toggle = find.byKey(
    const ValueKey('settings-biometric-switch'),
    skipOffstage: false,
  );
  bool on(WidgetTester tester) => tester.widget<Switch>(toggle).value;

  for (final page in [menu, account]) {
    testWidgets('${page.name}: one row, on and off', (tester) async {
      await pumpLook(tester, page, height: page.height);
      expect(row, findsOneWidget);
      // The test app is the demo: its menu still has the Security page.
      if (page == account) expect(find.text('Security'), findsNothing);
      expect(on(tester), isFalse);
      await tester.tap(toggle);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(on(tester), isTrue);
      expect(await _world.bio.isOn(), isTrue);
      expect(_world.calls, contains(BiometricSignIn.enrollPath));
      await tester.tap(toggle);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(on(tester), isFalse);
      expect(await _world.bio.isOn(), isFalse);
      expect(_world.calls, contains(BiometricSignIn.revokePath));
    });

    testWidgets('${page.name}: a phone without biometrics has no row', (
      tester,
    ) async {
      await pumpLook(
        tester,
        LookPage(
          page.name,
          page.build,
          before: () async {
            await _live();
            _world.device.has = null;
          },
        ),
        height: page.height,
      );
      expect(row, findsNothing);
      expect(toggle, findsNothing);
    });

    testWidgets('${page.name}: heard as one switch', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpLook(tester, page, height: page.height);
      expect(
        tester.getSemantics(row),
        isSemantics(label: 'Sign in with Face ID', hasToggledState: true),
      );
      handle.dispose();
    });
  }

  lookTests([menu, account]);
}
