import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_selection/data/pickup_eta_repository.dart';
import 'package:movera_rider/features/ride_selection/domain/live_pickup_eta.dart';

/// What a Choose-your-ride tile shows from the live ETA. [minutes] null =
/// live, no free car right now (today's no-ETA text, no pill).
@immutable
class LiveEtaView {
  const LiveEtaView({required this.minutes, required this.live});
  final int? minutes;

  /// The reading is live and younger than staleAfterSeconds: the dot pulses.
  final bool live;
}

/// Fable live ETA step 4 (display rule, no flip-flop): the shown minute
/// changes at once on a jump of 2 minutes or more, or when the same new
/// value comes in 2 answers in a row; otherwise it stays. The first value
/// follows the same rule against [baseline] (the quote's minute).
class LiveEtaMinutes {
  int? shown;
  int? _pending;

  int apply(int next, {int? baseline}) {
    final current = shown ?? baseline;
    if (current == null || next == current || (next - current).abs() >= 2) {
      _pending = null;
      return shown = next;
    }
    if (_pending == next) {
      _pending = null;
      return shown = next;
    }
    _pending = next;
    return shown = current;
  }

  void reset() {
    shown = null;
    _pending = null;
  }
}

/// v0.18.204 (contract.json#livePickupEta.app; Fable live ETA step 4): asks
/// `GET /rider/pickup-eta` while Choose your ride is the visible route, the
/// app is in front, the zone's features.livePickupEta is on and a pickup is
/// known. One request at a time; a pickup change drops a late answer; the
/// next ask follows the answer's pollAfterSeconds (5-60 s); 5 minutes with
/// no touch stops it; a 429 waits Retry-After; other failures back off
/// (doubling to 60 s) and the tiles show the quote's static pill. It never
/// touches the quote, its price or what a booking sends.
class LiveEtaPoller extends ChangeNotifier {
  LiveEtaPoller({
    required PickupEtaSource source,
    Duration Function()? elapsed,
    this.quoteMinutes,
  }) : _source = source,
       _elapsed = elapsed ?? debugElapsed ?? _stopwatch();

  /// Tests: the monotonic clock a screen's poller uses (the widget-test
  /// clock); null in the app (a Stopwatch).
  @visibleForTesting
  static Duration Function()? debugElapsed;

  static Duration Function() _stopwatch() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  /// The server's `GET /rider/pickup-eta` (contract.json#livePickupEta).
  static PickupEtaSource apiSource(ApiClient api) => PickupEtaRepository(api);

  static const idleLimit = Duration(minutes: 5);
  static const firstBackoff = Duration(seconds: 5);
  static const maxBackoff = Duration(seconds: 60);
  static const defaultRetryAfter = Duration(seconds: 30);

  final PickupEtaSource _source;

  /// A monotonic clock (never the wall clock): the age of a reading.
  final Duration Function() _elapsed;

  /// The quote's minute per category: the first live value's baseline.
  final int? Function(String categoryId)? quoteMinutes;

  bool _enabled = false;
  bool _visible = false;
  bool _idle = false;
  bool _disposed = false;
  bool _inFlight = false;
  GeoPoint? _point;
  int _generation = 0;
  int _failures = 0;
  Timer? _next;
  Timer? _idleTimer;
  Timer? _staleTimer;
  PickupEtaAnswer? _answer;
  Duration _answerAt = Duration.zero;
  final Map<String, LiveEtaMinutes> _minutes = {};

  /// Requests sent (for tests and the debug log).
  int requests = 0;

  bool get _active => _enabled && _visible && !_idle && _point != null;

  /// Whether the last attempt failed (the tiles show the static pill).
  bool get failing => _failures > 0;

  /// Called on every relevant change (build, route, lifecycle, pickup).
  void sync({
    required bool enabled,
    required bool visible,
    required GeoPoint? pickup,
  }) {
    if (_disposed) return;
    final wasActive = _active;
    final moved = pickup != null && !_same(pickup, _point);
    // Coming back to the screen (uncovered, app in front) counts as a touch.
    if (visible && !_visible) _idle = false;
    _enabled = enabled;
    _visible = visible;
    if (moved) {
      _point = pickup;
      _generation++;
      _clearAnswer();
    }
    if (!_active) {
      _stop();
      return;
    }
    _armIdle(restart: !wasActive);
    if (!wasActive || moved) _fetchNow();
  }

  /// Any touch on the screen: restarts the 5-minute limit; after it ran out
  /// the poller asks again at once.
  void touch() {
    if (_disposed) return;
    final wasIdle = _idle;
    _idle = false;
    if (!_active) return;
    _armIdle(restart: true);
    if (wasIdle) _fetchNow();
  }

  bool _same(GeoPoint a, GeoPoint? b) =>
      b != null && a.latitude == b.latitude && a.longitude == b.longitude;

  void _armIdle({required bool restart}) {
    if (!restart && _idleTimer != null) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(idleLimit, () {
      _idleTimer = null;
      _idle = true;
      _stop();
      notifyListeners();
    });
  }

  void _stop() {
    _next?.cancel();
    _next = null;
    if (!_enabled || !_visible) {
      _idleTimer?.cancel();
      _idleTimer = null;
    }
  }

