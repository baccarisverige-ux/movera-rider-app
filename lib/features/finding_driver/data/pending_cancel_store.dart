import 'dart:async';
import 'dart:convert';

import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/idempotency.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/cancel_reasons.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/ride_status.dart';
import 'package:movera_rider/core/contracts/trip_status.dart';
import 'package:movera_rider/core/contracts/trip_transitions.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';

/// A ride cancellation the server never acknowledged.
///
/// Finding and Waiting/in-trip both write the intent here and ask the backend
/// first. When the backend call keeps failing (offline, a dropped connection) the request must
/// not just vanish when the process exits — a later session, or the next
/// reconnect, needs to find it and try again.
///
/// D-020: every entry carries the one idempotency key minted for it, so a
/// retry after a relaunch is recognisably the same request to the server
/// instead of a brand-new cancel each launch.
class PendingCancel {
  const PendingCancel({
    required this.rideId,
    this.reasonId,
    this.idempotencyKey,
    this.command = PendingCancelCommand.cancel,
    this.expectedVersion,
    this.whileSearching = false,
    this.feeShown,
  });

  final String rideId;
  final String? reasonId;

  /// Null only for entries written by builds before D-020; the flush mints
  /// and persists one the first time it sees such an entry.
  final String? idempotencyKey;

  /// The rider command this entry stands for (RC-02): `cancel` before
  /// boarding, `end-early` once on board. Entries written before the field
  /// existed were all `cancel`.
  final PendingCancelCommand command;

  /// R-O2: the trip version the rider's screen showed when they tapped
  /// (`expectedVersion`). Null when none was known, and for entries
  /// written before the field existed.
  final int? expectedVersion;

  /// rider-u103: queued from the search, before any driver accepted. Such
  /// a cancel is free; once a driver has accepted, the match overtook it
  /// (RC-03) and it is never replayed on the matched trip.
  final bool whileSearching;

  /// The fee the rider was shown when they confirmed. Null: none was named
  /// (free, or an entry written before the field existed). The flush never
  /// sends a cancel that would cost more than this.
  final Money? feeShown;

  /// True when [now] is more than what the rider was shown. An amount in
  /// another currency cannot be compared, so it counts as more.
  bool costsMoreThanShown(Money now) {
    if (!now.isPositive) return false;
    final shown = feeShown;
    return shown == null ||
        shown.currency != now.currency ||
        now.amountMinor > shown.amountMinor;
  }

  /// What [trip], the server's trip of this moment, says about the fee of
  /// this cancel: the one check before every try that leaves the phone. The
  /// server takes the fee of the moment the cancel arrives and says it on
  /// the trip (`cancelPreview`). A live trip without a driver is always free
  /// and has none; a trip that is over or under way is not the fee's to
  /// decide; any other trip without it does not say what the cancel costs.
  CancelFeeCheck feeCheck(Map<dynamic, dynamic>? trip) {
    if (command != PendingCancelCommand.cancel) {
      return CancelFeeCheck.asShown;
    }
    final status = TripStatusWire.parse(trip?['status']);
    if (status == null) return CancelFeeCheck.unknown;
    if (status.isTerminal || tripRiderOnboardStatuses.contains(status)) {
      return CancelFeeCheck.asShown;
    }
    final preview = CancelPreview.fromWire(trip?['cancelPreview']);
    if (preview != null) {
      return costsMoreThanShown(preview.feeNow)
          ? CancelFeeCheck.higher
          : CancelFeeCheck.asShown;
    }
    final live =
        (TripKindWire.parse(trip?['kind']) ?? TripKind.live) == TripKind.live;
    return live && !tripDriverAssignedStatuses.contains(status)
        ? CancelFeeCheck.asShown
        : CancelFeeCheck.unknown;
  }

  PendingCancel withKey(String key) => PendingCancel(
    rideId: rideId,
    reasonId: reasonId,
    idempotencyKey: key,
    command: command,
    expectedVersion: expectedVersion,
    whileSearching: whileSearching,
    feeShown: feeShown,
  );

  PendingCancel withReason(String? reason) => PendingCancel(
    rideId: rideId,
    reasonId: reason,
    idempotencyKey: idempotencyKey,
    command: command,
    expectedVersion: expectedVersion,
    whileSearching: whileSearching,
    feeShown: feeShown,
  );

