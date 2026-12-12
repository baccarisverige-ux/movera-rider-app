/// Tokens never go in SharedPreferences, URLs, logs, or git.
abstract class TokenStore {
  Future<void> save({required String access, required String refresh});
  Future<String?> readAccess();
  Future<String?> readRefresh();
  Future<void> clear();
}

class MemoryTokenStore implements TokenStore {
  String? _access;
  String? _refresh;

  @override
  Future<void> save({required String access, required String refresh}) async {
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

/// RIDER-KEYCHAIN (2026-12-12): a store that can tell "no session" from "the
/// session cannot be read right now" (the iOS Keychain before the first
/// unlock after a restart). An unreadable store is never a sign-out: no
/// tokens are cleared, no Sign in is shown for it, nothing is dropped.
abstract interface class TokenReadability {
  /// True after a read that could not reach the store, until one that can.
  bool get unreadable;
}

/// Whether [tokens] last failed to read (see [TokenReadability]).
bool tokensUnreadable(TokenStore? tokens) {
  final store = tokens;
  return store is TokenReadability && (store as TokenReadability).unreadable;
}
