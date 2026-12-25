import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/auth/web_session_token_store.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/run_trust.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// iOS Keychain / Android Keystore via flutter_secure_storage.
/// Web: localStorage (see [webSessionTokenStore]) so a reload or a closed
/// tab keeps the session (G1-D1); not equivalent to Keychain/Keystore.
/// Tests and Linux CI: memory only.
class SecureTokenStore
    implements TokenStore, TokenReadability, TokenReadFailure, SignOutCount {
  SecureTokenStore({TokenStore? override, SignedOutMark? signedOut})
    : _override = override,
      _signedOut = signedOut ?? const PrefsSignedOutMark();

  final TokenStore? _override;
  final SignedOutMark _signedOut;

  /// G12: sign-outs in this app run (memory only: a refresh in flight lives
  /// in the same run).
  @override
  int get signOuts => _signOuts;
  int _signOuts = 0;

  /// Reads that failed with the Keychain's "locked" code while the app was
  /// in front, in a row (Fable on #799: the phone is unlocked then; a
  /// second one is a real fault).
  int _lockedInFront = 0;

  /// Tests: the app's lifecycle as this store sees it (null: the binding's).
  @visibleForTesting
  static AppLifecycleState? Function()? debugLifecycle;

  static AppLifecycleState? get _lifecycle {
    final seam = debugLifecycle;
    if (seam != null) return seam();
    try {
      return WidgetsBinding.instance.lifecycleState;
    } catch (_) {
      return null;
    }
  }

  /// iOS's errSecInteractionNotAllowed (-25308): the Keychain is locked.
  /// The plugin reports Keychain failures as `PlatformException(code:
  /// 'Unexpected security result code', message: 'Code: STATUS, Message:
  /// ...', details: STATUS)` (flutter_secure_storage_darwin 0.3.2,
  /// FlutterSecureStorageDarwinPlugin.swift handleResponse).
  static bool isLockedError(Object error) {
    if (error is! PlatformException) return false;
    if (error.details == -25308 || error.code == '-25308') return true;
    return (error.message ?? '').contains('-25308');
  }

  /// "Unreadable" protects the session only while the phone can really be
  /// locked: iOS, the locked code, and the app not in front (a first such
  /// failure right as the app comes to the front is let through once). Any
  /// other failure, and every failure on Android, is a real fault: no
  /// session, as before RIDER-KEYCHAIN (the session expires, Sign in).
  bool _countsAsLocked(Object error) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return false;
    if (!isLockedError(error)) return false;
    if (_lifecycle != AppLifecycleState.resumed) return true;
    _lockedInFront++;
    return _lockedInFront < 2;
  }

  final MemoryTokenStore _memory = MemoryTokenStore();

  /// RIDER-KEYCHAIN: a rotated pair the Keychain refused to take (locked).
  /// It is the session from then on: every read returns it and first tries
  /// to write it to the Keychain; the old pair is never read back while it
  /// waits. This is not a token cache: only an unsaved pair lives here.
  ({String access, String refresh})? _unsaved;

  bool _unreadable = false;

  @override
  bool get unreadable => _unreadable;

  bool _readFailed = false;

  @override
  bool get readFailed => _readFailed;

  /// iOS (RIDER-KEYCHAIN, 2026-12-12): the session item is readable after
  /// the first unlock since the phone started, also while it is locked
  /// (a push wake, a 401 that lands after the screen locked), on this device
  /// only (never moved to another phone by a backup). The plugin's default,
  /// "unlocked", refused every read while the phone was locked.
  static const iosOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  /// The iOS session item under [iosOptions]. A new name on purpose: a
  /// write to an existing item only changes its value and keeps its old
  /// accessibility, so the same name would have stayed "unlocked".
  static const iosSessionKey = 'movera_session_fu';
  late final TokenStore? _web = kIsWeb ? webSessionTokenStore() : null;

  /// One entry holding both tokens as JSON (native).
  static const sessionKey = 'movera_session';

  /// Fable round 3 (item 33): flutter_secure_storage 10 migrates the version 9
  /// data (encryptedSharedPreferences) on the first read; a failed migration
  /// must never wipe the session (resetOnError off; a backup first).
  static const androidOptions = AndroidOptions(
    resetOnError: false,
    migrateWithBackup: true,
  );

  /// Two-key format of older builds; still read, deleted on the next save.
  static const accessKey = 'movera_access_token';
  static const refreshKey = 'movera_refresh_token';

  bool get _nativeSecure {
    if (kIsWeb) return false;
    try {
      WidgetsBinding.instance;
    } catch (_) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
  }

  TokenStore get _active {
    final override = _override;
    if (override != null) return override;
    final web = _web;
    if (web != null) return web;
    if (!_nativeSecure) return _memory;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return NativeSecureTokenStore(
        const _FlutterSecureKeyValue(
          FlutterSecureStorage(iOptions: iosOptions, aOptions: androidOptions),
        ),
        sessionKey: iosSessionKey,
        movedFrom: const _FlutterSecureKeyValue(
          FlutterSecureStorage(aOptions: androidOptions),
        ),
      );
    }
    // Android: unchanged.
    return NativeSecureTokenStore(
      const _FlutterSecureKeyValue(
        FlutterSecureStorage(aOptions: androidOptions),
      ),
    );
  }

  /// Writes a waiting [_unsaved] pair; false while the Keychain refuses.
  Future<bool> _flushUnsaved() async {
    final pair = _unsaved;
    if (pair == null) return true;
    try {
      await _active.save(access: pair.access, refresh: pair.refresh);
      if (identical(_unsaved, pair)) _unsaved = null;
      AppLog.info('auth.token.unsaved_pair_written');
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _readOne(
    Future<String?> Function(TokenStore store) read,
    String Function(({String access, String refresh}) pair) pick,
    String failedEvent,
  ) async {
    // Another rider's session that could not be removed: Sign in.
    if (!RunTrust.session) return null;
    // G13: signed out: a pair still waiting in memory is never handed out
    // (the check below deletes it from the Keychain too).
    if (_unsaved != null && await _signedOut.isSet()) _unsaved = null;
    final waiting = _unsaved;
    if (waiting != null && !await _flushUnsaved()) {
      // Still refused: the unsaved pair is the session, never the old one.
      return pick(_unsaved ?? waiting);
    }
    if (await _signedOut.isSet()) {
      // Signed out: a left-over item (one a sign-out could not delete) is
      // deleted, never read or moved back in.
      _unreadable = false;
      try {
        await _active.clear();
      } catch (_) {
        // Tried again on the next read.
      }
      return null;
    }
    try {
      final value = await read(_active);
      _unreadable = false;
      _readFailed = false;
      _lockedInFront = 0;
      return value;
    } catch (error, stackTrace) {
      _unreadable = _countsAsLocked(error);
      _readFailed = true;
      AppLog.error(
        failedEvent,
        error: error,
        stackTrace: stackTrace,
        extra: {'locked': _unreadable},
      );
      final waiting = _unsaved;
      if (waiting != null) return pick(waiting);
      // Unreadable is not "no session" ([TokenReadability]); no pair kept
      // from an earlier failed save is handed back (it may be older than
      // the Keychain's).
      return null;
    }
  }

  @override
  Future<void> save({required String access, required String refresh}) async {
    if (kIsWeb) {
      AppLog.info(
        'auth.token.web',
        extra: {'note': 'web storage is not Keychain/Keystore'},
      );
    }
    _unsaved = null;
    RunTrust.trustSession();
    // G13: a sign-out while the Keychain holds this save wins over it.
    final signOutsBefore = _signOuts;
    await _signedOut.set(false);
    try {
      await _active.save(access: access, refresh: refresh);
    } catch (error, stackTrace) {
      AppLog.error(
        'auth.token.secure_save_failed',
        error: error,
        stackTrace: stackTrace,
      );
      // Kept until the Keychain takes it (next read or resume), and used
      // instead of the Keychain's old pair until then.
      if (_signOuts == signOutsBefore) {
        _unsaved = (access: access, refresh: refresh);
      }
    }
  }

  /// On return to the front: a pair the Keychain refused is written now.
  Future<void> retryUnsaved() async {
    await _flushUnsaved();
  }

  @override
  Future<String?> readAccess() => _readOne(
    (store) => store.readAccess(),
    (pair) => pair.access,
    'auth.token.secure_read_access_failed',
  );

  @override
  Future<String?> readRefresh() => _readOne(
    (store) => store.readRefresh(),
    (pair) => pair.refresh,
    'auth.token.secure_read_refresh_failed',
  );

  @override
  Future<void> clear() async {
    // G12: counted first, so a refresh answering during the wipe is dropped.
    _signOuts++;
    _unsaved = null;
    _unreadable = false;
    _lockedInFront = 0;
    // A sign-out is final, also when the Keychain cannot delete now.
    await _signedOut.set(true);
    try {
      await _active.clear();
    } catch (error, stackTrace) {
      AppLog.error(
        'auth.token.secure_clear_failed',
        error: error,
        stackTrace: stackTrace,
      );
      await _memory.clear();
    }
  }
}

/// RIDER-KEYCHAIN (Fable on #799): "signed out" outlives a Keychain that
/// could not delete, so a left-over session is never read back in.
abstract class SignedOutMark {
  Future<bool> isSet();
  Future<void> set(bool value);
}

/// [SignedOutMark] in the app's normal preferences (no secret in it).
class PrefsSignedOutMark implements SignedOutMark {
  const PrefsSignedOutMark();

  static const key = 'movera_session_signed_out';

  @override
  Future<bool> isSet() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(key) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> set(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value) {
        await prefs.setBool(key, true);
      } else if (prefs.containsKey(key)) {
        await prefs.remove(key);
      }
    } catch (_) {
      // Not stored: a sign-out still deleted what it could.
    }
  }
}