  /// The same command for a newer trip [version] the outbox re-read before
  /// replaying it (R-O2). A new body is a new request, so it gets a new
  /// key; the old one was never applied (the re-read shows the trip still
  /// open).
  PendingCancel forVersion(int? version) => PendingCancel(
    rideId: rideId,
    reasonId: reasonId,
    idempotencyKey: newIdempotencyKey('ride-cancel'),
    command: command,
    expectedVersion: version,
    whileSearching: whileSearching,
    feeShown: feeShown,
  );

  /// The most this cancel may cost (contract
  /// `priceDisplay.cancelPreview.shownFee`): the fee the rider was shown, 0
  /// when none was. An end-early has no cancel fee.
  static Map<String, dynamic> shownFeeOf(Money? feeShown) =>
      (feeShown ?? const Money(0)).toJson();

  /// The request body: the rider's reason, the fee they were shown and, when
  /// known, the version. Another reason, version or shown fee is another
  /// body, so [PendingCancelStore.enqueue] and [forVersion] give it a new
  /// key: the server refuses a key it knows with another body.
  Map<String, dynamic> body([String? fallbackReason]) => {
    ...CancelReasonCodes.riderCancelBody(reasonId ?? fallbackReason),
    'expectedVersion': ?expectedVersion,
    if (command == PendingCancelCommand.cancel)
      'shownFee': shownFeeOf(feeShown),
  };

  Map<String, dynamic> toJson() => {
    'rideId': rideId,
    'reasonId': reasonId,
    if (idempotencyKey != null) 'idempotencyKey': idempotencyKey,
    'command': command.pathSegment,
    'expectedVersion': ?expectedVersion,
    if (whileSearching) 'whileSearching': true,
    'feeShown': ?feeShown?.toJson(),
  };

  factory PendingCancel.fromJson(Map<String, dynamic> json) => PendingCancel(
    rideId: json['rideId'] as String,
    reasonId: json['reasonId'] as String?,
    idempotencyKey: json['idempotencyKey'] as String?,
    command: PendingCancelCommand.parse(json['command']),
    expectedVersion: (json['expectedVersion'] as num?)?.toInt(),
    whileSearching: json['whileSearching'] == true,
    feeShown: Money.fromWire(json['feeShown']),
  );
}

/// The two rider commands that end a ride (contract v0.3.0).
enum PendingCancelCommand {
  /// Before boarding: `POST …/cancel`.
  cancel('cancel'),

  /// On board: `POST …/end-early` (pay for the distance driven).
  endEarly('end-early');

  const PendingCancelCommand(this.pathSegment);

  /// The last path segment of the command endpoint.
  final String pathSegment;

  /// Unknown or missing values are `cancel`, as every pre-RC-02 entry was.
  static PendingCancelCommand parse(Object? raw) {
    for (final command in values) {
      if (command.pathSegment == raw) return command;
    }
    return cancel;
  }
}

/// What one outbox flush learned about an entry.
enum PendingCancelResult {
  /// The server accepted the command.
  sent,

  /// The server refused it (409/422) and the ride is still live: the
  /// rider's cancel did not happen and the ride goes on.
  refused,

  /// The server no longer knows the ride (404/410): nothing is left to
  /// cancel.
  gone,

  /// rider-r4-24: the server had already closed the trip some other way
  /// (no driver found, cancelled by the driver or by Movera, completed).
  /// Nothing was cancelled by the rider; [PendingCancelOutcome.endedAs] is
  /// how the server closed it, and the ride is filed that way.
  ended,

  /// R-O2: re-read before replaying, the trip had moved on so the command
  /// no longer applies (a queued cancel for a rider now on board, an
  /// end-early for a trip not started): it was dropped, never sent, and
  /// the ride goes on. The rider is told their ride changed.
  stale,

  /// Re-read before replaying, the cancel would cost more than the rider
  /// was shown (or the trip does not say what it costs): it was dropped,
  /// never sent, and the ride goes on. The ride's screen asks again with
  /// the fee of that moment ([PendingCancelStore.takeAskAgain]).
  askAgain,
}

/// What the trip of this moment says about the fee of a cancel.
enum CancelFeeCheck {
  /// No more than the rider was shown: it may go.
  asShown,

