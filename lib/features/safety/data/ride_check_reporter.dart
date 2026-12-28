import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/ride_check_trigger.dart';

/// The rider's answer on the wire (contract v0.12.0 §22).
enum RideCheckWireAnswer {
  ok('ok'),
  needHelp('need_help');

  const RideCheckWireAnswer(this.wire);
  final String wire;
}

/// `RideCheckReceipt` from movera-server.
class RideCheckReportReceipt {
  const RideCheckReportReceipt({
    required this.checkId,
    this.answer,
    this.incidentId,
    this.detailsStored = false,
    this.detailsRefused = false,
  });

  factory RideCheckReportReceipt.fromJson(
    Map<String, dynamic> json,
    String checkId, {
    bool detailsRefused = false,
  }) => RideCheckReportReceipt(
    checkId: json['checkId'] as String? ?? checkId,
    answer: json['answer'] as String?,
    incidentId: json['incidentId'] as String?,
    detailsStored: json['detailsStored'] == true,
    detailsRefused: detailsRefused,
  );

  final String checkId;
  final String? answer;
  final String? incidentId;

  /// The server kept the check's `details`; absent on an older server.
  final bool detailsStored;

  /// The server took the report only without its `details`.
  final bool detailsRefused;
}

/// Contract v0.12.0 §22: `POST /rider/trips/{tripId}/ride-check`. The app
/// reports a check once when the card shows (no answer; Movera's 2-minute
/// clock starts) and once with the answer. One Idempotency-Key per report,
/// kept for every retry. The answer carries what the rider said as `details`
/// (contract 0.18.285); a server that refuses them gets the report without.
class RideCheckReporter {
  RideCheckReporter(
    this._api, {
    Future<void> Function(Duration)? sleep,
    Future<SosPosition?> Function()? locate,
  }) : _sleep = sleep ?? Future<void>.delayed,
       _locate = locate ?? lastSosPosition;

  final ApiClient _api;
  final Future<void> Function(Duration) _sleep;
  final Future<SosPosition?> Function() _locate;

  static const retryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  /// The receipt, or null when the trip no longer takes checks (409).
  /// Throws the last error when every try failed.
  Future<RideCheckReportReceipt?> report({
    required String tripId,
    required String checkId,
    required RideCheckTrigger trigger,
    required DateTime at,
    RideCheckWireAnswer? answer,
    Map<String, dynamic>? details,
  }) async {
    final position = await this.position();
    return post(tripId, checkId, {
      'checkId': checkId,
      'trigger': trigger.wire,
      'at': at.toUtc().toIso8601String(),
      if (answer != null) 'answer': answer.wire,
      if (position != null) 'position': position.toJson(),
      if (details != null) 'details': details,
    }, key: newIdempotencyKey('ride-check'));
  }

  /// The phone's last position, when it has one.
  Future<SosPosition?> position() async {
    try {
      return await _locate();
    } catch (_) {
      return null;
    }
  }

  /// Sends [report] with [key], as [RideCheckReporter.report] says; without [quickTries]
  /// only once.
  Future<RideCheckReportReceipt?> post(
    String tripId,
    String checkId,
    Map<String, dynamic> report, {
    required String key,
    bool quickTries = true,
  }) async {
    final body = {...report};
    var refused = false;
    final tries = quickTries ? retryDelays.length : 0;
    final path =
        '/api/v1/rider/trips/${Uri.encodeComponent(tripId)}/ride-check';
    for (var attempt = 0; ; attempt++) {
      try {
        final json = await _api.post(path, body: body, idempotencyKey: key);
        return RideCheckReportReceipt.fromJson(
          json,
          checkId,
          detailsRefused: refused,
        );
      } on ApiError catch (error) {
        if (error.statusCode == 409 || error.code == 'invalid_transition') {
          return null;
        }
        // Refused with the details: the same report at once without them, so
        // the answer is never lost. Another body, so another key.
        if (error.statusCode == 400 &&
            body['answer'] != null &&
            body.remove('details') != null) {
          refused = true;
          key = newIdempotencyKey('ride-check');
          attempt = -1;
          continue;
        }
        if (!_retryable(error) || attempt >= tries) rethrow;
        await _sleep(retryDelays[attempt]);
      } on Exception {
        if (attempt >= tries) rethrow;
        await _sleep(retryDelays[attempt]);
      }
    }
  }

  static bool _retryable(ApiError error) =>
      error.code == 'NETWORK' ||
      error.code == 'TIMEOUT' ||
      error.code == 'rate_limited' ||
      error.code == 'unavailable' ||
      (error.statusCode != null && error.statusCode! >= 500);
}
