/// W3 (Fable S1-S3): the bookkeeping of Choose a ride's Apple Pay / Google
/// Pay check. Each check gets a generation; only the newest may set Stripe's
/// key or the row. It remembers the zone asked for, so a zone change (or a
/// moved pickup in another zone) asks again.
class PlatformPayCheck {
  int _generation = 0;
  String? _zoneId;

  /// The zone of the newest check, null before any.
  String? get zoneId => _zoneId;

  /// Starts a check for [zoneId]; returns its generation.
  int start(String zoneId) {
    _zoneId = zoneId;
    return ++_generation;
  }

  /// Whether [generation] is still the newest check.
  bool isCurrent(int generation) => generation == _generation;

  /// Whether [zoneId] differs from the zone last asked for.
  bool zoneChanged(String zoneId) => _zoneId != zoneId;

  /// The zone config failed or came back empty: every running check is
  /// dropped and the next zone load asks again (once per load, no loop).
  void reset() {
    _generation++;
    _zoneId = null;
  }
}