/// [SignedOutMark] in memory (tests).
class MemorySignedOutMark implements SignedOutMark {
  bool value = false;

  @override
  Future<bool> isSet() async => value;

  @override
  Future<void> set(bool value) async => this.value = value;
}

/// The few calls [NativeSecureTokenStore] makes on Keychain/Keystore.
abstract class SecureKeyValue {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _FlutterSecureKeyValue implements SecureKeyValue {
  const _FlutterSecureKeyValue(this._storage);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Both tokens live in one entry ([SecureTokenStore.sessionKey]), so a kill
/// between two writes can no longer pair a new access token with the
/// refresh token the server just rotated away. Sessions saved by older
/// builds under two keys are still read; the next save moves them over.
/// Reads never write, so a read racing a rotation cannot put old tokens
/// back.
///
/// RIDER-KEYCHAIN (iOS, [movedFrom] set): the session lives under
/// [sessionKey] in [_storage] (first unlock, this device). The item older
/// builds wrote ([movedFrom], under [SecureTokenStore.sessionKey] or the two
/// old keys) is moved over once. The move is the one read that writes, and
/// it is safe:
/// - the new item is read first; when it is there the move is done, and a
///   left-over old item is deleted (an app killed after the write and
///   before the delete finishes the move on its next read);
/// - else the old pair is written to the new item, read back, and only when
///   the read-back matches is the old item deleted (an app killed in
///   between keeps the old item, so the session is never lost);
/// - a write the Keychain refuses leaves everything as it was: the old pair
///   is still used and the move is tried again on the next read;
/// - the move and every save run one at a time in this app, and the move
///   writes only when the new item is still missing then, so a read racing a
///   rotation still cannot put old tokens back.
class NativeSecureTokenStore implements TokenStore {
  NativeSecureTokenStore(
    this._storage, {
    SecureKeyValue? movedFrom,
    String sessionKey = SecureTokenStore.sessionKey,
  }) : _old = movedFrom,
       _key = sessionKey;