  void _clearAnswer() {
    _answer = null;
    _failures = 0;
    for (final m in _minutes.values) {
      m.reset();
    }
    _staleTimer?.cancel();
    _staleTimer = null;
    notifyListeners();
  }

  void _fetchNow() {
    _next?.cancel();
    _next = null;
    unawaited(_fetch());
  }

  void _schedule(Duration wait) {
    _next?.cancel();
    _next = _active ? Timer(wait, () => unawaited(_fetch())) : null;
  }

  Future<void> _fetch() async {
    final point = _point;
    if (_inFlight || !_active || _disposed || point == null) return;
    _inFlight = true;
    requests++;
    final generation = _generation;
    Duration? wait;
    try {
      final answer = await _source.at(point);
      if (_disposed) return;
      if (generation == _generation) {
        _apply(answer);
        _failures = 0;
        wait = answer.pollAfter;
      }
    } on ApiError catch (error) {
      if (_disposed) return;
      if (generation == _generation) {
        wait = error.statusCode == 429
            ? error.retryAfter ?? defaultRetryAfter
            : _fail();
      }
    } catch (_) {
      if (_disposed) return;
      if (generation == _generation) wait = _fail();
    } finally {
      _inFlight = false;
    }
    if (_disposed) return;
    // Fable final read, fix 1: a pickup that moved during the request (an
    // answer or a failure, every exit) is asked at once; the old answer or
    // failure is dropped.
    if (generation != _generation) {
      if (_active) _fetchNow();
      return;
    }
    _schedule(wait!);
  }

  Duration _fail() {
    _failures++;
    notifyListeners();
    var wait = firstBackoff * (1 << (_failures - 1).clamp(0, 6));
    if (wait > maxBackoff) wait = maxBackoff;
    return wait;
  }

  void _apply(PickupEtaAnswer answer) {
    _answer = answer;
    _answerAt = _elapsed();
    for (final reading in answer.readings.values) {
      final eta = reading.etaSeconds;
      final m = _minutes.putIfAbsent(reading.categoryId, LiveEtaMinutes.new);
      if (eta == null) {
        m.reset();
        continue;
      }
      m.apply(
        RideQuote.minutesOf(eta),
        baseline: quoteMinutes?.call(reading.categoryId),
      );
    }
    _armStale();
    notifyListeners();
  }

  /// The age of a live reading: server time between measuring and answering,
  /// plus the monotonic time since the answer arrived.
  Duration? ageOf(String categoryId) {
    final answer = _answer;
    final reading = answer?.readings[categoryId];
    final measuredAt = reading?.measuredAt;
    if (answer == null || reading == null || measuredAt == null) return null;
    return answer.serverTime.difference(measuredAt) + (_elapsed() - _answerAt);
  }

  bool _fresh(String categoryId) {
    final answer = _answer;
    final reading = answer?.readings[categoryId];
    final age = ageOf(categoryId);
    return answer != null &&
        reading != null &&
        reading.live &&
        age != null &&
        age <= answer.staleAfter;
  }

  /// A timer that turns live off at the exact moment the youngest live
  /// reading becomes stale (then the next one, and so on).
  void _armStale() {
    _staleTimer?.cancel();
    _staleTimer = null;
    final answer = _answer;
    if (answer == null) return;
    Duration? soonest;
    for (final id in answer.readings.keys) {
      if (!_fresh(id)) continue;
      final left =
          answer.staleAfter - ageOf(id)! + const Duration(microseconds: 1);
      if (soonest == null || left < soonest) soonest = left;
    }
    if (soonest == null) return;
    _staleTimer = Timer(soonest, () {
      _staleTimer = null;
      _armStale();
      notifyListeners();
    });
  }

  /// What [categoryId]'s tile shows, or null: the quote's static pill as
  /// today (feature off, no answer yet, a failure, no reading, an estimate
  /// without a figure).
  LiveEtaView? viewFor(String categoryId) {
    if (!_enabled || failing) return null;
    final reading = _answer?.readings[categoryId];
    if (reading == null) return null;
    if (reading.etaSeconds == null) {
      return reading.live
          ? const LiveEtaView(minutes: null, live: false)
          : null;
    }
    final shown = _minutes[categoryId]?.shown;
    if (shown == null) return null;
    final fresh = _fresh(categoryId);
    // Fable final read, fix 2: a stale reading is shown only while the
    // poller is still asking; once it stopped (idle, covered, background)
    // the tile goes back to the quote's minutes and the static pill.
    if (!fresh && !_active) return null;
    return LiveEtaView(minutes: shown, live: fresh);
  }

  /// Whether any tile is live now (the one pulse animation runs only then).
  bool get anyLive {
    final answer = _answer;
    if (answer == null || !_enabled || failing) return false;
    return answer.readings.keys.any(_fresh);
  }

  @visibleForTesting
  bool get hasTimers =>
      _next != null || _idleTimer != null || _staleTimer != null;

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    _idleTimer?.cancel();
    _staleTimer?.cancel();
    _next = _idleTimer = _staleTimer = null;
    super.dispose();
  }
}
