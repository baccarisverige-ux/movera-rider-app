// L-RIDER-SESSION-GUARD-OPEN, second half: a run that cannot tell whose
// data is on the phone reads and writes rider data in memory only, and a
// session known to be another rider's that cannot be removed is not used.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/location/location_repository.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/core/storage/rider_keys.dart';
import 'package:movera_rider/core/storage/run_trust.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/safety/data/pending_sos.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

const _cards = 'movera_saved_cards';
const _numbers = 'movera_rider_emergency_numbers_v1';

String _token(String sub) {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part({'sub': sub})}.x';
}

/// The Keychain or Keystore: each call can be told to break.
class _Vault implements TokenStore {
  String? access;
  String? refresh;
  bool readBreaks = false;
  bool clearBreaks = false;
  bool breaksReadsAfterClear = false;

  @override
  Future<void> save({required String access, required String refresh}) async {
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<String?> readAccess() async =>
      readBreaks ? throw StateError('refused') : access;

  @override
  Future<String?> readRefresh() async =>
      readBreaks ? throw StateError('refused') : refresh;

  @override
  Future<void> clear() async {
    if (breaksReadsAfterClear) readBreaks = true;
    if (clearBreaks) throw StateError('refused');
    access = refresh = null;
  }
}

/// A "signed out" mark that cannot be written either.
class _NoMark implements SignedOutMark {
  @override
  Future<bool> isSet() async => false;
  @override
  Future<void> set(bool value) async {}
}

/// Settings where a named key cannot be removed or written.
class _Settings extends InMemorySharedPreferencesStore {
  _Settings(super.data) : super.withData();

  String? stuck;

  @override
  Future<bool> remove(String key) async =>
      key == 'flutter.$stuck' ? false : super.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      key == 'flutter.$stuck'
      ? throw StateError('refused')
      : super.setValue(valueType, key, value);
}

Future<_Settings> _phoneOf(Map<String, Object> saved) async {
  final original = SharedPreferencesStorePlatform.instance;
  final settings = _Settings({
    for (final entry in saved.entries) 'flutter.${entry.key}': entry.value,
  });
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = settings;
  addTearDown(() {
    SharedPreferencesStorePlatform.instance = original;
    SharedPreferences.resetStatic();
  });
  return settings;
}

Future<Object?> _saved(String key) async =>
    (await SharedPreferences.getInstance()).get(key);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(UserDataWipe.debugResetSessionTrust);
  tearDown(UserDataWipe.debugResetSessionTrust);

  test('phone data not trusted: another rider\'s values are not read, '
      'overwritten or deleted; this run\'s own stay in memory', () async {
    await _phoneOf({
      _cards: 'Ada',
      _numbers: '112',
      'movera_app_language': 'sv',
    });
    UserDataWipe.debugDistrustPhoneData();
    final prefs = await PreferencesStore.load();

    expect(prefs.getString(_cards), isNull);
    expect(prefs.getKeys(), isNot(contains(_cards)));
    expect(prefs.getString(_numbers), '112', reason: 'about no rider');
    expect(prefs.getString('movera_app_language'), 'sv');

    await prefs.setString(_cards, 'Bea');
    expect((await PreferencesStore.load()).getString(_cards), 'Bea');
    expect(await _saved(_cards), 'Ada');
    expect(await prefs.remove(_cards), isTrue);
    expect(prefs.getString(_cards), isNull);
    expect(await _saved(_cards), 'Ada');
  });

  test('the last place of an earlier rider is not read', () async {
    await _phoneOf({
      LocationRepository.lastGoodFixKey: '{"lat":59.33,"lng":18.06}',
    });
    expect(await const LocationRepository().readLastGoodFix(), isNotNull);
    UserDataWipe.debugDistrustPhoneData();
    expect(await const LocationRepository().readLastGoodFix(), isNull);
  });

  test('sign-out in such a run still removes what is on the phone', () async {
    await _phoneOf({_cards: 'Ada', UserDataWipe.riderFingerprintKey: 'ada'});
    UserDataWipe.debugDistrustPhoneData();

    expect(await UserDataWipe.run(), isTrue);

    expect(await _saved(_cards), isNull);
    expect(await _saved(UserDataWipe.riderFingerprintKey), isNull);
    expect(UserDataWipe.phoneDataTrusted, isTrue, reason: 'nothing is left');
  });

  test('a sign-in in such a run checks the phone again: another rider\'s '
      'data is wiped, the same rider\'s is there again', () async {
    await _phoneOf({});
    await UserDataWipe.enterSessionAs('sub:ada');
    await (await PreferencesStore.load()).setString(_cards, 'Ada');

    UserDataWipe.debugDistrustPhoneData();
    expect(await UserDataWipe.enterSessionAs('sub:ada'), isFalse);
    expect(UserDataWipe.phoneDataTrusted, isTrue);
    expect((await PreferencesStore.load()).getString(_cards), 'Ada');

    UserDataWipe.debugDistrustPhoneData();
    expect(await UserDataWipe.enterSessionAs('sub:bea'), isTrue);
    expect(UserDataWipe.phoneDataTrusted, isTrue);
    expect(await _saved(_cards), isNull);
  });

