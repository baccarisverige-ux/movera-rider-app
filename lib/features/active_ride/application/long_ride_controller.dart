import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/api/rider_error_kind.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/logging/app_log.dart';

/// What the rider tapped on the longer-ride question.
enum LongRideChoice {
  accept('accept'),
  goOn('continue'),
  end(null);

  const LongRideChoice(this.wire);

  /// `answer` of POST /trips/{tripId}/long-ride/answer; null: another call.
  final String? wire;
}

/// Why the last tap did nothing: the question stays and can be answered.
enum LongRideTrouble { offline, server }

/// What the rider is told once the question is over (null: nothing).
enum LongRideNews { accepted, bankSaidNo, closed }

/// The question "Your ride is taking longer than expected" of one trip
/// (contract 0.18.244 longRide, plan job 21).
///
/// The server decides everything. An answer is sent when the rider taps and
/// never kept for later: with no connection the question stays. When it is
/// not known whether an answer arrived, the trip is read and what the
/// server has is what the rider is told.
class LongRideController extends ChangeNotifier {
  LongRideController({
    required ApiClient api,
    required this.tripId,
    void Function(Object? response)? observe,
  }) : _api = api,
       _observe = observe;

  final ApiClient _api;
  final String tripId;
  final void Function(Object? response)? _observe;

  TripLongRide? get question => _question;
  TripLongRide? _question;

  /// The tap that is on its way: every button waits for it.
  LongRideChoice? get busy => _busy;
  LongRideChoice? _busy;

  LongRideTrouble? get trouble => _trouble;
  LongRideTrouble? _trouble;

  bool get isOpen => _question?.isOpen ?? false;
  bool _disposed = false;

  /// The newest `longRide` of the trip. A read that left before the answer
  /// can come after it: an answered question never opens again.
  void take(TripLongRide? next) {
    final known = _question;
    if (next == null) return;
    if (known != null && known.askId == next.askId) {
      if (!known.isOpen && next.isOpen) return;
      // A route change after an Accept moves the highest price.
      final moved =
          known.state == TripLongRide.accepted &&
          known.maxPrice != next.maxPrice;
      if (known.state == next.state && !moved) return;
    }
    _question = next;
    _changed();
  }

  void clearTrouble() {
    if (_trouble == null) return;
    _trouble = null;
    _changed();
  }

  /// Sends [choice] (accept or go on) once. The question is over when
  /// [isOpen] is false afterwards; the news is what to tell the rider.
  Future<LongRideNews?> answer(LongRideChoice choice) async {
    final asked = _question;
    final wire = choice.wire;
    if (_busy != null || asked == null || !asked.isOpen || wire == null) {
      return null;
    }
    begin(choice);
    LongRideTrouble? trouble;
    try {
      final response = await _api.post(
        '/api/v1/trips/${Uri.encodeComponent(tripId)}/long-ride/answer',
        body: {'askId': asked.askId, 'answer': wire},
        // One key per question and answer: the same answer sent again
        // after a lost connection is the same request for the server.
        idempotencyKey: stableIdempotencyKey(
          'long-ride',
          '$tripId:${asked.askId}:$wire',
        ),
      );
      _observe?.call(response);
      take(_fromTrip(response));
      if (isOpen) await _read();
    } catch (error) {
      AppLog.warning(
        'ride.long_ride.answer_failed',
        extra: {'rideId': tripId, 'answer': wire, 'error': '$error'},
      );
      final status = error is ApiError ? error.statusCode : null;
      if (status == 402) {
        // The bank refused the extra hold: the agreed price stays and the
        // rider is not asked again.
        take(_withState(asked, TripLongRide.declined));
      } else {
        final read = await _read();
        // 409 long_ride_not_open, and the trip says nothing else.
        if (isOpen &&
            read &&
            error is ApiError &&
            error.detail == 'long_ride_not_open') {
          take(_withState(asked, TripLongRide.closed));
        }
      }
      trouble = riderErrorKind(error) == RiderErrorKind.offline
          ? LongRideTrouble.offline
          : LongRideTrouble.server;
    }
    if (isOpen) {
      finish(trouble ?? LongRideTrouble.server);
      return null;
    }
    finish(null);
    return newsAfter(choice);
  }

  /// What the state says to a rider who tapped [choice] (null: who did not
  /// tap here, for example on another phone).
  LongRideNews? newsAfter(LongRideChoice? choice) => switch (_question?.state) {
    TripLongRide.accepted => LongRideNews.accepted,
    TripLongRide.declined => LongRideNews.bankSaidNo,
    TripLongRide.continued =>
      choice == LongRideChoice.accept ? LongRideNews.closed : null,
    TripLongRide.closed => choice == null ? null : LongRideNews.closed,
    _ => null,
  };

  void begin(LongRideChoice choice) {
    _busy = choice;
    _trouble = null;
    _changed();
  }

  void finish(LongRideTrouble? trouble) {
    _busy = null;
    _trouble = trouble;
    _changed();
  }

  /// Reads the trip; false when it could not be read.
  Future<bool> _read() async {
    try {
      final response = await _api.get(_api.tripPath(tripId));
      _observe?.call(response);
      take(_fromTrip(response));
      return true;
    } catch (error) {
      AppLog.warning(
        'ride.long_ride.read_failed',
        extra: {'rideId': tripId, 'error': '$error'},
      );
      return false;
    }
  }

  static TripLongRide? _fromTrip(Map<String, dynamic> response) {
    final trip = response['projection'] ?? response['ride'] ?? response;
    return trip is Map ? TripLongRide.fromWire(trip[longRideKey]) : null;
  }

  static TripLongRide _withState(TripLongRide asked, String state) =>
      TripLongRide(
        askId: asked.askId,
        state: state,
        agreedPrice: asked.agreedPrice,
        maxPrice: asked.maxPrice,
        askedAt: asked.askedAt,
        reasons: asked.reasons,
      );

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
