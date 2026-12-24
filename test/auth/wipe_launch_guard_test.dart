import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/features/auth/application/pending_rider_name.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Rules audits/impact/rider-wipe-partway.md, Round 2 (supervisor SF-1):
/// the new rider's tokens are saved before the wipe of the previous rider's
/// data. An app killed in that wipe starts again with the new rider's
/// session next to what is left; the start compares the stored session
/// with the owner record.

const _cards = 'movera_saved_cards';

String _token(String rider) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': rider})))
      .replaceAll('=', '');
  return 'h.$payload.s';
}

class _RemoveFails extends InMemorySharedPreferencesStore {
  _RemoveFails(super.data) : super.withData();

  String? failing;

  @override
  Future<bool> remove(String key) async {
    if (key == 'flutter.$failing') throw StateError('remove failed: $key');
    return super.remove(key);
  }
}

/// A store where writing the owner record fails with an error the wipe
/// does not expect (not UserDataWipeIncomplete).
class _OwnerWriteFails extends _RemoveFails {
  _OwnerWriteFails(super.data);

  bool on = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (on && key == 'flutter.${UserDataWipe.riderFingerprintKey}') {
      throw StateError('write refused');
    }
    return super.setValue(valueType, key, value);
  }
}

/// A browser whose stored settings cannot be read at all (private mode).
class _Unreadable extends InMemorySharedPreferencesStore {
  _Unreadable() : super.empty();

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async => throw StateError('storage refused');

  @override
  Future<Map<String, Object>> getAll() async =>
      throw StateError('storage refused');
}

/// A token store whose read or clear breaks.
class _BrokenTokens extends MemoryTokenStore {
  bool readFails = false;
  bool clearFails = false;

  @override
  Future<String?> readAccess() async {
    if (readFails) throw StateError('keychain refused');
    return super.readAccess();
  }

  @override
  Future<void> clear() async {
    if (clearFails) throw StateError('keychain refused');
    return super.clear();
  }
}

/// Rider A is recorded and A's cards are saved; the stored session is
/// [session]'s (null: no `sub` in the token).
Future<(_RemoveFails, MemoryTokenStore)> _killedIn({String? session}) async {
  SharedPreferences.setMockInitialValues({});
  final store = _OwnerWriteFails(<String, Object>{
    'flutter.$_cards': '[{"id":"c1","last4":"4242"}]',
    'flutter.movera_onboarding_done': true,
  });
  final original = SharedPreferencesStorePlatform.instance;
  SharedPreferencesStorePlatform.instance = store;
  addTearDown(() => SharedPreferencesStorePlatform.instance = original);
  await (await SharedPreferences.getInstance()).reload();
  await UserDataWipe.enterSessionAs('sub:rider-a');
  final tokens = MemoryTokenStore();
  await tokens.save(
    access: session == null ? 'opaque-token' : _token(session),
    refresh: 'refresh',
  );
  return (store, tokens);
}