  final SecureKeyValue _storage;
  final SecureKeyValue? _old;
  final String _key;

  /// One move or save at a time in this app (stores are built per call).
  /// Only a call that finds another one running waits for it.
  static Completer<void>? _running;

  /// Set once the old items are known gone in this run (not a token cache).
  /// Process-wide, like [_running]; only [_dropOld] sets it, so a sign-out
  /// (clear deletes the old items too) keeps it true, and a later move is
  /// still checked under [_serial] by reading the new item first.
  static bool _oldGone = false;

  @visibleForTesting
  static void debugReset() {
    _running = null;
    _oldGone = false;
  }

  static Future<T> _serial<T>(Future<T> Function() task) async {
    while (_running != null) {
      await _running!.future;
    }
    final mine = _running = Completer<void>();
    try {
      return await task();
    } finally {
      _running = null;
      mine.complete();
    }
  }

  @override
  Future<void> save({required String access, required String refresh}) {
    final old = _old;
    if (old == null) {
      return _saveHere(access, refresh).then((_) => _dropLegacy());
    }
    return _serial(() async {
      await _saveHere(access, refresh);
      await _dropOldQuietly(old);
    });
  }

  Future<void> _saveHere(String access, String refresh) =>
      _storage.write(_key, jsonEncode({'access': access, 'refresh': refresh}));

