// G13 (K on G12): a sign-out while the Keychain refuses a save must not
// leave the refused pair in memory. Before: the refused save put the pair
// back after clear(), and reads handed it out before they looked at the
// signed-out mark, so for that app run the rider looked signed in again.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/auth/secure_token_store.dart';
import 'package:movera_rider/core/auth/token_store.dart';

/// A Keychain whose next save waits for [gate] and then is refused, and
/// which refuses every write while [refuse] is true.
class _RefusingKeychain implements TokenStore {
  Completer<void>? gate;
  bool refuse = false;
  String? _access;
  String? _refresh;

  @override
  Future<void> save({required String access, required String refresh}) async {
    final held = gate;
    if (held != null) {
      gate = null;
      await held.future;
    }
    if (refuse) throw StateError('errSecInteractionNotAllowed');
    _access = access;
    _refresh = refresh;
  }

  @override
  Future<String?> readAccess() async => _access;

  @override
  Future<String?> readRefresh() async => _refresh;

  @override
  Future<void> clear() async {
    _access = null;
    _refresh = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a sign-out during a refused save: the pair is not kept, the rider '
      'stays signed out', () async {
    final keychain = _RefusingKeychain();
    final mark = MemorySignedOutMark();
    final store = SecureTokenStore(override: keychain, signedOut: mark);
    keychain
      ..gate = Completer<void>()
      ..refuse = true;
    final gate = keychain.gate!;
    final saving = store.save(access: 'a2', refresh: 'r2');
    await pumpEventQueue();
    // The rider signs out while the Keychain holds the save.
    await store.clear();
    gate.complete();
    await saving;
    expect(await store.readAccess(), isNull);
    expect(await store.readRefresh(), isNull);
    expect(mark.value, isTrue);
  });

  test(
    'a pair waiting from before a sign-out is never handed out after it',
    () async {
      final keychain = _RefusingKeychain()..refuse = true;
      final mark = MemorySignedOutMark();
      final store = SecureTokenStore(override: keychain, signedOut: mark);
      // Refused without a sign-out: the pair waits in memory (control below).
      await store.save(access: 'a2', refresh: 'r2');
      expect(await store.readAccess(), 'a2');
      // The signed-out mark set from elsewhere (another start of the store).
      mark.value = true;
      expect(await store.readAccess(), isNull);
      expect(await store.readRefresh(), isNull);
    },
  );

  test('control, no sign-out: a refused pair is the session until the '
      'Keychain takes it', () async {
    final keychain = _RefusingKeychain()..refuse = true;
    final mark = MemorySignedOutMark();
    final store = SecureTokenStore(override: keychain, signedOut: mark);
    await store.save(access: 'a2', refresh: 'r2');
    expect(await store.readAccess(), 'a2');
    expect(await store.readRefresh(), 'r2');
    keychain.refuse = false;
    await store.retryUnsaved();
    expect(await keychain.readRefresh(), 'r2');
    expect(await store.readRefresh(), 'r2');
    expect(mark.value, isFalse);
  });
}
