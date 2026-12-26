import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/seed_rider_config_repository.dart';
import 'package:movera_rider/features/profile/application/app_language_controller.dart';
import 'package:movera_rider/features/profile/application/profile_controller.dart';
import 'package:movera_rider/features/profile/data/app_language_store.dart';
import 'package:movera_rider/features/profile/data/synced_profile_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The rider's account says Swedish, the phone is French and nothing was
/// picked on this phone. Shows which language the app has after sign-in and
/// after it is closed and opened again.
const _env = AppEnv(
  flavor: AppFlavor.production,
  apiBaseUrl: 'https://api.example.test',
);

class _Phone {
  final saved = <String>[];

  late final _api = ApiClient(
    env: _env,
    client: MockClient((request) async {
      if (request.method == 'PATCH') saved.add(request.body);
      return http.Response(
        jsonEncode({
          'riderId': 'rdr_1',
          'firstName': 'Test',
          'status': 'active',
          'version': 4,
          'language': 'sv',
          'consents': <String, bool>{},
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );

  late ProfileController profile;

  /// A new start of the app on the same phone: new objects, the same store.
  /// The two steps of lib/app/bootstrap.dart, `profile.hydrate` and
  /// `language.load`, in that order.
  Future<AppLanguageController> open({bool signedIn = true}) async {
    final language = AppLanguageController(deviceLanguage: () => 'fr');
    profile = ProfileController(store: SyncedProfileRepository(api: _api));
    if (signedIn) await profile.hydrateLocalThenServer();
    await language.load(config: SeedRiderConfigRepository());
    // Joins the read the start began; nothing is left on its way.
    if (signedIn) await profile.hydrate();
    return language;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('after sign-in the app speaks the language of the account', () async {
    final phone = _Phone();
    final language = await phone.open(signedIn: false);
    expect(language.code, 'fr', reason: 'before sign-in: the phone');
    await phone.profile.hydrateWithLanguage(language);
    expect(language.code, 'sv');
    expect(await const PrefsAppLanguageStore().read(), isNull);
    expect(phone.saved, isEmpty);
  });

  test(
    'after a restart the app still speaks the language of the account',
    () async {
      final phone = _Phone();
      final first = await phone.open(signedIn: false);
      await phone.profile.hydrateWithLanguage(first);
      expect(first.code, 'sv');

      final again = await phone.open();
      expect(
        phone.profile.profile.language,
        'sv',
        reason: 'the profile was read',
      );
      expect(phone.saved, isEmpty, reason: 'the account still says sv');
      expect(again.code, 'sv');
    },
  );

  test(
    'control: a language picked on this phone stays after a restart',
    () async {
      final phone = _Phone();
      final first = await phone.open(signedIn: false);
      await first.choose('en');
      expect((await phone.open()).code, 'en');
    },
  );
}