  test('the storage breaks at the sign-in itself: the rider is let in, the '
      'phone data is not trusted', () async {
    final settings = await _phoneOf({_cards: 'Ada'});
    settings.stuck = UserDataWipe.riderFingerprintKey;

    await expectLater(UserDataWipe.enterSessionAs('sub:bea'), throwsStateError);

    expect(UserDataWipe.phoneDataTrusted, isFalse);
    expect(UserDataWipe.sessionTrusted, isTrue);
    expect((await PreferencesStore.load()).getString(_cards), isNull);
  });

  test('an SOS pressed in such a run is kept over a restart; an earlier '
      'one is not read', () async {
    const store = PendingSosStore();
    await _phoneOf({
      PendingSosStore.prefKey: jsonEncode(
        const PendingSos(key: 'ada', tripId: 't1', body: {}).toJson(),
      ),
    });
    UserDataWipe.debugDistrustPhoneData();
    expect(await store.read(), isNull);

    await store.save(const PendingSos(key: 'bea', tripId: 't2', body: {}));
    expect((await store.read())?.key, 'bea');
    UserDataWipe.debugResetSessionTrust();
    expect((await store.read())?.key, 'bea', reason: 'the next start');

    UserDataWipe.debugDistrustPhoneData();
    await store.clear('bea');
    expect(await _saved(PendingSosStore.prefKey), isNull);
  });

  group('the app\'s own token store, which keeps its errors to itself', () {
    test('a session that cannot be read: phone data not trusted', () async {
      await _phoneOf({UserDataWipe.riderFingerprintKey: 'ada'});
      final vault = _Vault()..readBreaks = true;
      final tokens = SecureTokenStore(override: vault, signedOut: _NoMark());

      await UserDataWipe.guardStoredSession(tokens);

      expect(UserDataWipe.phoneDataTrusted, isFalse);
      expect(UserDataWipe.sessionTrusted, isTrue);
    });

    test('no session at all: trusted, as before', () async {
      await _phoneOf({UserDataWipe.riderFingerprintKey: 'ada'});
      await UserDataWipe.guardStoredSession(
        SecureTokenStore(override: _Vault(), signedOut: _NoMark()),
      );
      expect(UserDataWipe.phoneDataTrusted, isTrue);
    });

    test('the delete fails and then nothing can be read back: the session is '
        'not trusted either', () async {
      final settings = await _phoneOf({
        UserDataWipe.riderFingerprintKey: 'ada',
        _cards: 'Ada',
      });
      settings.stuck = _cards;
      final vault = _Vault()
        ..access = _token('bea')
        ..refresh = 'r'
        ..clearBreaks = true
        ..breaksReadsAfterClear = true;
      final tokens = SecureTokenStore(override: vault, signedOut: _NoMark());

      await UserDataWipe.guardStoredSession(tokens);

      vault.readBreaks = false; // the storage answers again later in the run
      expect(await tokens.readAccess(), isNull);
      expect(UserDataWipe.sessionTrusted, isFalse);
    });

    test('another rider\'s session that cannot be deleted is not handed out; '
        'a new sign-in is', () async {
      final settings = await _phoneOf({
        UserDataWipe.riderFingerprintKey: 'ada',
        _cards: 'Ada',
      });
      settings.stuck = _cards;
      final vault = _Vault()
        ..access = _token('bea')
        ..refresh = 'r'
        ..clearBreaks = true;
      final tokens = SecureTokenStore(override: vault, signedOut: _NoMark());

      await UserDataWipe.guardStoredSession(tokens);

      expect(vault.access, isNotNull, reason: 'the delete really failed');
      expect(UserDataWipe.sessionTrusted, isFalse);
      expect(await tokens.readAccess(), isNull);
      expect(await tokens.readRefresh(), isNull);

      await tokens.save(access: _token('cat'), refresh: 'r2');
      expect(await tokens.readAccess(), _token('cat'));
    });
  });

  test('every device key is about no rider', () {
    for (final key in UserDataWipe.deviceKeys) {
      expect(RiderKeys.isRiders(key), isFalse, reason: key);
    }
    expect(RiderKeys.isRiders(UserDataWipe.sessionStartedKey), isTrue);
    expect(RunTrust.runOnly, isEmpty);
  });

  test('rider settings are read through PreferencesStore only', () {
    // These hold no rider data: the page-start hint, the last zone, the
    // push question, the game scores, the popup mark, the SOS notice flag
    // and the "signed out" mark.
    const allowed = {
      'lib/app/app_start.dart',
      'lib/core/auth/secure_token_store.dart',
      'lib/core/location/location_repository.dart',
      'lib/core/notifications/push_permission_gate.dart',
      'lib/core/storage/preferences_store.dart',
      'lib/features/finding_driver/application/game_scores.dart',
      'lib/features/finding_driver/application/upgrade_popup_memory.dart',
      'lib/features/safety/data/prefs_sos_not_sent_flag.dart',
    };
    final found = {
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            file.readAsStringSync().contains('SharedPreferences.getInstance'))
          file.path.replaceAll(r'\', '/'),
    };
    expect(found.difference(allowed), isEmpty);
  });
}
