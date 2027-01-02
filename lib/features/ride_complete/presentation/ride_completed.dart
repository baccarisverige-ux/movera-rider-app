import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/favourites/favourite_drivers.dart';

import 'dart:async';

import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/app_update/ride_live_signal.dart';
import 'package:movera_rider/features/ride_complete/domain/tip_refused.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/ride_navigator.dart';
import 'package:movera_rider/core/api/mutation_attempt.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/core/constants/appassets.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/contracts/trip_status.dart';
import 'package:movera_rider/core/contracts/trip_transitions.dart';
import 'package:movera_rider/features/active_ride/application/active_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart'
    show isCashPayment;
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/add_tip.dart';
import 'package:movera_rider/features/ride_complete/presentation/driver_info.dart';
import 'package:movera_rider/features/ratings/domain/rating_tags.dart';
import 'package:movera_rider/features/ride_complete/presentation/give_review.dart';
import 'package:movera_rider/features/ride_complete/presentation/trip_detail.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_card.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/shared/widgets/realtime_connection_banner.dart';
import 'package:movera_rider/l10n/l10n.dart';

class RideCompleted extends StatefulWidget {
  const RideCompleted({
    super.key,
    this.status = RideStatus.tripCompleted,
    this.rideId,
    this.realtime,
    this.persistOnDemandState = true,
    this.feedbackAvailableOnCompletion = false,
    this.showConnectionBanner = true,
    this.onClose,
    this.controller,
    this.endedEarly,
    this.receiptLoader,
  });

  /// Reads the server's receipt for the trip details; tests inject one.
  /// Defaults to [ServerReceipt.load].
  final Future<ServerReceipt?> Function(String rideId)? receiptLoader;

  /// UI-01: the rider ended the trip on board. The summary says so and
  /// shows what they pay for the distance driven, instead of dropping them
  /// on Home. R-O6 (owner decision): it is the normal trip-end screen, with
  /// rating and tip, and the waybill marks the trip "Ended early" with the
  /// km driven. Contract v0.3.1 (`ratingAllowed`) lets the rider rate it.
  final EndedEarlyTrip? endedEarly;

  final RideStatus status;
  final String? rideId;

  /// Optional transport override keeps this surface testable while production
  /// uses the same RideRealtime seam as the active-ride screen.
  final RideRealtime? realtime;
  final bool persistOnDemandState;

  /// Scheduled rides do not currently expose payment lifecycle states, but
  /// completion itself is authoritative. This flag lets that flow offer
  /// optional rating/tip without fabricating paymentProcessing,
  /// paymentFinalized, or ratingPending events.
  final bool feedbackAvailableOnCompletion;

  final bool showConnectionBanner;
  final Future<void> Function(BuildContext context)? onClose;
  final RideCompleteController? controller;

  @override
  State<RideCompleted> createState() => _RideCompletedState();
}

int _completionRank(RideStatus status) {
  switch (status) {
    case RideStatus.tripCompleted:
      return 1;
    case RideStatus.paymentProcessing:
      return 2;
    case RideStatus.paymentFinalized:
      return 3;
    case RideStatus.ratingPending:
      return 4;
    default:
      return 0;
  }
}

