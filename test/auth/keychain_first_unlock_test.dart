import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/observability/sentry_identity_keeper.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/features/notifications/application/notification_navigation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// RIDER-KEYCHAIN (2026-12-12): the iOS session item moves to "after first
/// unlock, this device", and an unreadable Keychain is never a sign-out.
/// The two faults found on main are in keychain_locked_read_test.dart.

/// One Keychain item set as iOS answers it: [locked] refuses reads and
/// writes (-25308; a delete goes through); [failWrites] refuses writes.
class FakeKeychain implements SecureKeyValue {
  FakeKeychain([Map<String, String>? items]) : items = {...?items};

  final Map<String, String> items;
  bool locked = false;
  bool failWrites = false;

  /// Held open until completed, to interleave a read with a save.
  Completer<void>? readGate;

  Never _deny() => throw PlatformException(
    code: '-25308',
    message: 'errSecInteractionNotAllowed',
  );

  @override
  Future<String?> read(String key) async {
    final gate = readGate;
    if (gate != null) await gate.future;
    if (locked) _deny();
    return items[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (locked || failWrites) _deny();
    items[key] = value;
  }

  @override
  Future<void> delete(String key) async => items.remove(key);
}

const _old = '{"access":"a0","refresh":"r0"}';
const _new = '{"access":"a1","refresh":"r1"}';
const _fu = SecureTokenStore.iosSessionKey;
const _v1 = SecureTokenStore.sessionKey;

NativeSecureTokenStore _ios(FakeKeychain fresh, FakeKeychain old) =>
    NativeSecureTokenStore(fresh, sessionKey: _fu, movedFrom: old);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(NativeSecureTokenStore.debugReset);

  group('the move to the first-unlock item (iOS)', () {
    test('old item only: read, written to the new item, read back, then '
        'the old one deleted', () async {
      final fresh = FakeKeychain();
      final old = FakeKeychain({_v1: _old});
      final store = _ios(fresh, old);
      expect(await store.readRefresh(), 'r0');
      expect(fresh.items[_fu], _old);
      expect(old.items, isEmpty);
      // From now on the new item is read.
      expect(await store.readAccess(), 'a0');
    });

    test('the two-key pair of older builds moves too', () async {
      final fresh = FakeKeychain();
      final old = FakeKeychain({
        SecureTokenStore.accessKey: 'a0',
        SecureTokenStore.refreshKey: 'r0',
      });
      expect(await _ios(fresh, old).readRefresh(), 'r0');
      expect(fresh.items[_fu], _old);
      expect(old.items, isEmpty);
    });

    test('new item already there (killed after the write, before the '
        'delete): the new one is used and the old one deleted', () async {
      final fresh = FakeKeychain({_fu: _new});
      final old = FakeKeychain({_v1: _old});
      expect(await _ios(fresh, old).readRefresh(), 'r1');
      expect(fresh.items[_fu], _new);
      expect(old.items, isEmpty);
    });

    test('the write is refused: the old pair is still used and kept; the '
        'next read moves it', () async {
      final fresh = FakeKeychain()..failWrites = true;
      final old = FakeKeychain({_v1: _old});
      final store = _ios(fresh, old);
      expect(await store.readRefresh(), 'r0');
      expect(fresh.items, isEmpty);
      expect(old.items[_v1], _old, reason: 'never lost');
      fresh.failWrites = false;
      expect(await store.readRefresh(), 'r0');
      expect(fresh.items[_fu], _old);
      expect(old.items, isEmpty);
    });

    test(
      'the write lands but reads back different: the old item is kept',
      () async {
        final fresh = _Garbling();
        final old = FakeKeychain({_v1: _old});
        expect(await _ios(fresh, old).readRefresh(), 'r0');
        expect(old.items[_v1], _old);
      },
    );

    test('a save racing a move is never overwritten by the old pair', () async {
      final fresh = FakeKeychain();
      final old = FakeKeychain({_v1: _old});
      final gate = Completer<void>();
      fresh.readGate = gate;
      final read = _ios(fresh, old).readRefresh();
      final save = _ios(fresh, old).save(access: 'a2', refresh: 'r2');
      fresh.readGate = null;
      gate.complete();
      await Future.wait([read, save]);
      expect(fresh.items[_fu], '{"access":"a2","refresh":"r2"}');
      expect(await _ios(fresh, old).readRefresh(), 'r2');
      expect(old.items, isEmpty);
    });

    test('a save writes the new item and deletes the old ones; sign-out '
        'clears both', () async {
      final fresh = FakeKeychain();
      final old = FakeKeychain({_v1: _old, SecureTokenStore.accessKey: 'x'});
      final store = _ios(fresh, old);
      await store.save(access: 'a1', refresh: 'r1');
      expect(fresh.items[_fu], _new);
      expect(old.items, isEmpty);
      old.items[_v1] = _old;
      await store.clear();
      expect(fresh.items, isEmpty);
      expect(old.items, isEmpty);
    });

    test('locked before the first unlock: unreadable, not "no session"; '
        'nothing is deleted', () async {
      final fresh = FakeKeychain({_fu: _new})..locked = true;
      final old = FakeKeychain({_v1: _old})..locked = true;
      final store = SecureTokenStore(override: _ios(fresh, old));
      expect(await store.readAccess(), isNull);
      expect(store.unreadable, isTrue);
      expect(tokensUnreadable(store), isTrue);
      expect(fresh.items[_fu], _new);
      fresh.locked = false;
      old.locked = false;
      expect(await store.readAccess(), 'a1');
      expect(store.unreadable, isFalse);
    });
  });