  /// More than the rider was shown: not sent, they are asked again.
  higher,

  /// The trip does not say.
  unknown,
}

/// A flush outcome for one ride, as reported on [PendingCancelStore.outcomes].
class PendingCancelOutcome {
  const PendingCancelOutcome({
    required this.rideId,
    required this.command,
    required this.result,
    this.reasonId,
    this.charged,
    this.fee,
    this.endedAs,
  });

  final String rideId;
  final PendingCancelCommand command;
  final PendingCancelResult result;

  /// For [PendingCancelResult.ended]: the trip's terminal status as the
  /// server read it. Null when unknown.
  final RideStatus? endedAs;

  /// rider-u32: what the queued entry carried and what the server answered
  /// when it was [PendingCancelResult.sent], so the screen that later sees
  /// the trip closed can file it right: the rider's reason, the trip's
  /// `fare` after an end-early (what they pay), and a cancel's
  /// `cancellation.fee`. Null when unknown.
  final String? reasonId;
  final Money? charged;
  final Money? fee;
}

/// True when a cancel request failed in a way no retry can fix: the server
/// no longer knows the ride (404/410), refuses the transition because the
/// ride is already finished/cancelled (409/422), or refuses the body itself
/// (400 invalid_request, rider-u19: the same body is refused every time).
/// Those entries must leave the outbox instead of being retried forever
/// (D-020).
bool isPermanentCancelFailure(Object error) {
  if (error is! ApiError) return false;
  final status = error.statusCode;
  return status == 400 ||
      status == 404 ||
      status == 409 ||
      status == 410 ||
      status == 422;
}

/// R-O3: a refusal whose projection says the rider already cancelled the
/// trip. A second cancel is quietly fine (owner decision): the app shows
/// the trip as cancelled instead of an error.
bool alreadyCancelledByRider(Object error) {
  if (error is! ApiError) return false;
  final status = TripStatusWire.parse(error.projection?['status']);
  return status == TripStatus.cancelledByRider;
}

class PendingCancelStore {
  static const _key = 'movera_pending_cancels';

  /// Rides whose kept cancel was not sent because of its fee, until their
  /// screen has asked the rider again. Stored: the app can be closed before.
  static const _askKey = 'movera_cancel_ask_again';

  static Future<void> markAskAgain(String rideId) async {
    final prefs = await PreferencesStore.load();
    final marked = prefs.getStringList(_askKey) ?? const <String>[];
    if (marked.contains(rideId)) return;
    await prefs.setStringList(_askKey, [...marked, rideId]);
  }

  /// The fee of now in the server's own refusal (`cancel_fee_changed`): what
  /// the trip says by itself can be less, or nothing.
  static final Map<String, CancelPreview> _named = {};

  static void nameFee(String rideId, Map<dynamic, dynamic>? trip) {
    final fee = CancelPreview.fromWire(trip?['cancelPreview']);
    if (fee != null) _named[rideId] = fee;
  }

  static CancelPreview? takeNamedFee(String rideId) => _named.remove(rideId);

  /// Whether [rideId]'s rider must be asked again, once.
  static Future<bool> takeAskAgain(String rideId) async {
    final prefs = await PreferencesStore.load();
    final marked = prefs.getStringList(_askKey) ?? const <String>[];
    if (!marked.contains(rideId)) return false;
    await prefs.setStringList(_askKey, [
      for (final id in marked)
        if (id != rideId) id,
    ]);
    return true;
  }

  /// Rides whose own cancel is on its way from the screen: the flush leaves
  /// their entry alone until that one has ended.
  static final Map<String, int> _out = {};

  static bool isOut(String rideId) => _out.containsKey(rideId);

  /// Of those, the ones a flush passed by: it is owed to them afterwards.
  static final Set<String> _passedBy = {};

  static void passBy(String rideId) => _passedBy.add(rideId);

  static bool takePassedBy(String rideId) => _passedBy.remove(rideId);

  static Future<T> whileOut<T>(String rideId, Future<T> Function() send) async {
    _out.update(rideId, (n) => n + 1, ifAbsent: () => 1);
    try {
      return await send();
    } finally {
      final left = _out[rideId]! - 1;
      left == 0 ? _out.remove(rideId) : _out[rideId] = left;
    }
  }