  @override
  Future<String?> readAccess() async => (await _read())?.access;

  @override
  Future<String?> readRefresh() async => (await _read())?.refresh;

  @override
  Future<void> clear() async {
    final old = _old;
    if (old == null) {
      await _storage.delete(_key);
      await _dropLegacy();
      return;
    }
    await _serial(() async {
      await _storage.delete(_key);
      await _dropOld(old);
    });
  }

  Future<({String access, String refresh})?> _read() async {
    final old = _old;
    if (old == null) return _readFrom(_storage, _key);
    final raw = await _storage.read(_key);
    if (raw != null) {
      if (!_oldGone) await _serial(() => _dropOldQuietly(old));
      return _decode(raw);
    }
    return _serial(() => _move(old));
  }

  /// Moves the old pair over (see the class note). Runs alone.
  Future<({String access, String refresh})?> _move(SecureKeyValue old) async {
    final now = await _storage.read(_key);
    if (now != null) return _decode(now);
    final pair = await _readFrom(old, SecureTokenStore.sessionKey);
    if (pair == null) {
      _oldGone = true;
      return null;
    }
    try {
      await _saveHere(pair.access, pair.refresh);
      final back = _decode(await _storage.read(_key) ?? '');
      if (back?.access == pair.access && back?.refresh == pair.refresh) {
        await _dropOldQuietly(old);
        AppLog.info('auth.token.moved_to_first_unlock');
      }
    } catch (error) {
      // Refused (locked): the old item stays and is used; tried again later.
      AppLog.warning(
        'auth.token.move_deferred',
        extra: {'error': error.runtimeType.toString()},
      );
    }
    return pair;
  }

  /// The session in [storage] under [key], or the two-key pair of older
  /// builds.
  static Future<({String access, String refresh})?> _readFrom(
    SecureKeyValue storage,
    String key,
  ) async {
    final raw = await storage.read(key);
    if (raw != null) return _decode(raw);
    final access = await storage.read(SecureTokenStore.accessKey);
    final refresh = await storage.read(SecureTokenStore.refreshKey);
    if (access != null && refresh != null) {
      return (access: access, refresh: refresh);
    }
    // A save may have moved the old pair over between the reads above.
    final moved = await storage.read(key);
    return moved == null ? null : _decode(moved);
  }

  static Future<void> _dropOld(SecureKeyValue old) async {
    await old.delete(SecureTokenStore.sessionKey);
    await old.delete(SecureTokenStore.accessKey);
    await old.delete(SecureTokenStore.refreshKey);
    _oldGone = true;
  }

  static Future<void> _dropOldQuietly(SecureKeyValue old) async {
    try {
      await _dropOld(old);
    } catch (_) {
      // Tried again on the next read or save; the new item is the session.
    }
  }

  static ({String access, String refresh})? _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map &&
          decoded['access'] is String &&
          decoded['refresh'] is String) {
        return (
          access: decoded['access'] as String,
          refresh: decoded['refresh'] as String,
        );
      }
    } on FormatException {
      // Unreadable entry: treated as no session, like a missing one.
    }
    return null;
  }

  Future<void> _dropLegacy() async {
    await _storage.delete(SecureTokenStore.accessKey);
    await _storage.delete(SecureTokenStore.refreshKey);
  }
}