class _RideCompletedState extends State<RideCompleted>
    with RideScreenLive<RideCompleted> {
  late final RideCompleteController _controller =
      widget.controller ?? AppScope.instance.rideComplete;
  StreamSubscription<RideRealtimeEvent>? _completionSub;
  late RideStatus _status;
  bool _leaving = false;
  double? _rating;
  RatingFeedback? _feedback;
  int? _tipMinor;

  /// The rating was saved; only the tip was refused (v0.18.10).
  bool _ratingSaved = false;

  /// What was rated then.
  String? _savedRating;

  /// What was rated, for every time the stars went out and no answer came.
  final Set<String> _unansweredRatings = {};

  /// The server kept an earlier rating and refused the one sent after it.
  bool _ratingRefused = false;

  /// The tip that went out after that refusal; the same one goes once.
  int? _sentTip;
  String? _submitError;
  final MutationAttempt _feedbackMutation = MutationAttempt('ride-feedback');
  String? _acceptedFeedbackIntent;
  bool _walletChargeRequested = false;

  /// G23: the server receipt's total once the trip details read it.
  Money? _serverTotal;

  /// G33: the server receipt once the trip details read it (its cashPaid
  /// is the pay-in-car amount after a reload).
  ServerReceipt? _serverReceipt;

  @override
  void initState() {
    super.initState();
    _status = widget.status;
    // An ended-early trip is terminal: no completion states will follow.
    if (widget.endedEarly != null) return;
    final rideId = widget.rideId?.trim();
    if (rideId == null || rideId.isEmpty) return;

    // Waiting stays subscribed until the replacement route is actually
    // disposed. If payment/rating advances during that handoff, RideSession
    // already has the newer authoritative completion state before this screen
    // gets its first frame. Start from that state instead of regressing to the
    // status captured when navigation began.
    if (widget.persistOnDemandState) {
      final session = AppScope.instance.ride;
      if (session.rideId?.trim() == rideId &&
          session.status.isCompletedSurface &&
          _completionRank(session.status) > _completionRank(_status)) {
        _status = session.status;
      }
      // rider-u179: a decline reconciled during the handoff.
      if (session.rideId?.trim() == rideId &&
          session.status == RideStatus.paymentFailed) {
        _status = RideStatus.paymentFailed;
        unawaited(_controller.markCompletedPaymentFailed(rideId));
      }
    }

    final realtime = widget.realtime ?? AppScope.instance.rideRealtime;
    _completionSub = realtime.subscribe(rideId).listen((event) {
      final status = event.status;
      // rider-u179: a declined card arrives as paymentFailed, which is not
      // a completion surface. It used to be dropped here, leaving the
      // rider on "Payment processing" and the trip filed as completed.
      if (!mounted || _leaving) return;
      // The server asks as the trip ends (or asked just before): the card
      // opens over this summary, also when the app was closed meanwhile.
      RideCheckController.shared.serverAsked(rideId, event.rideCheck);
      if (_status == RideStatus.paymentFailed) {
        // rider-r5-3: contract paymentTransitions has failed -> authorized
        // (a retried charge); a later authorized or captured payment moves
        // the summary and History forward. Nothing else leaves it.
        if (status == RideStatus.paymentProcessing ||
            status == RideStatus.paymentFinalized) {
          _onPaymentRetried(event, rideId, status);
        }
        return;
      }
      if (status == RideStatus.paymentFailed) {
        _onPaymentFailed(event, rideId);
        return;
      }
      if (!status.isCompletedSurface ||
          _completionRank(status) <= _completionRank(_status)) {
        return;
      }
      if (widget.persistOnDemandState) {
        AppScope.instance.ride.backendReconcile(
          status,
          id: event.tripId,
          version: event.version ?? event.sequence,
          updatedAt: event.serverTime ?? event.occurredAt,
        );
        unawaited(_controller.persistCompletedStatus(status, rideId: rideId));
      }
      setState(() => _status = status);
      _maybeChargeWallet();
    });
    _maybeChargeWallet();
  }

  void _onPaymentRetried(
    RideRealtimeEvent event,
    String rideId,
    RideStatus status,
  ) {
    if (widget.persistOnDemandState) {
      // Only a projection newer than the decline moves it on.
      final fresh = AppScope.instance.ride.backendReconcile(
        status,
        id: event.tripId,
        version: event.version ?? event.sequence,
        updatedAt: event.serverTime ?? event.occurredAt,
      );
      if (!fresh) return;
      unawaited(_controller.markPaymentRetried(rideId, status));
    }
    setState(() => _status = status);
  }

  void _onPaymentFailed(RideRealtimeEvent event, String rideId) {
    if (widget.persistOnDemandState) {
      AppScope.instance.ride.backendReconcile(
        RideStatus.paymentFailed,
        id: event.tripId,
        version: event.version ?? event.sequence,
        updatedAt: event.serverTime ?? event.occurredAt,
      );
      unawaited(_controller.markCompletedPaymentFailed(rideId));
    }
    setState(() => _status = RideStatus.paymentFailed);
  }

  /// D-022: a wallet-paid on-demand ride is deducted from the local wallet
  /// balance once it reaches a charged status. The debit itself belongs to
  /// the ride's lifecycle (ActiveRideController), which also debits when
  /// the rider leaves before then (rider-u180/u181) or ended the trip
  /// early (rider-u178); WalletController guards against charging the
  /// same ride twice.
  void _maybeChargeWallet() {
    if (!widget.persistOnDemandState || _walletChargeRequested) return;
    if (_completionRank(_status) <
        _completionRank(RideStatus.paymentFinalized)) {
      return;
    }
    final rideId = widget.rideId?.trim();
    if (rideId == null || rideId.isEmpty) return;
    _walletChargeRequested = true;
    unawaited(_controller.chargeCompletedWallet(rideId));
  }

  @override
  void dispose() {
    _completionSub?.cancel();
    super.dispose();
  }

  Future<void> _closeAndHome() => _leave(submitFeedback: true);

  /// Back (top-left and system) must never submit money-affecting feedback
  /// as a side effect of leaving. Only prompt when there is a selected
  /// rating or tip that would otherwise be silently discarded; with nothing
  /// selected there is nothing to lose, so leave immediately.
  Future<void> _handleBack() async {
    if (_leaving || !mounted) return;
    // RC5: an open Ride check card has to be answered first.
    if (RideCheckController.shared.blocks(widget.rideId)) return;
    if (_rating == null && _tipMinor == null) {
      await _leave(submitFeedback: false);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          context.l10n.leaveWithoutSending,
          style: moveraFont(fontWeight: FontWeight.w700),
        ),
        content: Text(
          context.l10n.leaveWithoutSendingBody,
          style: moveraFont(fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.stay),
          ),
          TextButton(
            key: const ValueKey('completion-leave-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.leave),
          ),
        ],
      ),
    );
    if (leave == true) {
      await _leave(submitFeedback: false);
    }
  }

  Future<void> _leave({required bool submitFeedback}) async {
    if (_leaving || !mounted) return;
    setState(() {
      _leaving = true;
      _submitError = null;
    });
    // rider-72: a refused feedback and a failed close are told apart. Only
    // the first keeps the rider here to try again; closing tolerates a
    // session the server already ended.
    final rated = _feedback?.intent ?? '$_rating';
    try {
      if (submitFeedback && (_rating != null || _tipMinor != null)) {
        final id = widget.rideId;
        if (id == null || id.trim().isEmpty) {
          throw StateError('Ride ID is missing.');
        }
        final feedbackIntent =
            '$id|${_rating?.toStringAsFixed(1) ?? ''}|${_tipMinor ?? ''}|${_feedback?.intent ?? ''}';
        if (_acceptedFeedbackIntent != feedbackIntent) {
          Future<void> send() => _controller.submitFeedback(
            rideId: id,
            // G8: a rating already saved is not sent again with a retried
            // tip.
            rating: _ratingSaved ? null : _rating,
            tipMinor: _tipMinor == _sentTip ? null : _tipMinor,
            tags: _feedback?.tags ?? const <String>[],
            comment: _feedback?.sentComment,
            // v0.18.155: the short review, with the name choice.
            review: _ratingSaved ? null : _feedback?.sentReview,
            showFirstName: _feedback?.showFirstName ?? true,
            dontMatchAgain:
                !_ratingSaved && (_feedback?.dontMatchAgain ?? false),
            idempotencyKey: _feedbackMutation.keyFor(feedbackIntent),
          );
          try {
            await send();
          } on TipRefusedAfterRating {
            rethrow;
          } catch (error) {
            // The answer to the stars was lost and they were sent again:
            // the server has them, so only the tip goes.
            if (_ratingSaved) rethrow;
            if (error is! ApiError || error.detail != 'already_rated') {
              if (_rating != null && _unanswered(error)) {
                _unansweredRatings.add(rated);
              }
              rethrow;
            }
            _ratingSaved = _ratingRefused = true;
            await send();
          }
          if (_ratingRefused) _sentTip = _tipMinor ?? _sentTip;
          _acceptedFeedbackIntent = feedbackIntent;
          _feedbackMutation.succeeded(feedbackIntent);
        }
        // Changed since the rating the server has ("Don't match again" too):
        // the change is not saved, and the rider is told so.
        final changed = _ratingRefused
            ? _unansweredRatings.length != 1 ||
                  !_unansweredRatings.contains(rated)
            : _savedRating != null && _savedRating != rated;
        if (changed) {
          _stayWithError();
          return;
        }
      }
    } on TipRefusedAfterRating catch (error) {
      // The rating is kept; the rider is told why the tip was not.
      if (!_ratingSaved) _savedRating = rated;
      _ratingSaved = true;
      _stayWithError(error.cause);
      return;
    } catch (error) {
      _stayWithError(error);
      return;
    }
    if (!mounted) return;
    try {
      final customClose = widget.onClose;
      if (customClose != null) {
        await customClose(context);
        return;
      }
      if (widget.persistOnDemandState && widget.rideId != null) {
        await _controller.closeCompletedRide(widget.rideId!);
      } else {
        _controller.close();
      }
    } catch (error) {
      AppLog.warning(
        'ride.complete.close_failed',
        extra: {'rideId': widget.rideId, 'error': error.toString()},
      );
      _stayWithError();
      return;
    }
    if (!mounted) return;
    // G9 live 2026-11-02: another active trip opens instead of Home.
    RideNavigator.home(
      context,
      status: RideStatus.closed,
      openActiveTrip: true,
    );
  }

  /// Whether [error] leaves open if the server took what was sent.
  static bool _unanswered(Object error) {
    final status = error is ApiError ? error.statusCode : null;
    return status == null || status == 408 || status >= 500;
  }

  void _stayWithError([Object? error]) {
    if (!mounted) return;
    final l10n = context.l10n;
    // v0.18.10 (`finish.tips`): a refused tip says why, in plain words.
    final tipText = error is ApiError
        ? switch (error.detail) {
            'tips_not_available' => l10n.tipsNotOnHere,
            'tip_amount_not_allowed' => l10n.tipAmountNotAllowed,
            'tip_already_given' => l10n.tipAlreadyGiven,
            'tip_not_allowed' => l10n.tipNotAllowed,
            'tip_cash_after_trip_off' => l10n.tipCashAfterTripOff,
            'tip_above_max' => l10n.tipAboveMax,
            _ => null,
          }
        : null;
    setState(() {
      _leaving = false;
      _submitError = tipText ?? l10n.feedbackSaveFailed;
    });
  }

  /// G23 (owner 2026-11-10 "rider summary always shows the final amount"):
  /// the amount in the hero, the same one the trip details show: the
  /// server receipt's total once read, the booked price until then. None
  /// for an ended-early trip whose hero already says what is paid.
  _HeroAmount? get _heroAmount {
    if (widget.endedEarly?.charged != null) return null;
    final trip = _controller.receiptWithServerTotal(
      _controller.receipt(rideId: widget.rideId),
      _serverTotal,
    );
    if (trip == null || trip.total.trim().isEmpty) return null;
    return _HeroAmount(
      label: trip.isFinal
          ? L10n.current.totalPayment
          : L10n.current.bookedPrice,
      value: trip.total,
    );
  }

  /// G33 (owner 2026-11-12 "Yes, clear line"; contract v0.18.78
  /// `finish.payInCarLine`): "Pay the driver {amount} in the car" on a
  /// completed trip paid in the car, {amount} = the projection's
  /// `finish.cashToCollect` (the cashDue the driver collected), after a
  /// reload the receipt's `cashPaid`. None for card / Apple Pay / wallet
  /// trips, when the amount is 0, or after an early end (rider end_early or
  /// a driver end with the rider on board: only "You pay").
  String? get _payInCarLine {
    if (widget.endedEarly != null) return null;
    final receipt = _serverReceipt;
    if (receipt != null && receipt.endedEarly) return null;
    final ride = _controller.payInCar(widget.rideId);
    final wire = ride?.cashToCollect;
    final Money? amount;
    final bool payInCar;
    if (ride != null && wire != null) {
      if (ride.endedEarly) return null;
      amount = wire;
      payInCar = isCashPayment(ride.paymentMethod);
    } else if (receipt != null) {
      amount = receipt.cashPaid;
      final method = receipt.paymentMethod;
      payInCar = method != null
          ? method == 'cash'
          : ride != null && isCashPayment(ride.paymentMethod);
    } else {
      return null;
    }
    if (!payInCar || amount == null || amount.amountMinor <= 0) return null;
    return L10n.current.payDriverInCar(formatMoney(amount));
  }

  _CompletionSpec get _spec {
    final endedEarly = widget.endedEarly;
    if (endedEarly != null) return _CompletionSpec.endedEarly(endedEarly);
    return _CompletionSpec.fromStatus(_status);
  }

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    final endedEarly = widget.endedEarly != null;
    // R-O6: an ended-early trip is over and its price known: rate now
    // (contract.json#ratingAllowed: rider, cancelled_by_rider via end_early).
    final canRate =
        (endedEarly &&
            TripRatingRules.allows(
              TripActor.rider,
              TripStatus.cancelledByRider,
              endedBy: 'end_early',
            )) ||
        _status == RideStatus.ratingPending ||
        (widget.feedbackAvailableOnCompletion &&
            _status == RideStatus.tripCompleted);
    final showFeedbackSurface = widget.persistOnDemandState || canRate;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _handleBack();
        }
      },
      child: _withRideCheck(
        Scaffold(
          backgroundColor: Colors.white,
          // Blue from the very top edge, behind the clock.
          body: RiderBlueTop(
            coverStatusBar: false,
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    child: Row(
                      children: [
                        _CircleAction(
                          label: context.l10n.back,
                          onTap: _handleBack,
                        ),
                        Expanded(
                          child: Text(
                            endedEarly
                                ? context.l10n.tripSummary
                                : context.l10n.rideSummary,
                            textAlign: TextAlign.center,
                            style: moveraFont(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: RiderLook.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  if (widget.showConnectionBanner)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: RealtimeConnectionBanner(
                        connection: AppScope.instance.realtime,
                      ),
                    ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                      child: Column(
                        children: [
                          _CompletionHero(
                            spec: spec,
                            amount: _heroAmount,
                            payInCar: _payInCarLine,
                          ),
                          if (showFeedbackSurface) ...[
                            const SizedBox(height: 14),
                            IgnorePointer(
                              key: const ValueKey('completion-feedback-lock'),
                              ignoring: !canRate || _leaving,
                              child: AnimatedOpacity(
                                key: const ValueKey('completion-feedback'),
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                opacity: canRate ? 1 : 0.52,
                                child: Column(
                                  children: [
                                    _SurfaceCard(
                                      child: RideCompletedGiveReview(
                                        onRatingChanged: (rating) =>
                                            _rating = rating,
                                        onFeedbackChanged: (feedback) =>
                                            _feedback = feedback,
                                      ),
                                    ),
                                    // Owner BL-Q4: mark this driver as a favourite (live).
                                    if (AppScope.instance.api.contractWire &&
                                        (widget.rideId?.trim().isNotEmpty ??
                                            false)) ...[
                                      const SizedBox(height: 14),
                                      _SurfaceCard(
                                        child: FavouriteDriverToggle(
                                          rideId: widget.rideId!.trim(),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 14),
                                    _SurfaceCard(
                                      child: RideCompletedAddTip(
                                        rideId: widget.rideId,
                                        onTipChanged: (amount) =>
                                            _tipMinor = amount,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              canRate
                                  ? context.l10n.ratingOptional
                                  : context.l10n.ratingAfterPayment,
                              key: const ValueKey('completion-feedback-status'),
                              textAlign: TextAlign.center,
                              style: moveraFont(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: RiderLook.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          const _BelongingsReminder(),
                          const SizedBox(height: 14),
                          _SurfaceCard(
                            child: RideCompletedDriverInfo(
                              rideId: widget.rideId,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _SurfaceCard(
                            child: RideCompletedTripDetail(
                              controller: _controller,
                              rideId: widget.rideId,
                              receiptLoader: widget.receiptLoader,
                              onServerReceipt: (receipt) {
                                if (!mounted) return;
                                setState(() {
                                  _serverTotal = receipt.riderTotal;
                                  _serverReceipt = receipt;
                                });
                              },
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (_submitError != null)
                            Text(
                              _submitError!,
                              key: const ValueKey('completion-submit-error'),
                              style: const TextStyle(color: Colors.red),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: SizedBox(
                      width: double.infinity,
                      height: MoveraTokens.buttonHeight,
                      child: FilledButton(
                        key: const ValueKey<String>('ride-completed-done'),
                        onPressed: _leaving ? null : _closeAndHome,
                        style: FilledButton.styleFrom(
                          backgroundColor: RiderLook.ink,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          context.l10n.done,
                          style: moveraFont(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// RC1: "dropped far away" opens as the trip ends, over the summary.
  Widget _withRideCheck(Widget screen) => Stack(
    children: [
      screen,
      Positioned.fill(child: RideCheckLayer(rideId: widget.rideId)),
    ],
  );
}

class _HeroAmount {
  const _HeroAmount({required this.label, required this.value});

  final String label;
  final String value;
}

class _CompletionHero extends StatelessWidget {
  const _CompletionHero({required this.spec, this.amount, this.payInCar});

  final _CompletionSpec spec;
  final _HeroAmount? amount;

  /// G33: "Pay the driver {amount} in the car", an instruction (ink, bold).
  final String? payInCar;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(19, 21, 19, 19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: RiderLook.cardShadow,
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: RiderLook.softButton,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: RiderStickerIcon(spec.sticker, size: 50),
          ),
          const SizedBox(height: 14),
          Text(
            spec.title,
            textAlign: TextAlign.center,
            style: moveraFont(
              fontSize: 23,
              fontWeight: FontWeight.w700,
              color: RiderLook.ink,
            ),
          ),
          if (amount case final amount?) ...[
            const SizedBox(height: 6),
            Text(
              amount.value,
              key: const ValueKey('completion-hero-amount'),
              textAlign: TextAlign.center,
              style: moveraFont(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: RiderLook.ink,
              ),
            ),
            Text(
              amount.label,
              key: const ValueKey('completion-hero-amount-label'),
              textAlign: TextAlign.center,
              style: moveraFont(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: RiderLook.muted,
              ),
            ),
          ],
          if (payInCar case final line?) ...[
            const SizedBox(height: 10),
            Text(
              line,
              key: const ValueKey('completion-pay-in-car'),
              textAlign: TextAlign.center,
              style: moveraFont(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: RiderLook.ink,
              ),
            ),
          ],
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Center(
              child: Text(
                spec.message,
                textAlign: TextAlign.center,
                style: moveraFont(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: RiderLook.muted,
                  height: 1.45,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: RiderLook.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                RiderStickerInRoom(spec.statusSticker, room: 18, size: 27),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    spec.statusLabel,
                    style: moveraFont(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: RiderLook.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BelongingsReminder extends StatelessWidget {
  const _BelongingsReminder();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.checkBelongings,
              style: moveraFont(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: RiderLook.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Image.asset(
            excludeFromSemantics: true,
            AppAssets.eyeEmoji,
            width: 20,
            height: 20,
            fit: BoxFit.contain,
          ),
        ],
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 19),
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: child,
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: RiderLook.softButton,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: const SizedBox.square(
            dimension: 48,
            child: Icon(
              Icons.arrow_back_ios_rounded,
              size: 18,
              color: RiderLook.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompletionSpec {
  const _CompletionSpec({
    required this.title,
    required this.message,
    required this.statusLabel,
    required this.sticker,
    required this.statusSticker,
  });

  final String title;
  final String message;
  final String statusLabel;
  final RiderSticker sticker;
  final RiderSticker statusSticker;

  factory _CompletionSpec.endedEarly(EndedEarlyTrip trip) {
    final charged = trip.charged;
    return _CompletionSpec(
      title: L10n.current.tripEndedEarly,
      message: charged == null
          ? L10n.current.endedEarlyBody
          : L10n.current.endedEarlyBodyAmount(formatMoney(charged)),
      statusLabel: charged == null
          ? L10n.current.paidByDistance
          : L10n.current.youPayAmount(formatMoney(charged)),
      sticker: RiderSticker.flag,
      statusSticker: RiderSticker.document,
    );
  }

  factory _CompletionSpec.fromStatus(RideStatus status) {
    switch (status) {
      case RideStatus.paymentFailed:
        return _CompletionSpec(
          title: L10n.current.termPaymentTitle,
          message: L10n.current.termPaymentNote,
          statusLabel: L10n.current.paymentNotCompleted,
          sticker: RiderSticker.card,
          statusSticker: RiderSticker.info,
        );
      case RideStatus.paymentProcessing:
        return _CompletionSpec(
          title: L10n.current.tripComplete,
          message: L10n.current.completeProcessingBody,
          statusLabel: L10n.current.paymentProcessing,
          sticker: RiderSticker.flag,
          statusSticker: RiderSticker.clock,
        );
      case RideStatus.paymentFinalized:
        return _CompletionSpec(
          title: L10n.current.tripComplete,
          message: L10n.current.completeConfirmedBody,
          statusLabel: L10n.current.paymentConfirmed,
          sticker: RiderSticker.flag,
          statusSticker: RiderSticker.check,
        );
      case RideStatus.ratingPending:
        return _CompletionSpec(
          title: L10n.current.tripComplete,
          message: L10n.current.completeRateBody,
          statusLabel: L10n.current.readyForFeedback,
          sticker: RiderSticker.flag,
          statusSticker: RiderSticker.star,
        );
      case RideStatus.tripCompleted:
      default:
        return _CompletionSpec(
          title: L10n.current.tripComplete,
          message: L10n.current.completeDefaultBody,
          statusLabel: L10n.current.tripCompleted,
          sticker: RiderSticker.flag,
          statusSticker: RiderSticker.check,
        );
    }
  }
}