  static final StreamController<PendingCancelOutcome> _outcomes =
      StreamController<PendingCancelOutcome>.broadcast();

  /// Every answer an outbox flush got (RC-02/RC-03), so a screen still
  /// showing the ride can tell the rider instead of the entry vanishing.
  static Stream<PendingCancelOutcome> get outcomes => _outcomes.stream;

  static void report(PendingCancelOutcome outcome) {
    if (outcome.result == PendingCancelResult.refused ||
        outcome.result == PendingCancelResult.stale) {
      _notices[outcome.rideId] = outcome.result;
    } else {
      _notices.remove(outcome.rideId);
    }
    if (outcome.result == PendingCancelResult.sent) {
      _delivered[outcome.rideId] = outcome;
    } else {
      _delivered.remove(outcome.rideId);
    }
    _outcomes.add(outcome);
  }

  /// rider-u32: commands a flush delivered (`sent`), kept until the screen
  /// that sees the trip closed on realtime takes them. A launch flush can
  /// deliver an end-early before Waiting exists (a cold restore), and the
  /// projection that follows says nothing about the reason or the amount.
  static final Map<String, PendingCancelOutcome> _delivered = {};

  /// The delivered command for [rideId], once; null when none was.
  static PendingCancelOutcome? takeDelivered(String rideId) =>
      _delivered.remove(rideId);

  /// Refusals and stale drops nobody has told the rider about yet. A flush
  /// at launch can answer before the ride's screen exists (a cold restore);
  /// the screen takes it when it opens (R-O2: "tell the rider").
  static final Map<String, PendingCancelResult> _notices = {};

  /// The untold refused/stale answer for [rideId], once.
  static PendingCancelResult? takeNotice(String rideId) =>
      _notices.remove(rideId);

  /// Decodes one stored entry, or null when it is corrupt (not JSON, not an
  /// object, no usable rideId). CODE-17: one bad entry used to throw out of
  /// every read, so no later cancel could be queued or flushed at all.
  static PendingCancel? _decode(String entry) {
    try {
      final decoded = jsonDecode(entry);
      if (decoded is! Map<String, dynamic>) return null;
      final rideId = decoded['rideId'];
      if (rideId is! String || rideId.trim().isEmpty) return null;
      final reasonId = decoded['reasonId'];
      final key = decoded['idempotencyKey'];
      return PendingCancel(
        rideId: rideId,
        reasonId: reasonId is String ? reasonId : null,
        idempotencyKey: key is String && key.isNotEmpty ? key : null,
        command: PendingCancelCommand.parse(decoded['command']),
        expectedVersion: (decoded['expectedVersion'] as num?)?.toInt(),
        whileSearching: decoded['whileSearching'] == true,
        feeShown: Money.fromWire(decoded['feeShown']),
      );
    } catch (_) {
      return null;
    }
  }

  static void _logCorrupt(int count) {
    AppLog.warning(
      'ride.cancel.outbox_corrupt_entry_skipped',
      extra: {'count': count},
    );
  }

  /// A cancel the app once sent by itself, kept by an older build. Only the
  /// rider cancels a ride, so it never goes out.
  static bool _isAppsOwn(String entry) {
    try {
      final decoded = jsonDecode(entry);
      if (decoded is! Map) return false;
      final key = decoded['idempotencyKey'];
      return decoded['sendsShownFee'] == false ||
          key is String && key.startsWith('duplicate-ride-cancel-');
    } catch (_) {
      return false;
    }
  }

  /// Every readable entry; corrupt ones are skipped and logged, and one the
  /// app made by itself is dropped for good.
  static Future<List<PendingCancel>> all() async {
    final prefs = await PreferencesStore.load();
    final stored = prefs.getStringList(_key) ?? const <String>[];
    final raw = [
      for (final entry in stored)
        if (!_isAppsOwn(entry)) entry,
    ];
    if (raw.length != stored.length) {
      AppLog.warning(
        'ride.cancel.outbox_own_cancel_dropped',
        extra: {'count': stored.length - raw.length},
      );
      await prefs.setStringList(_key, raw);
    }
    final entries = <PendingCancel>[];
    var corrupt = 0;
    for (final entry in raw) {
      final decoded = _decode(entry);
      if (decoded == null) {
        corrupt += 1;
      } else {
        entries.add(decoded);
      }
    }
    if (corrupt > 0) _logCorrupt(corrupt);
    return entries;
  }

