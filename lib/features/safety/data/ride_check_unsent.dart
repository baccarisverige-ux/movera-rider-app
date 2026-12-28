import 'dart:async';

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/safety/data/ride_check_reporter.dart';
import 'package:movera_rider/features/safety/data/ride_check_shown.dart';
import 'package:movera_rider/features/safety/data/sos_sender.dart';
import 'package:movera_rider/features/safety/domain/ride_check.dart';

/// One report of a Ride check that Movera has not confirmed, kept in a saved
/// event (`payload['unsent']`): the rider's alarm or last answers, in the
/// check itself, or that the card is shown ([RideCheckShownKept]).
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

  /// [event] with this kept on it.
  RideCheckEvent on(RideCheckEvent event) =>
      event.copyWith(payload: {...event.payload, field: toJson()});

  /// [event] with nothing left to send.
  static RideCheckEvent off(RideCheckEvent event) =>
      event.copyWith(payload: {...event.payload}..remove(field));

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

  /// What is unsent by its id.
  final Future<List<({String id, RideCheckEvent event})>> Function() read;

  /// Keeps [unsent] at `id` (null: nothing left to send); `stored` when the
  /// server confirmed the details, `known` once it has the check. Does not
  /// touch another one than `held`, by its key.
  final Future<void> Function(
    String id,
    RideCheckUnsent? unsent, {
    required String held,
    bool stored,
    bool known,
  })
  write;

  final Map<String, Future<RideCheckReportReceipt?>> _sending = {};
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

  /// Sends what is kept at [id] now. Throws when it did not arrive; it is
  /// then sent again later.
  Future<RideCheckReportReceipt?> sendNow(String id) async {
    _tries = 0;
    try {
      // One after the other. What is on its way may be this one, or an older
      // one that it replaced on the phone.
      final running = _sending[id];
      if (running != null) {
        try {
          final receipt = await running;
          if (!await _has(id)) return receipt;
        } catch (_) {
          if (!await _has(id)) rethrow;
        }
      }
      return await _send(id, first: true);
    } finally {
      if (!_ended) _plan(await read());
    }
  }

  Future<bool> _has(String id) async =>
      (await read()).any((kept) => kept.id == id);

  /// Sends everything that is due. A second call while one runs joins it.
  Future<void> run() => _running ??= _run().whenComplete(() => _running = null);

  Future<void> _run() async {
    _timer?.cancel();
    var reached = true;
    // The oldest first.
    final all = (await read())
      ..sort(
        (a, b) => RideCheckUnsent.of(
          a.event,
        )!.at.compareTo(RideCheckUnsent.of(b.event)!.at),
      );
    for (final kept in all) {
      if (_ended) return;
      try {
        await _send(kept.id);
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

  void _plan(List<Object> kept) {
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

  Future<RideCheckReportReceipt?> _send(String id, {bool first = false}) {
    final running = _sending[id];
    if (running != null) return running;
    late final Future<RideCheckReportReceipt?> send;
    send = _sendOne(id, first: first).whenComplete(() {
      _sending.remove(id);
    });
    return _sending[id] = send;
  }

  Future<RideCheckReportReceipt?> _sendOne(
    String id, {
    required bool first,
  }) async {
    final event = (await read())
        .where((kept) => kept.id == id)
        .firstOrNull
        ?.event;
    if (event == null || _ended) return null;
    final checkId = event.eventId;
    var unsent = RideCheckUnsent.of(event)!;
    // What the phone holds of this one: a newer one is never written over.
    var held = unsent.key;
    Future<void> keep(
      RideCheckUnsent? next, {
      bool stored = false,
      bool known = false,
    }) async {
      await write(id, next, held: held, stored: stored, known: known);
      if (next != null) held = next.key;
    }

    // An SOS this old raises no alarm any more, nor does this: only what the
    // rider said still goes, and only to a check Movera knows. It would take
    // a report without an answer for a card shown just now, and so would it
    // a late report that the card is shown.
    final opensCase =
        unsent.answer == RideCheckWireAnswer.needHelp.wire ||
        (unsent.answer == null && unsent.details == null);
    final late = opensCase && clock().difference(unsent.at) > SosSender.maxAge;
    final known = event.payload[RideCheckUnsent.knownField] == true;
    if (late && (unsent.details == null || !known)) {
      _log('given_up', checkId);
      await keep(null);
      return null;
    }
    if (late) unsent = _detailsOnly(unsent);
    if (!unsent.tried) {
      unsent = unsent.copyWith(
        tried: true,
        // Where the rider is when they answer, not where a later send is.
        position: first ? (await reporter.position())?.toJson() : null,
      );
    }
    await keep(unsent);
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
        await keep(null);
      }
      rethrow;
    }
    if (receipt == null) {
      _log('refused', checkId, 'trip_over');
      await keep(null);
    } else if (receipt.detailsStored) {
      await keep(null, stored: true, known: true);
    } else if (unsent.details == null ||
        receipt.detailsRefused ||
        // The alarm of an open card: Done sends the details again.
        event.status != RideCheckStatus.resolved) {
      await keep(null, known: true);
    } else {
      var next = unsent.copyWith(key: newIdempotencyKey('ride-check'));
      if (next.answer == RideCheckWireAnswer.needHelp.wire) {
        next = _detailsOnly(next);
      }
      await keep(next, known: true);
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

/// What is kept until the server has it: the alarm or the answers of a closed
/// check ([answer] and [details]), or that the card is shown (neither).
RideCheckUnsent newRideCheckUnsent({
  required DateTime at,
  RideCheckWireAnswer? answer,
  Map<String, dynamic>? details,
}) => RideCheckUnsent(
  key: newIdempotencyKey('ride-check'),
  at: at,
  answer: answer?.wire,
  details: details,
);
