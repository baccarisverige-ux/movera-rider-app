import 'package:flutter/foundation.dart';
import 'package:movera_rider/features/finding_driver/data/pending_cancel_store.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/application/card_checked_send.dart';
import 'package:movera_rider/features/promotions/domain/applied_discount.dart';
import 'package:movera_rider/features/promotions/domain/trip_discount.dart';
import 'package:movera_rider/core/config/rider_zones.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/cancel_preview.dart';
import 'package:movera_rider/core/contracts/category_ids.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/repository_authority.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/core/contracts/wire_time.dart';
import 'package:movera_rider/features/reservations/data/reservation_policy_catalog.dart';
import 'package:movera_rider/features/guest_booking/application/guest_rider_draft.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_errors.dart';
import 'package:movera_rider/features/reservations/domain/reservation_policy.dart';
import 'package:movera_rider/features/reservations/domain/reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/trips/domain/trip.dart';
import 'package:movera_rider/features/auth/application/user_data_wipe.dart';
import 'package:movera_rider/features/booking/application/booking_attempt.dart';
import 'package:movera_rider/features/booking/application/ride_profile_wire.dart';
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Contract v0.18.17 Book later (`contract.json#bookLater.rider`, owner
/// 2026-11-03): the rider's booked rides are the server's trips of kind
/// `scheduled`. Booking takes a fresh scheduled quote (`POST /quotes`
/// kind scheduled) and books it (`POST /trips`); a change takes a new
/// quote and `POST /trips/{id}/reschedule`; a cancel is
/// `POST /trips/{id}/cancel`. The list is `GET /rider/trips?kind=scheduled`.
///
/// When Book later is off, the app keeps [DisabledReservationRepository].
class ApiReservationRepository
    implements ReservationRepository, ServerBackedRepository {
  ApiReservationRepository({
    required ApiClient api,
    ReservationPolicy? policy,
    this.categoryLabel,
    this.cardName,
    DateTime Function()? now,
    CardActionConfirmer? confirmer,
  }) : _api = api,
       _policy = policy,
       _now = now ?? DateTime.now,
       _confirmer = confirmer;

  static const listPath = '/api/v1/rider/trips?kind=scheduled&limit=100';
  static const quotesPath = '/api/v1/quotes';
  static const tripsPath = '/api/v1/trips';

  final ApiClient _api;
  final ReservationPolicy? _policy;

  /// The bank's check of a dearer change (bookLater.rider.changeCardHold);
  /// tests set their own. Null: Stripe's own sheet.
  final CardActionConfirmer? _confirmer;
  final DateTime Function() _now;

  /// The saved card's own name ("Visa •••• 4242") of a `card:<id>` brand;
  /// null = not one of the rider's saved cards.
  final String? Function(String brand)? cardName;

  /// The catalog's category names; null shows the category id.
  final String Function(String categoryId)? categoryLabel;

  final Map<String, Reservation> _byId = {};
  final Map<String, int> _versions = {};

  @override
  List<Reservation> get cached {
    final list = _byId.values.toList()
      ..sort((a, b) => a.scheduledPickupAt.compareTo(b.scheduledPickupAt));
    return List.unmodifiable(list);
  }

  @override
  ReservationPolicy get policy => _policy ?? ReservationPolicyCatalog.current;

  /// L-LATE-ANSWERS-ALL (session A 22:54): raised only by [clearLocal]
  /// (a sign-out, another rider's sign-in). A request notes it when it
  /// begins; its answer is kept only while it is unchanged, so two reads
  /// at once of the same rider both keep theirs.
  int _signIn = 0;

  @override
  Future<void> hydrate() async {
    final signIn = _signIn;
    final page = await _api.get(listPath);
    // A list asked before a sign-out is not the next rider's (L-LATE-ANSWERS).
    if (signIn != _signIn) return;
    final items = page['items'];
    if (items is! List) return;
    _byId.clear();
    for (final raw in items) {
      if (raw is! Map) continue;
      final trip = Map<String, dynamic>.from(raw);
      if (trip['kind'] != 'scheduled') continue;
      _keep(trip, signIn: signIn);
    }
  }

  @override
  void clearLocal() {
    _signIn++;
    _byId.clear();
    _versions.clear();
    _booking = null;
    _changes.clear();
    _cancels.clear();
  }

  /// A fresh scheduled quote for the ride: the price the server books at.
  /// It must be the price the rider saw ([shown], whole units of
  /// [currency]); a different one throws [ScheduledQuoteRequiredException]
  /// so the screen prices it again and the rider sees the new price.
  Future<Map<String, dynamic>> _quote({
    required String categoryId,
    required DateTime at,
    required ReservationPlace pickup,
    required ReservationPlace destination,
    required List<ReservationPlace> stops,
    required double shown,
    required String currency,
    required String paymentBrand,
    int shownDiscountMinor = 0,
  }) async {
    final body = scheduledQuoteBody(
      categoryId: categoryId,
      at: at,
      pickup: pickup,
      destination: destination,
      stops: stops,
      paymentBrand: paymentBrand,
    );
    final answer = await _refusals(() => _api.post(quotesPath, body: body));
    final quotes = answer['quotes'];
    final category = CategoryIds.canonical(categoryId);
    if (quotes is! List) throw ScheduledQuoteRequiredException(categoryId);
    for (final raw in quotes) {
      if (raw is! Map || raw['categoryId'] != category) continue;
      final total = Money.fromWire(raw['total']);
      if (total == null) break;
      if (total.amountMinor !=
          Money.fromLegacyMajor(shown, currency).amountMinor) {
        throw ScheduledQuoteRequiredException(categoryId);
      }
      // PROMOTIONS price (0.18.213): the rider books what they were shown.
      // The quote booked must take the same discount off as the one the
      // rider saw ([shownDiscountMinor]); a discount that is gone (or
      // new) is priced again and, when it costs more, asked first.
      final applied = AppliedDiscount.fromWire(raw['appliedDiscount']);
      final off = applied == null || applied.amount.currency != total.currency
          ? 0
          : applied.amount.amountMinor > total.amountMinor
          ? total.amountMinor
          : applied.amount.amountMinor;
      if (off != shownDiscountMinor) {
        throw ScheduledQuoteRequiredException(categoryId);
      }
      return {...body, 'quoteId': raw['quoteId'], 'categoryId': category};
    }
    throw ScheduledQuoteRequiredException(categoryId);
  }

  /// v0.18.174 (contract.json#priceChangeAsk): `agreedQuoteId` (the quote
  /// the rider saw) and, when they accepted a higher price, `priceAccepted`.
  static Map<String, dynamic> priceChangeAskBody(
    String? agreedQuoteId,
    bool priceAccepted,
  ) => {
    if (agreedQuoteId != null) 'agreedQuoteId': agreedQuoteId,
    if (agreedQuoteId != null && priceAccepted) 'priceAccepted': true,
  };

  /// `POST /quotes` for a booked ride (kind scheduled, its pickup instant).
  static Map<String, dynamic> scheduledQuoteBody({
    required String categoryId,
    required DateTime at,
    required ReservationPlace pickup,
    required ReservationPlace destination,
    required List<ReservationPlace> stops,
    required String paymentBrand,
  }) {
    Map<String, dynamic> place(ReservationPlace p) {
      final lat = p.lat;
      final lng = p.lng;
      if (lat == null || lng == null) {
        throw StateError('a booked ride needs points for its places');
      }
      return ApiQuoteRepository.contractPlace(lat, lng, p.label);
    }

    return {
      'pickup': place(pickup),
      'dropoff': place(destination),
      'stops': [for (final stop in stops) place(stop)],
      'categoryIds': [CategoryIds.canonical(categoryId)],
      'kind': 'scheduled',
      'scheduledAt': WireTime.format(at.toUtc()),
      'paymentMethod': contractPaymentMethodOf(paymentBrand),
    };
  }

  /// The method [draft] books with. A draft without one can only be Pay in
  /// car; anything else stops the booking (never another method silently).
  static String _brandOf(ReservationDraft draft) =>
      draft.paymentBrand ??
      (L10n.isCashLabel(draft.paymentMethod)
          ? 'cash'
          : throw UnknownPaymentMethodException(draft.paymentMethod));

  @override
  Future<Reservation> createReservation(ReservationDraft draft) async {
    final signIn = _signIn;
    final brand = _brandOf(draft);
    // Whatever way a draft came here: only what a later ride offers.
    if (!LaterRideMethods.offers(brand)) {
      throw UnknownPaymentMethodException(brand);
    }
    // v0.18.227 BUSINESS-ALL-METHODS: the Business switch at booking time.
    final rideProfile = await RideProfileWire.now();
    final intent = _bookingIntent(draft, brand, rideProfile);
    final account = await _account();
    final earlier = _fresh(_booking, account);
    if (earlier == null) _booking = null;
    if (earlier != null) {
      final same = earlier.attempt.intentKey == intent;
      final ride = await _settle(earlier, same: same);
      if (ride != null) {
        if (same) return ride;
        throw EarlierRideBookedException(ride);
      }
    }
    final quoted = await _quote(
      categoryId: draft.categoryId,
      at: draft.scheduledPickupAt,
      pickup: draft.pickup,
      destination: draft.destination,
      stops: draft.stops,
      shown: draft.price,
      shownDiscountMinor: draft.moveraDiscountMinor,
      currency: draft.currency,
      paymentBrand: brand,
    );
    final sent = _Sent(
      attempt: BookingAttempt(intentKey: intent, startedAt: _now()),
      account: account,
      path: tripsPath,
      draft: draft,
      signIn: signIn,
      body: {
        'quoteId': quoted['quoteId'],
        'categoryId': quoted['categoryId'],
        'pickup': quoted['pickup'],
        'dropoff': quoted['dropoff'],
        'stops': quoted['stops'],
        'kind': 'scheduled',
        'scheduledAt': quoted['scheduledAt'],
        // The same fields as a ride now (tripPaymentFields).
        ...tripPaymentFields(
          brand: brand,
          cardCheck: draft.cardCheck,
          methodId: draft.walletMethodId,
          cardHoldShown: draft.cardHoldShown,
        ),
        // Fix job 5 (v0.18.33, owner Q6): the per-ride wallet switch.
        'walletFirst': draft.walletFirst || brand == 'wallet',
        if (draft.note != null && draft.note!.trim().isNotEmpty)
          'notes': draft.note!.trim(),
        ...priceChangeAskBody(draft.agreedQuoteId, draft.priceAccepted),
        if (draft.guestName != null) 'guestName': draft.guestName,
        if (rideProfile != null) 'rideProfile': rideProfile,
        // v0.18.247 bookLater.sameBooked: one more car on purpose.
        if (draft.anotherCar) 'anotherCar': true,
      },
    );
    _booking = sent;
    final trip = await _refusals(() => _send(sent));
    final ride = _booked(sent, trip);
    // L-LATER-DOUBLE: 200 is the same later ride booked minutes ago; the
    // server booked nothing new.
    if (sent.status == 200) {
      throw SameRideBookedException(
        ride,
        hasTime: WireTime.tryParse(trip['scheduledAt']) != null,
      );
    }
    return ride;
  }

  /// The booking whose answer never came, and the changes and cancels (by
  /// ride): sent again as they were, never as a second booking, change or
  /// cancel.
  _Sent? _booking;
  final Map<String, _Sent> _changes = {};
  final Map<String, _Sent> _cancels = {};

  /// How long an unanswered request may be sent again. movera-server keeps
  /// its key for 24 hours; after that it could be booked a second time.
  static const resendWindow = Duration(hours: 23);

  /// Who is signed in now (the token's `sub`); null when it cannot be told.
  Future<String?> _account() async =>
      UserDataWipe.riderIdFor(accessToken: await _api.readAccessToken());

  /// [sent] when it may be sent again: it is [account]'s own (an unknown
  /// account never matches) and the server still knows its key.
  _Sent? _fresh(_Sent? sent, String? account) =>
      sent != null &&
          sent.isOf(account) &&
          sent.attempt.matches(
            sent.attempt.intentKey,
            now: _now(),
            window: resendWindow,
          )
      ? sent
      : null;

  /// What makes two drafts the same booking. Left out: the id of the price
  /// the rider saw and the ids of a payment sheet or a bank check (new at
  /// every tap; the first request keeps its own).
  static String _bookingIntent(
    ReservationDraft draft,
    String brand,
    String? rideProfile,
  ) => jsonEncode([
    _placesIntent([draft.pickup, draft.destination, ...draft.stops]),
    WireTime.format(draft.scheduledPickupAt.toUtc()),
    CategoryIds.canonical(draft.categoryId),
    [draft.price, draft.moveraDiscountMinor, draft.currency],
    [brand, draft.walletFirst, draft.cardHoldShown?.toJson()],
    [draft.note?.trim() ?? '', draft.guestName, rideProfile],
    draft.anotherCar,
  ]);

  static List<Object?> _placesIntent(List<ReservationPlace> places) => [
    for (final p in places) [p.label, p.lat, p.lng],
  ];

  /// Sends [sent]; when no answer comes, the same once more, unless another
  /// account signed in meanwhile (then it is dropped). Kept until the
  /// server answers clearly: a refusal forgets it here, a success once its
  /// ride is read ([_forget]). [resend] false (a cancel): once per tap; its
  /// fee may have changed by the time a second one goes out.
  Future<Map<String, dynamic>> _send(_Sent sent, {bool resend = true}) async {
    Future<Map<String, dynamic>> post() async {
      final answer = await _api.postWithStatus(
        sent.path,
        body: sent.body,
        idempotencyKey: sent.attempt.idempotencyKey,
      );
      sent.status = answer.status;
      return answer.body;
    }

    try {
      try {
        return await post();
      } catch (error) {
        if (!resend || !_noAnswer(error)) rethrow;
        if (!sent.isOf(await _account())) {
          _forget(sent);
          rethrow;
        }
        return await post();
      }
    } on ApiError catch (error) {
      if (_refused(error)) _forget(sent);
      rethrow;
    }
  }

  void _forget(_Sent sent) {
    if (identical(_booking, sent)) _booking = null;
    _changes.removeWhere((_, kept) => identical(kept, sent));
    _cancels.removeWhere((_, kept) => identical(kept, sent));
  }

  /// No network or a timeout: the server may have done it.
  static bool _noAnswer(Object error) =>
      error is http.ClientException ||
      (error is ApiError &&
          (error.code == 'NETWORK' || error.code == 'TIMEOUT'));

  /// The server said no: nothing was done. Not a 5xx (its 503 also means
  /// that the first request is still running) and not a 401, which is
  /// answered before the server looks at the key.
  static bool _refused(ApiError error) {
    final status = error.statusCode ?? 0;
    return status >= 400 &&
        status < 500 &&
        !error.isUnauthorized &&
        !error.isRetryable;
  }

  /// Asks the server about the unanswered booking by sending it again. The
  /// ride it booked, or null when there is none to show: refused and the
  /// draft is another one now ([same] false), or the ride is over already
  /// (the rider found it and cancelled it, or it is gone: 404). No answer,
  /// or the ride may not be read: thrown, still kept. Refused a second time
  /// it ends, or it would stop every later booking.
  Future<Reservation?> _settle(_Sent sent, {required bool same}) async {
    final Map<String, dynamic> trip;
    try {
      trip = await _refusals(() => _send(sent));
    } catch (_) {
      if (same || identical(_booking, sent)) rethrow;
      return null;
    }
    // A repeat gets the first answer, however old; the ride is read as it
    // is now.
    final id = trip['tripId'] as String;
    final Map<String, dynamic> now;
    try {
      now = await _api.get('$tripsPath/${Uri.encodeComponent(id)}');
    } on ApiError catch (error) {
      if (error.statusCode != 404) {
        if (!_refused(error)) rethrow;
        if (sent.readRefused) _forget(sent);
        sent.readRefused = true;
        throw const EarlierRideUnconfirmedException();
      }
      _byId.remove(id);
      _versions.remove(id);
      _forget(sent);
      return null;
    }
    final ride = _booked(sent, now);
    return ride.status.isUpcoming ? ride : null;
  }

  Reservation _booked(_Sent sent, Map<String, dynamic> trip) {
    final kept = _keep(trip, signIn: sent.signIn, draft: sent.draft);
    GuestNames.instance.remember(kept.reservationId, sent.draft?.guestName);
    _forget(sent);
    return kept;
  }

  @override
  Future<Reservation> updateReservation(
    String reservationId,
    ReservationPatch patch,
  ) async {
    final intent = _changeIntent(patch);
    final signIn = _signIn;
    final account = await _account();
    final earlier = _fresh(_changes[reservationId], account);
    // The same change again: the first request, with its first version. A
    // change of its own replaces it (the trip's version guards the order).
    if (earlier != null && earlier.attempt.intentKey == intent) {
      final trip = await _refusals(
        () => _cardChecked(() => _sendChange(reservationId, earlier)),
      );
      _changes.remove(reservationId);
      final version = trip['version'];
      if (version is num && version < (_versions[reservationId] ?? 0)) {
        return await getReservation(reservationId) ??
            _keep(trip, signIn: signIn);
      }
      return _keep(trip, signIn: signIn);
    }
    final current = _byId[reservationId] ?? await getReservation(reservationId);
    if (current == null) throw StateError('No booked ride $reservationId.');
    final quoted = await _quote(
      categoryId: patch.categoryId ?? current.categoryId,
      at: patch.scheduledPickupAt ?? current.scheduledPickupAt,
      pickup: patch.pickup ?? current.pickup,
      destination: patch.destination ?? current.destination,
      stops: patch.stops ?? current.stops,
      shown: patch.price ?? current.price,
      shownDiscountMinor: patch.price == null
          ? current.moveraDiscountMinor
          : patch.moveraDiscountMinor ?? 0,
      currency: patch.currency ?? current.currency,
      // A change of the booking keeps the ride's own method (the server's
      // reschedule has none); another method goes through the switch.
      paymentBrand: current.paymentBrand ?? 'cash',
    );
    // One request for the whole change: after the bank's check the same
    // body goes again under the same key.
    final change = _Sent(
      attempt: BookingAttempt(intentKey: intent, startedAt: _now()),
      account: account,
      path: '$tripsPath/${Uri.encodeComponent(reservationId)}/reschedule',
      signIn: signIn,
      body: {
        'quoteId': quoted['quoteId'],
        'expectedVersion': _versions[reservationId] ?? 1,
        ...priceChangeAskBody(patch.agreedQuoteId, patch.priceAccepted),
      },
    );
    final trip = await _refusals(
      () => _cardChecked(() => _sendChange(reservationId, change)),
    );
    final kept = _keep(trip, signIn: signIn);
    _changes.remove(reservationId);
    return kept;
  }

  /// 0.18.252 (bookLater.rider.changeCardHold): a change to a dearer ride
  /// paid by card first holds the rest. 402 payment_action_required: the
  /// bank's check opens once and the same change goes again (same body,
  /// same key: the server finds its own waiting hold). Not changed (the
  /// card refused, the check closed or not started, too many tries): the
  /// 402 / 429 the words of a refused change read
  /// (reservationErrorMessage); nothing changed.
  Future<Map<String, dynamic>> _cardChecked(
    Future<Map<String, dynamic>> Function() change,
  ) async {
    final sent = await CardCheckedSend(
      _confirmer ?? StripeCardActionConfirmer(api: _api),
    ).send(change);
    return switch (sent) {
      CardSendDone(:final value) => value,
      CardSendRefused() => throw const ApiError(
        code: 'conflict',
        message: '',
        statusCode: 402,
        reason: 'payment_declined',
      ),
      CardSendClosed() || CardSendCouldNotStart() => throw const ApiError(
        code: 'conflict',
        message: '',
        statusCode: 402,
        reason: 'payment_action_required',
      ),
      CardSendBlocked() => throw const ApiError(
        code: 'rate_limited',
        message: '',
        statusCode: 429,
        reason: 'card_attempts_blocked',
      ),
    };
  }

  static String _changeIntent(ReservationPatch patch) => jsonEncode([
    patch.scheduledPickupAt?.toUtc().toIso8601String(),
    patch.categoryId,
    [
      for (final p in [patch.pickup, patch.destination])
        p == null ? null : _placesIntent([p]),
    ],
    patch.stops == null ? null : _placesIntent(patch.stops!),
    [patch.price, patch.moveraDiscountMinor, patch.currency],
  ]);

  /// v0.18.32 (contract.json#bookedRideSeen.versionRetry, fix job 2 L3): a
  /// 409 `version_mismatch` changed nothing and carries the trip, so the
  /// change goes out once more with the trip's version, as a new request
  /// with its own key. A second refusal reaches the rider.
  Future<Map<String, dynamic>> _sendChange(String reservationId, _Sent sent) =>
      _sendKept(_changes, reservationId, sent);

  /// Sends a change or a cancel, kept in [kept] until it is answered.
  Future<Map<String, dynamic>> _sendKept(
    Map<String, _Sent> kept,
    String reservationId,
    _Sent sent, {
    Money? fee,
  }) async {
    final cancel = identical(kept, _cancels);
    kept[reservationId] = sent;
    try {
      return await _send(sent, resend: !cancel);
    } on ApiError catch (error) {
      final fresh = error.projection?['version'];
      if (error.code != 'version_mismatch' || fresh is! num) rethrow;
      if (cancel && _isCancelled(error.projection!)) rethrow;
      _versions[reservationId] = fresh.toInt();
      // The changed ride costs more to cancel: not again.
      if (cancel && _costsMore(reservationId, fee, error.projection!)) {
        rethrow;
      }
      final again = _Sent(
        attempt: BookingAttempt(
          intentKey: sent.attempt.intentKey,
          startedAt: _now(),
        ),
        account: sent.account,
        path: sent.path,
        body: {...sent.body, 'expectedVersion': fresh.toInt()},
        signIn: sent.signIn,
      );
      kept[reservationId] = again;
      return _send(again, resend: !cancel);
    }
  }

  static bool _costsMore(
    String reservationId,
    Money? fee,
    Map<String, dynamic> trip,
  ) =>
      PendingCancel(rideId: reservationId, feeShown: fee).feeCheck(trip) ==
      CancelFeeCheck.higher;

  @override
  Future<Reservation> cancelReservation(
    String reservationId, {
    String? reason,
    Money? fee,
  }) async {
    final signIn = _signIn;
    if (!_versions.containsKey(reservationId)) {
      await getReservation(reservationId);
    }
    final account = await _account();
    final shownFee = PendingCancel.shownFeeOf(fee);
    // Cancel again after a lost answer: the same request, unless another fee
    // was shown since.
    final earlier = _fresh(_cancels[reservationId], account);
    final sent =
        earlier != null && mapEquals(earlier.body['shownFee'] as Map?, shownFee)
        ? earlier
        : _Sent(
            attempt: BookingAttempt(
              intentKey: 'cancel $reservationId',
              startedAt: _now(),
            ),
            account: account,
            path: '$tripsPath/${Uri.encodeComponent(reservationId)}/cancel',
            signIn: signIn,
            body: {
              'expectedVersion': _versions[reservationId] ?? 1,
              'reasonCode': riderReasonCode(reason),
              'shownFee': shownFee,
            },
          );
    final Map<String, dynamic> trip;
    try {
      trip = await _sendKept(_cancels, reservationId, sent, fee: fee);
    } on Object catch (error) {
      final now = signIn == _signIn
          ? await _cancelledNow(reservationId, error, signIn: signIn)
          : null;
      if (now == null) rethrow;
      _cancels.remove(reservationId);
      return now;
    }
    _cancels.remove(reservationId);
    return _keep(trip, signIn: signIn);
  }

  /// The ride after a cancel that failed with [error], when the server has
  /// it cancelled: in the refusal itself, or read again when no clear
  /// answer came. Null: not cancelled, or it cannot be read now.
  Future<Reservation?> _cancelledNow(
    String reservationId,
    Object error, {
    required int signIn,
  }) async {
    if (error is ApiError && _refused(error)) {
      final trip = error.projection;
      return trip != null && _isCancelled(trip)
          ? _keep(trip, signIn: signIn)
          : null;
    }
    try {
      final ride = await getReservation(reservationId);
      return ride?.status == ReservationStatus.cancelled ? ride : null;
    } catch (_) {
      return null;
    }
  }

  static bool _isCancelled(Map<String, dynamic> trip) =>
      trip['tripId'] is String &&
      statusOf(trip['status']) == ReservationStatus.cancelled;

  /// The rider cancel reasons of the contract; anything else is
  /// `plans_changed`.
  static String riderReasonCode(String? reason) => switch (reason) {
    'wait_too_long' ||
    'driver_too_far' ||
    'wrong_address' ||
    'requested_by_mistake' ||
    'plans_changed' ||
    'other' => reason!,
    _ => 'plans_changed',
  };

  @override
  Future<Reservation?> getReservation(String reservationId) async {
    final signIn = _signIn;
    final trip = await _api.get(
      '$tripsPath/${Uri.encodeComponent(reservationId)}',
    );
    if (trip['tripId'] is! String) return null;
    // An answer that came late (a cancel no longer waits for it) is older
    // than the ride kept here: it does not take its place.
    final held = _byId[reservationId];
    final version = trip['version'];
    if (held != null &&
        signIn == _signIn &&
        version is num &&
        version < (_versions[reservationId] ?? 0)) {
      return held;
    }
    return _keep(trip, signIn: signIn);
  }

  @override
  Future<List<Reservation>> getUpcomingReservations() async {
    await hydrate();
    return cached.where((r) => r.status.isUpcoming).toList();
  }

  @override
  Future<List<Reservation>> getRideHistory() async {
    await hydrate();
    return cached.where((r) => !r.status.isUpcoming).toList();
  }

  /// Drivers are given by the server's dispatch only.
  @override
  Future<Reservation> assignDriver(
    String reservationId, {
    ReservationDriver? driver,
  }) async {
    final current = await getReservation(reservationId);
    if (current == null) throw StateError('No booked ride $reservationId.');
    return current;
  }

  /// The server's Book later refusals as [BookLaterRefusedException], with
  /// the zone's number from its answer ("Book at least 15 minutes ahead.").
  static Future<Map<String, dynamic>> _refusals(
    Future<Map<String, dynamic>> Function() call,
  ) async {
    try {
      return await call();
    } on ApiError catch (error) {
      final reason = error.reason;
      if (reason == null ||
          !BookLaterRefusedException.reasons.contains(reason)) {
        rethrow;
      }
      final number = RegExp(r'\d+').firstMatch(error.message)?.group(0);
      throw BookLaterRefusedException(
        reason,
        limit: number == null ? null : int.tryParse(number),
      );
    }
  }

  /// [signIn]: the sign-in the request began under. When the rider signed
  /// out meanwhile, the ride is returned to the caller but not kept (nor
  /// its guest names): the next person on the phone never sees it.
  Reservation _keep(
    Map<String, dynamic> trip, {
    ReservationDraft? draft,
    required int signIn,
  }) {
    final current = signIn == _signIn;
    if (current) GuestNames.instance.readTrip(trip);
    final reservation = reservationOfTrip(
      trip,
      draft: draft,
      categoryLabel: categoryLabel,
      cardName: cardName,
    );
    if (!current) return reservation;
    _byId[reservation.reservationId] = reservation;
    final version = trip['version'];
    if (version is num) _versions[reservation.reservationId] = version.toInt();
    return reservation;
  }

  /// `TripProjection.status` as the reservation's state.
  static ReservationStatus statusOf(Object? status) => switch (status) {
    'draft' || 'quoted' || 'requested' => ReservationStatus.scheduled,
    'searching' || 'offered' => ReservationStatus.driverAssignmentPending,
    'accepted' => ReservationStatus.driverAssigned,
    'driver_to_pickup' => ReservationStatus.driverEnRoute,
    'arrived' => ReservationStatus.driverArrived,
    'rider_onboard' ||
    'in_trip' ||
    'approaching_dropoff' => ReservationStatus.inProgress,
    'completed' => ReservationStatus.completed,
    _ => ReservationStatus.cancelled,
  };

  /// A server trip (kind scheduled) as the app's [Reservation].
  static Reservation reservationOfTrip(
    Map<String, dynamic> trip, {
    ReservationDraft? draft,
    String Function(String categoryId)? categoryLabel,
    String? Function(String brand)? cardName,
  }) {
    ReservationPlace place(Object? raw, ReservationPlace? fallback) {
      if (raw is Map) {
        return ReservationPlace(
          label: (raw['address'] as String?)?.trim().isNotEmpty == true
              ? raw['address'] as String
              : (fallback?.label ?? ''),
          lat: (raw['lat'] as num?)?.toDouble(),
          lng: (raw['lng'] as num?)?.toDouble(),
        );
      }
      return fallback ?? const ReservationPlace(label: '');
    }

    final id = trip['tripId'] as String;
    final brand = RidePaymentMethod.brandOf(trip) ?? 'cash';
    final fare = Money.fromWire(trip['fare']);
    final category =
        (trip['categoryId'] as String?) ?? draft?.categoryId ?? 'economy';
    final at =
        WireTime.tryParse(trip['scheduledAt']) ??
        draft?.scheduledPickupAt ??
        DateTime.now();
    final driver = trip['driver'];
    final cancellation = trip['cancellation'];
    final actor = cancellation is Map ? cancellation['actor'] : null;
    final cancelFee = cancellation is Map
        ? Money.fromWire(cancellation['fee'])
        : null;
    final stops = trip['stops'];
    final pickup = place(trip['pickup'], draft?.pickup);
    return Reservation(
      reservationId: id,
      createdAt: WireTime.tryParse(trip['createdAt']) ?? DateTime.now(),
      scheduledPickupAt: at,
      pickup: pickup,
      destination: place(trip['dropoff'], draft?.destination),
      stops: [
        if (stops is List)
          for (final s in stops) place(s, null),
      ],
      categoryId: category,
      categoryName:
          draft?.categoryName ?? categoryLabel?.call(category) ?? category,
      categoryImage: draft?.categoryImage ?? '',
      price: fare == null
          ? (draft?.price ?? 0)
          : fare.amountMinor / Money.minorPerMajor(fare.currency),
      // PROMOTIONS price (0.18.213): the booked trip's own Movera-paid
      // discount fare line (held at booking); the fare stays full.
      moveraDiscountMinor: fare == null
          ? (draft?.moveraDiscountMinor ?? 0)
          : TripDiscount.minorOf(
              trip,
              currency: fare.currency,
              fareMinor: fare.amountMinor,
            ),
      currency: fare?.currency ?? draft?.currency ?? Money.defaultCurrency,
      // The SERVER's method, never the draft's: the draft only names it.
      paymentMethod: draft != null && draft.paymentBrand == brand
          ? draft.paymentMethod
          : cardName?.call(brand) ??
                appMethodName(brand) ??
                RidePaymentMethod.labelOf(brand),
      paymentBrand: brand,
      cardOffMinor: TripDiscount.cardOffOf(trip),
      cardRenewal: CardRenewal.fromWire(trip['cardRenewal']),
      status: statusOf(trip['status']),
      // v0.18.152 (bookLater.liveFixes.driverShown): a list driver holds
      // the ride; no driver details until he drives to the pickup.
      assignedByServer: trip['driverAssigned'] == true,
      driver: driver is Map
          ? ReservationDriver.tryParse({...driver, 'id': driver['driverId']})
          : null,
      note: draft?.note,
      cancellationActor: switch (actor) {
        'rider' => TripCancellationActor.rider,
        'driver' => TripCancellationActor.driver,
        'admin' => TripCancellationActor.admin,
        'system' => TripCancellationActor.system,
        _ => null,
      },
      cancelledAt: cancellation is Map
          ? WireTime.tryParse(cancellation['at'])
          : null,
      cancellationFee: cancelFee,
      // Booked elsewhere or before this start: the clock of the pickup's own
      // zone; none known = none said.
      timeZone:
          draft?.timeZone ?? RiderZones.find(pickup.lat, pickup.lng)?.timeZone,
      // v0.18.92 (BQ-M22): the server's cancel preview of the booked ride.
      cancelPreview: CancelPreview.fromWire(
        trip['cancelPreview'],
      )?.onDevice(ServerClock.toDevice),
    );
  }
}

/// One booking or change as it was first sent: its key and its exact body.
class _Sent {
  _Sent({
    required this.attempt,
    required this.account,
    required this.path,
    required this.body,
    required this.signIn,
    this.draft,
  });

  final BookingAttempt attempt;

  /// The sign-in it was sent under: its answer is kept only in that one.
  final int signIn;

  /// Whose request it is; it never goes out under another account.
  final String? account;

  /// The server refused once to show the ride it booked.
  bool readRefused = false;

  /// The HTTP status of the last answer (200: the same later ride already
  /// booked, contract 0.18.247 bookLater.sameBooked).
  int? status;

  bool isOf(String? now) => account != null && account == now;

  final String path;
  final Map<String, dynamic> body;

  /// The booked draft (null for a change).
  final ReservationDraft? draft;
}