  /// The stored list without corrupt entries and without [rideId]'s entry.
  /// Rewriting the list therefore also drops anything unreadable.
  static List<String> _othersThan(List<String> existing, String rideId) {
    final kept = <String>[];
    var corrupt = 0;
    for (final entry in existing) {
      final decoded = _decode(entry);
      if (decoded == null) {
        corrupt += 1;
      } else if (decoded.rideId != rideId) {
        kept.add(entry);
      }
    }
    if (corrupt > 0) _logCorrupt(corrupt);
    return kept;
  }

  static Future<PendingCancel?> find(String rideId) async {
    for (final entry in await all()) {
      if (entry.rideId == rideId) return entry;
    }
    return null;
  }

  static Future<void> add(PendingCancel cancel) async {
    final prefs = await PreferencesStore.load();
    final existing = prefs.getStringList(_key) ?? const <String>[];
    final withoutSameRide = _othersThan(existing, cancel.rideId);
    await prefs.setStringList(_key, [
      ...withoutSameRide,
      jsonEncode(cancel.toJson()),
    ]);
  }

  /// Records the rider's intent to cancel [rideId] before the request is
  /// sent, reusing the entry (and its idempotency key) if one already exists
  /// for the same [command]. A different command is a different request,
  /// so it replaces the entry with its own key.
  ///
  /// rider-u104: a new tap that names a different [expectedVersion] (the
  /// trip moved on), a different [reasonId] or a different [feeShown] is a
  /// new body, so the entry is refreshed with them under a new key, as the
  /// flush does with [PendingCancel.forVersion]. The first tap's version
  /// would be refused as stale, and its reason would differ from the one
  /// History files. When the first request did arrive, the server answers
  /// the new one with the cancelled trip ([alreadyCancelledByRider]).
  static Future<PendingCancel> enqueue({
    required String rideId,
    String? reasonId,
    String? idempotencyKey,
    PendingCancelCommand command = PendingCancelCommand.cancel,
    int? expectedVersion,
    bool whileSearching = false,
    Money? feeShown,
  }) async {
    // A new answer of the rider: an older question is settled by it.
    await takeAskAgain(rideId);
    final existing = await find(rideId);
    if (existing != null &&
        existing.command == command &&
        existing.whileSearching == whileSearching &&
        existing.idempotencyKey != null) {
      final newVersion =
          expectedVersion != null &&
          expectedVersion != existing.expectedVersion;
      final newReason = reasonId != null && reasonId != existing.reasonId;
      // No fee named and a fee of 0 are the same request.
      final newFee =
          (feeShown ?? const Money(0)) != (existing.feeShown ?? const Money(0));
      if (!newVersion && !newReason && !newFee) return existing;
      final refreshed = PendingCancel(
        rideId: rideId,
        reasonId: reasonId ?? existing.reasonId,
        idempotencyKey: idempotencyKey ?? newIdempotencyKey('ride-cancel'),
        command: command,
        expectedVersion: expectedVersion ?? existing.expectedVersion,
        whileSearching: whileSearching,
        feeShown: feeShown,
      );
      await add(refreshed);
      return refreshed;
    }
    final entry = PendingCancel(
      rideId: rideId,
      reasonId: reasonId ?? existing?.reasonId,
      idempotencyKey: idempotencyKey ?? newIdempotencyKey('ride-cancel'),
      command: command,
      expectedVersion: expectedVersion,
      whileSearching: whileSearching,
      feeShown: feeShown,
    );
    await add(entry);
    return entry;
  }

  static Future<void> remove(String rideId) async {
    final prefs = await PreferencesStore.load();
    final existing = prefs.getStringList(_key) ?? const <String>[];
    await prefs.setStringList(_key, _othersThan(existing, rideId));
  }

  /// Adds the rider's optional reason to a cancel that is still queued, so
  /// the retried request carries it. Keeps the entry's idempotency key.
  /// Returns false when nothing for [rideId] is queued.
  static Future<bool> attachReason(String rideId, String reasonId) async {
    final existing = await find(rideId);
    if (existing == null) return false;
    await add(existing.withReason(reasonId));
    return true;
  }
}
