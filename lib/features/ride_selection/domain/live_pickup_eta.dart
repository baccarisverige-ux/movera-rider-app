import 'package:movera_rider/core/maps/geo_point.dart';

/// v0.18.203 (contract.json#livePickupEta; Fable live ETA step 4): one
/// category's reading in `GET /rider/pickup-eta`. [etaSeconds] null = no
/// figure (with [live]: measured just now, no free car).
class PickupEtaReading {
  const PickupEtaReading({
    required this.categoryId,
    required this.etaSeconds,
    required this.live,
    this.measuredAt,
  });

  final String categoryId;
  final int? etaSeconds;

  /// source == live (a live reading always has [measuredAt]).
  final bool live;
  final DateTime? measuredAt;
}

/// The whole answer. Times are the server's; the app never compares them
/// with the phone's wall clock (age = serverTime - measuredAt + the time
/// since the answer arrived, on a monotonic clock).
class PickupEtaAnswer {
  const PickupEtaAnswer({
    required this.serverTime,
    required this.pollAfter,
    required this.staleAfter,
    required this.readings,
  });

  final DateTime serverTime;
  final Duration pollAfter;
  final Duration staleAfter;
  final Map<String, PickupEtaReading> readings;

  /// The contract's floor and the app's ceiling for the next ask.
  static const minPoll = Duration(seconds: 5);
  static const maxPoll = Duration(seconds: 60);

  /// Parses the contract's PickupEtaAnswer; null when it is not one (a
  /// live entry without measuredAt, a negative eta and an unknown source are
  /// left out, so they never pulse).
  static PickupEtaAnswer? parse(Map<String, dynamic> json) {
    final serverTime = DateTime.tryParse('${json['serverTime']}');
    final poll = json['pollAfterSeconds'];
    final stale = json['staleAfterSeconds'];
    if (serverTime == null || poll is! num || stale is! num) return null;
    var pollAfter = Duration(milliseconds: (poll * 1000).round());
    if (pollAfter < minPoll) pollAfter = minPoll;
    if (pollAfter > maxPoll) pollAfter = maxPoll;
    final readings = <String, PickupEtaReading>{};
    final raw = json['categories'];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['categoryId'];
        final source = item['source'];
        final eta = item['etaSeconds'];
        if (id is! String || (source != 'live' && source != 'estimate')) {
          continue;
        }
        if (eta != null && (eta is! int || eta < 0)) continue;
        final measuredAt = DateTime.tryParse('${item['measuredAt']}');
        if (source == 'live' && measuredAt == null) continue;
        readings[id] = PickupEtaReading(
          categoryId: id,
          etaSeconds: eta as int?,
          live: source == 'live',
          measuredAt: measuredAt,
        );
      }
    }
    return PickupEtaAnswer(
      serverTime: serverTime,
      pollAfter: pollAfter,
      staleAfter: Duration(milliseconds: (stale * 1000).round()),
      readings: readings,
    );
  }
}

/// Where the poller asks (the API in the app, a fake in tests).
abstract interface class PickupEtaSource {
  Future<PickupEtaAnswer> at(GeoPoint pickup);
}
