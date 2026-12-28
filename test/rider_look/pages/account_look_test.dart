import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/features/auth/presentation/sign_out_flow.dart';
import 'package:movera_rider/features/profile/application/account_security_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/account_security_repository.dart';
import 'package:movera_rider/features/profile/data/profile_repository.dart';
import 'package:movera_rider/features/profile/domain/profile.dart';
import 'package:movera_rider/features/profile/presentation/account_home.dart';
import 'package:movera_rider/features/profile/presentation/account_widgets.dart';
import 'package:movera_rider/features/profile/presentation/language_picker.dart';
import 'package:movera_rider/features/profile/presentation/personal_info.dart';
import 'package:movera_rider/features/profile/presentation/privacy.dart';

import 'package:movera_rider/shared/rider_look/rider_look.dart';

import 'page_look.dart';

late ProfileController _profile;
late AccountSecurityController _security;

/// A made-up rider; the page reads it as it reads the server's answer.
Future<void> _rider() async {
  _profile = ProfileController(store: ProfileRepository(storageKey: 'look'));
  await _profile.update(
    RiderProfileData.defaults().copyWith(name: 'Ada Berg', gender: 'Woman'),
  );
  final client = InProcessMockClient();
  client.accountSecurity
    ..['phone'] = '+46700000000'
    ..['email'] = 'rider@example.test'
    ..['phoneVerifiedAt'] = '2026-01-01T12:00:00.000Z'
    ..['emailVerifiedAt'] = '2026-01-01T12:00:00.000Z';
  _security = AccountSecurityController(
    repository: AccountSecurityRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.test,
          apiBaseUrl: 'https://api.test.movera.invalid',
        ),
        client: client,
      ),
    ),
  );
  await _security.load();
}

Widget _account() =>
    AccountHomePage(controller: _profile, securityController: _security);

LookPage _sheet(String name, void Function(BuildContext) open) => LookPage(
  name,
  _account,
  before: _rider,
  overlay: true,
  after: (tester) async {
    open(tester.element(find.byType(ListView)));
    await tester.pump();
  },
);

void main() => lookTests([
  LookPage('account', _account, before: _rider, sky: const RiderSky.white(59)),
  LookPage(
    'personal_info',
    () => PersonalInfoPage(controller: _profile, securityController: _security),
    before: _rider,
    sky: LookPage.fixed,
  ),
  LookPage(
    'privacy',
    () => PrivacyPage(controller: _profile),
    before: _rider,
    sky: LookPage.fixed,
  ),
  LookPage(
    'terms',
    () => const AccountLegalPage(kind: 'terms'),
    sky: LookPage.fixed,
  ),
  LookPage(
    'privacy_notice',
    () => const AccountLegalPage(kind: 'privacy'),
    sky: LookPage.fixed,
  ),
  _sheet('language', (context) => pickAppLanguage(context, profile: _profile)),
  _sheet('sign_out', confirmAndSignOut),
]);
