import 'dart:async';

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/ride_check.dart';

/// The rider's answers of one closed Ride check that Movera has not
/// confirmed, kept in the check's own saved event (`payload['unsent']`).
class RideCheckUnsent {
  const RideCheckUnsent({
    required this.key,
    required this.at,
    this.answer,
    this.details,
    this.position,
    this.tried = false,
  });

  static const field = 'unsent';

  /// In the check's saved event: Movera has a report of this check, or asked
  /// it itself.
  static const knownField = 'known';

  static RideCheckUnsent? of(RideCheckEvent event) {
    final json = event.payload[field];
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['at']}');
    final key = json['key'];
    if (at == null || key is! String || key.isEmpty) return null;
    Map<String, dynamic>? map(Object? value) =>
        value is Map ? Map<String, dynamic>.from(value) : null;
    return RideCheckUnsent(
      key: key,
      at: at,
      answer: json['answer'] is String ? json['answer'] as String : null,
      details: map(json['details']),
      position: map(json['position']),
      tried: json['tried'] == true,
    );
  }

  /// The Idempotency-Key: the same, with the same body, until Movera has
  /// answered. It answers a used key with its first receipt, so a receipt
  /// that did not confirm the answers ends the key.
  final String key;

  /// When the rider answered.
  final DateTime at;
  final String? answer;
  final Map<String, dynamic>? details;
  final Map<String, dynamic>? position;

  /// Sent at least once: the body stays as it is.
  final bool tried;

  RideCheckUnsent copyWith({
    String? key,
    String? Function()? answer,
    Map<String, dynamic>? position,
    bool? tried,
  }) => RideCheckUnsent(
    key: key ?? this.key,
    at: at,
    answer: answer == null ? this.answer : answer(),
    details: details,
    position: position ?? this.position,
    tried: tried ?? this.tried,
  );

  Map<String, dynamic> toJson() => {
    'key': key,
    'at': at.toUtc().toIso8601String(),
    if (answer != null) 'answer': answer,
    if (details != null) 'details': details,
    if (position != null) 'position': position,
    if (tried) 'tried': true,
  };

  Map<String, dynamic> body(RideCheckEvent event) => {
    'checkId': event.eventId,
    'trigger': event.payload['trigger'],
    'at': at.toUtc().toIso8601String(),
    if (answer != null) 'answer': answer,
    if (position != null) 'position': position,
    if (details != null) 'details': details,
  };
}

/// Sends the kept answers until Movera confirms them, the way a kept SOS is
/// ([SosSender]): when the app opens, when it is online again and after the
/// same growing pauses. Only the server's refusal ends it, as when the trip's
/// time for Ride checks is over (`completedWithinMinutes`, 409).
class RideCheckResend {
  RideCheckResend({
    required this.reporter,
    required this.clock,
    required this.read,
    required this.write,
  });

  final RideCheckReporter reporter;
  final DateTime Function() clock;

  /// The checks with unsent answers, in the order they were answered.
  final Future<List<RideCheckEvent>> Function() read;

  /// Keeps [unsent] on the check (null: nothing left to send); `stored`
  /// when the server confirmed the details, `known` once it has the check.
  final Future<void> Function(
    String checkId,
    RideCheckUnsent? unsent, {
    bool stored,
    bool known,
  })
  write;

  final Map<String, Future<RideCheckReportReceipt?>> _sending = {};
  final Map<String, Future<void>> _alarms = {};
  Future<void>? _running;
  Timer? _timer;
  int _tries = 0;
  bool _ended = false;

  bool get ended => _ended;

  /// The rider's data leaves the phone: nothing is sent or written any more.
  void end() {
    _ended = true;
    _timer?.cancel();
  }