Future<SharedPreferences> _prefs() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  return prefs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    RideSnapshotStore.epoch = 0;
  });

  test('start with another rider\'s session: the previous rider\'s data is '
      'wiped, then the session\'s rider is recorded', () async {
    final (_, tokens) = await _killedIn(session: 'rider-b');
    final ownerA = (await _prefs()).getString(UserDataWipe.riderFingerprintKey);

    await UserDataWipe.guardStoredSession(tokens);

    final prefs = await _prefs();
    expect(prefs.getString(_cards), isNull);
    expect(prefs.getString(UserDataWipe.riderFingerprintKey), isNotNull);
    expect(prefs.getString(UserDataWipe.riderFingerprintKey), isNot(ownerA));
    expect(await tokens.readAccess(), isNotNull, reason: 'rider B stays in');
    expect(prefs.getBool('movera_onboarding_done'), isTrue);
  });

  test('start with another rider\'s session and a wipe that cannot finish: '
      'the session is cleared, the previous rider stays recorded', () async {
    final (store, tokens) = await _killedIn(session: 'rider-b');
    final ownerA = (await _prefs()).getString(UserDataWipe.riderFingerprintKey);

    store.failing = _cards;
    await UserDataWipe.guardStoredSession(tokens);

    final prefs = await _prefs();
    expect(await tokens.readAccess(), isNull);
    expect(await tokens.readRefresh(), isNull);
    expect(prefs.getString(_cards), isNotNull, reason: 'precondition');
    expect(prefs.getString(UserDataWipe.riderFingerprintKey), ownerA);
  });

  test(
    'start with the recorded rider\'s own session: nothing is touched',
    () async {
      final (_, tokens) = await _killedIn(session: 'rider-a');
      final ownerA = (await _prefs()).getString(
        UserDataWipe.riderFingerprintKey,
      );

      await UserDataWipe.guardStoredSession(tokens);

      final prefs = await _prefs();
      expect(prefs.getString(_cards), contains('4242'));
      expect(prefs.getString(UserDataWipe.riderFingerprintKey), ownerA);
      expect(await tokens.readAccess(), isNotNull);
    },
  );

  test('start with a session that names no rider (no sub), or with no '
      'session, or with nobody recorded: nothing is touched', () async {
    final (_, tokens) = await _killedIn();
    await UserDataWipe.guardStoredSession(tokens);
    expect((await _prefs()).getString(_cards), contains('4242'));
    expect(await tokens.readAccess(), isNotNull);

    await UserDataWipe.guardStoredSession(MemoryTokenStore());
    expect((await _prefs()).getString(_cards), contains('4242'));

    final prefs = await _prefs();
    await prefs.remove(UserDataWipe.riderFingerprintKey);
    final other = MemoryTokenStore();
    await other.save(access: _token('rider-b'), refresh: 'r');
    await UserDataWipe.guardStoredSession(other);
    expect((await _prefs()).getString(_cards), contains('4242'));
    expect(
      (await _prefs()).getString(UserDataWipe.riderFingerprintKey),
      isNull,
    );
    expect(await other.readAccess(), isNotNull);
  });

  test('a new rider killed in the wipe of their first sign-in is still '
      'asked for a name after the start finishes the wipe', () async {
    final (_, tokens) = await _killedIn(session: 'rider-b');
    // What the sign-in wrote before the wipe began.
    await UserDataWipe.noteNameOwed('sub:rider-b');

    await UserDataWipe.guardStoredSession(tokens);

    expect(await PendingRiderName.read(), isNotNull);
  });

  // L (find 3 of the start read): the guard fails CLOSED. When it breaks in
  // a way nobody planned for, another rider's session is not kept next to
  // data it may not own: the session is cleared and the rider signs in.
  test('another rider\'s session and an unexpected error in the guard: the '
      'session is cleared, not kept', () async {
    final (store, tokens) = await _killedIn(session: 'rider-b');
    (store as _OwnerWriteFails).on = true;

    await UserDataWipe.guardStoredSession(tokens);

    expect(await tokens.readAccess(), isNull);
    expect(await tokens.readRefresh(), isNull);
  });

  test('settings that cannot be read at all (private mode): the rider is '
      'not signed out, at this start or the next', () async {
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = _Unreadable();
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = original;
      SharedPreferences.resetStatic();
    });
    final tokens = MemoryTokenStore();
    await tokens.save(access: _token('rider-b'), refresh: 'refresh');

    for (var start = 0; start < 3; start++) {
      await UserDataWipe.guardStoredSession(tokens);
      expect(await tokens.readAccess(), isNotNull, reason: 'start $start');
    }
  });

  // L-RIDER-SESSION-GUARD-OPEN, L's follow-up: when the guard cannot finish,
  // a mark held in memory for this run says the stored session is not to be
  // trusted; the app then shows Sign in and no stored data.
  group('a stored session the guard could not check is not trusted', () {
    setUp(UserDataWipe.debugResetSessionTrust);

    test('(a) the token cannot be read: not trusted in this run', () async {
      final (_, tokens) = await _killedIn(session: 'rider-b');
      final broken = _BrokenTokens();
      await broken.save(access: _token('rider-b'), refresh: 'r');
      broken.readFails = true;

      await UserDataWipe.guardStoredSession(broken);

      expect(UserDataWipe.storedSessionTrusted, isFalse);
      expect(await tokens.readAccess(), isNotNull, reason: 'other store');
    });

    test('(b) the wipe failed and the tokens cannot be cleared: not trusted '
        'in this run', () async {
      final (store, _) = await _killedIn(session: 'rider-b');
      final broken = _BrokenTokens();
      await broken.save(access: _token('rider-b'), refresh: 'r');
      broken.clearFails = true;
      store.failing = _cards;

      await UserDataWipe.guardStoredSession(broken);

      expect(UserDataWipe.storedSessionTrusted, isFalse);
    });

    test('the same rider, or the wipe finished: trusted', () async {
      final (_, own) = await _killedIn(session: 'rider-a');
      await UserDataWipe.guardStoredSession(own);
      expect(UserDataWipe.storedSessionTrusted, isTrue);

      final (_, other) = await _killedIn(session: 'rider-b');
      await UserDataWipe.guardStoredSession(other);
      expect(UserDataWipe.storedSessionTrusted, isTrue);
    });

    test('the mark is for this run only: it is never written to the phone, '
        'so a private window is not signed out at every start', () async {
      final (_, _) = await _killedIn(session: 'rider-b');
      final broken = _BrokenTokens();
      await broken.save(access: _token('rider-b'), refresh: 'r');
      broken.readFails = true;
      final before = (await _prefs()).getKeys().toSet();

      await UserDataWipe.guardStoredSession(broken);
      expect(UserDataWipe.storedSessionTrusted, isFalse);
      expect((await _prefs()).getKeys().toSet(), before);

      // The next start (a new run) begins trusted again.
      UserDataWipe.debugResetSessionTrust();
      broken.readFails = false;
      await UserDataWipe.guardStoredSession(broken);
      expect(UserDataWipe.storedSessionTrusted, isTrue);
    });
  });
}
