/// W3 (Fable S1-S3): the bookkeeping of Choose a ride's Apple Pay / Google
/// Pay check. Each check gets a generation; only the newest may set Stripe's
/// key or the row. It remembers the zone asked for, so a zone change (or a
/// moved pickup in another zone) asks again.
class PlatformPayCheck {
  int _generation = 0;
  String? _zoneId;
  bool _done = false;
  bool _ready = false;

  /// F1: true while the Apple Pay / Google Pay sheet is open; no check may
  /// then set Stripe's key, and a check that ends meanwhile is dropped.
  bool sheetOpen = false;

  /// The zone of the newest check, null before any.
  String? get zoneId => _zoneId;

  /// Starts a check for [zoneId]; returns its generation.
  int start(String zoneId) {
    _zoneId = zoneId;
    _done = false;
    _ready = false;
    return ++_generation;
  }

  /// F1: the newest check ([generation]) ended with [ready].
  void finish(int generation, bool ready) {
    if (!isCurrent(generation)) return;
    _done = true;
    _ready = ready;
  }

  /// F1: whether the newest check has finished, was for [zoneId] and said
  /// ready (the sheet may open).
  bool readyFor(String zoneId) => _done && _zoneId == zoneId && _ready;

  /// F1: whether [generation] may still set Stripe's key.
  bool mayConfigureStripe(int generation) =>
      isCurrent(generation) && !sheetOpen;

  /// Whether [generation] is still the newest check.
  bool isCurrent(int generation) => generation == _generation;

  /// Whether [zoneId] differs from the zone last asked for.
  bool zoneChanged(String zoneId) => _zoneId != zoneId;

  /// The zone config failed or came back empty: every running check is
  /// dropped and the next zone load asks again (once per load, no loop).
  void reset() {
    _generation++;
    _zoneId = null;
    _done = false;
    _ready = false;
  }
}