  /// The card's own send for [checkId]: its last answers go after it.
  void follow(String checkId, Future<Object?> send) {
    late final Future<void> done;
    done = send.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_alarms[checkId], done)) _alarms.remove(checkId);
    });
    _alarms[checkId] = done;
  }

  /// Sends what is kept for [checkId] now. Throws when it did not arrive;
  /// it is then sent again later.
  Future<RideCheckReportReceipt?> sendNow(String checkId) async {
    try {
      return await _send(checkId, first: true);
    } finally {
      if (!_ended) _plan(await read());
    }
  }

  /// Sends everything that is due. A second call while one runs joins it.
  Future<void> run() => _running ??= _run().whenComplete(() => _running = null);

  Future<void> _run() async {
    _timer?.cancel();
    var reached = true;
    for (final event in await read()) {
      if (_ended) return;
      try {
        await _send(event.eventId);
      } on ApiError catch (error) {
        if (error.statusCode == null) reached = false;
      } on Exception {
        reached = false;
      }
      // No connection: the later answers do not go before this one.
      if (!reached) break;
    }
    if (!_ended) _plan(await read());
  }

  void _plan(List<RideCheckEvent> kept) {
    _timer?.cancel();
    if (_ended || kept.isEmpty) {
      _tries = 0;
      return;
    }
    final last = SosSender.backgroundDelays.length - 1;
    final pause = SosSender.backgroundDelays[_tries < last ? _tries : last];
    _tries++;
    _timer = Timer(pause, () => unawaited(run()));
  }

  Future<RideCheckReportReceipt?> _send(String checkId, {bool first = false}) {
    final running = _sending[checkId];
    if (running != null) return running;
    late final Future<RideCheckReportReceipt?> send;
    send = _sendOne(checkId, first: first).whenComplete(() {
      _sending.remove(checkId);
    });
    return _sending[checkId] = send;
  }

  Future<RideCheckReportReceipt?> _sendOne(
    String checkId, {
    required bool first,
  }) async {
    await _alarms[checkId];
    final event = (await read())
        .where((event) => event.eventId == checkId)
        .firstOrNull;
    if (event == null || _ended) return null;
    var unsent = RideCheckUnsent.of(event)!;
    // An SOS this old raises no alarm any more, nor does this: only what the
    // rider said still goes, and only to a check Movera knows. It would take
    // a report without an answer for a card shown just now.
    final lateAlarm =
        unsent.answer == RideCheckWireAnswer.needHelp.wire &&
        clock().difference(unsent.at) > SosSender.maxAge;
    final known = event.payload[RideCheckUnsent.knownField] == true;
    if (lateAlarm && (unsent.details == null || !known)) {
      _log('given_up', checkId);
      await write(checkId, null);
      return null;
    }
    if (lateAlarm) unsent = _detailsOnly(unsent);
    if (!unsent.tried) {
      unsent = unsent.copyWith(
        tried: true,
        // Where the rider is when they answer, not where a later send is.
        position: first ? (await reporter.position())?.toJson() : null,
      );
    }
    await write(checkId, unsent);
    if (_ended) return null;
    final RideCheckReportReceipt? receipt;
    try {
      receipt = await reporter.post(
        event.rideId,
        checkId,
        unsent.body(event),
        key: unsent.key,
        quickTries: first,
      );
    } on ApiError catch (error) {
      if (!_keepTrying(error)) {
        _log('refused', checkId, error.code);
        await write(checkId, null);
      }
      rethrow;
    }
    if (receipt == null) {
      _log('refused', checkId, 'trip_over');
      await write(checkId, null);
    } else if (receipt.detailsStored) {
      await write(checkId, null, stored: true);
    } else if (unsent.details == null || receipt.detailsRefused) {
      await write(checkId, null);
    } else {
      var next = unsent.copyWith(key: newIdempotencyKey('ride-check'));
      if (next.answer == RideCheckWireAnswer.needHelp.wire) {
        next = _detailsOnly(next);
      }
      await write(checkId, next, known: true);
    }
    return receipt;
  }

  /// The alarm is with Movera already, or too old to be raised: only what
  /// the rider said still goes. A report without an answer changes none and
  /// raises nothing. Another body, so another key.
  static RideCheckUnsent _detailsOnly(RideCheckUnsent unsent) =>
      unsent.copyWith(key: newIdempotencyKey('ride-check'), answer: () => null);

  static void _log(String what, String checkId, [String? code]) =>
      AppLog.warning(
        'safety.ridecheck.unsent_$what',
        extra: {'checkId': checkId, 'code': ?code},
      );

  /// Not given up on: network or server trouble, or a sign-in to renew.
  static bool _keepTrying(ApiError error) {
    final status = error.statusCode;
    return error.isRetryable ||
        status == null ||
        status == 401 ||
        status == 408 ||
        status == 429 ||
        status >= 500;
  }
}

/// What the store keeps for a closed check: null when the server has all of
/// it, or for a check of an older app.
RideCheckUnsent newRideCheckUnsent({
  required DateTime at,
  required bool alert,
  required Map<String, dynamic>? details,
}) => RideCheckUnsent(
  key: newIdempotencyKey('ride-check'),
  at: at,
  answer: (alert ? RideCheckWireAnswer.needHelp : RideCheckWireAnswer.ok).wire,
  details: details,
);
