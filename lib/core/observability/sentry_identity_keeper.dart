/// RIDER-KEYCHAIN (2026-12-12): the internal id Sentry gets, read from the
/// access token each minute, on return to the front and at send time. While
/// the session cannot be read (iOS, before the first unlock after a
/// restart) the last id read is kept, so events from that window still
/// carry the rider. A readable store with no session (signed out) clears it.
class SentryIdentityKeeper {
  SentryIdentityKeeper({required this.readId, required this.unreadable});

  final Future<String?> Function() readId;
  final bool Function() unreadable;
  String? _last;

  Future<String?> call() async {
    final id = await readId();
    if (id != null) return _last = id;
    if (unreadable()) return _last;
    return _last = null;
  }
}