  group('platforms', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    Future<Map<String, String>> savedOn(TargetPlatform platform) async {
      FlutterSecureStorage.setMockInitialValues({});
      debugDefaultTargetPlatformOverride = platform;
      await SecureTokenStore().save(access: 'a1', refresh: 'r1');
      final all = await const FlutterSecureStorage().readAll();
      debugDefaultTargetPlatformOverride = null;
      return all;
    }

    test(
      'Android: unchanged, the session stays under movera_session',
      () async {
        final all = await savedOn(TargetPlatform.android);
        expect(all.keys, [_v1]);
      },
    );

    test('iOS: the session goes under the first-unlock item', () async {
      final all = await savedOn(TargetPlatform.iOS);
      expect(all.keys, [_fu]);
      expect(
        SecureTokenStore.iosOptions.accessibility,
        KeychainAccessibility.first_unlock_this_device,
      );
    });
  });

  group('an unreadable session is never treated as signed out', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('the root gate shows Sign in, looks again on resume and opens the '
        'app once the session reads', () async {
      var signedIn = false;
      var unreadable = true;
      Object? replaced;
      final coordinator = RideRestoreCoordinator(
        reader: () async => null,
        skipRestore: () => false,
        authRequired: () => true,
        authPreview: () => false,
        hasSession: () async => signedIn,
        sessionUnreadable: () => unreadable,
        serverActiveTrip: () async => null,
        pendingCancel: (_) async => null,
      );
      final first = await coordinator.root();
      expect(first, isA<SignIn>());
      expect(coordinator.signInWhileUnreadable, isTrue);
      coordinator
        ..authRootShowing = true
        ..onReplaceRoot = (page) => replaced = page;
      // Still locked on resume: Sign in stays.
      await coordinator.resumeIfNeeded();
      expect(replaced, isNull);
      // Unlocked: the session reads; the app opens.
      signedIn = true;
      unreadable = false;
      await coordinator.resumeIfNeeded();
      expect(replaced, isNotNull);
      expect(replaced, isNot(isA<SignIn>()));
      expect(coordinator.signInWhileUnreadable, isFalse);
    });

    test('a real sign-out (readable, no session) stays on Sign in', () async {
      Object? replaced;
      final coordinator = RideRestoreCoordinator(
        reader: () async => null,
        skipRestore: () => false,
        authRequired: () => true,
        authPreview: () => false,
        hasSession: () async => false,
        sessionUnreadable: () => false,
        serverActiveTrip: () async => null,
        pendingCancel: (_) async => null,
      );
      expect(await coordinator.root(), isA<SignIn>());
      expect(coordinator.signInWhileUnreadable, isFalse);
      coordinator
        ..authRootShowing = true
        ..onReplaceRoot = (page) => replaced = page;
      await coordinator.resumeIfNeeded();
      expect(replaced, isNull);
    });

    test('a notification tap while unreadable is kept and performed once '
        'the session reads; a real sign-out drops it as before', () async {
      expect(AppEnv.current.authRequired, isFalse);
      final gate = RideRestoreCoordinator.instance;
      addTearDown(() {
        gate
          ..authRootShowing = false
          ..signInWhileUnreadable = false;
        debugClearHeldOpen();
      });
      var opened = 0;
      Future<bool> open() async {
        opened++;
        return true;
      }

      gate
        ..authRootShowing = true
        ..signInWhileUnreadable = true;
      expect(await blockedOrHeld(open), isTrue);
      expect(debugHasHeldOpen, isTrue);
      await replayHeldNotificationOpen();
      expect(opened, 0, reason: 'still unreadable: kept');
      expect(debugHasHeldOpen, isTrue);
      gate
        ..authRootShowing = false
        ..signInWhileUnreadable = false;
      await replayHeldNotificationOpen();
      expect(opened, 1);
      expect(debugHasHeldOpen, isFalse);

      // Signed out for real: nothing is kept.
      gate.authRootShowing = true;
      expect(await blockedOrHeld(open), isTrue);
      expect(debugHasHeldOpen, isFalse);
    });

    test('Sentry keeps the last rider id while unreadable; a sign-out '
        'clears it', () async {
      String? token = 'rider_1';
      var unreadable = false;
      final id = SentryIdentityKeeper(
        readId: () async => token,
        unreadable: () => unreadable,
      );
      expect(await id(), 'rider_1');
      token = null;
      unreadable = true;
      expect(await id(), 'rider_1');
      unreadable = false;
      expect(await id(), isNull);
    });
  });
}

/// Writes land but read back changed (a corrupt write).
class _Garbling extends FakeKeychain {
  @override
  Future<String?> read(String key) async {
    final value = await super.read(key);
    return value == null ? null : '{"access":"x","refresh":"y"}';
  }
}
