import 'dart:async';

import 'package:flutter/material.dart';
import 'package:movera_rider/app/router/home_history_observer.dart';
import 'package:movera_rider/core/contracts/trip_long_ride.dart';
import 'package:movera_rider/core/notifications/push_payload.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/active_ride/application/long_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_arrived_sheet.dart'
    show closeRouteByReference;
import 'package:movera_rider/features/active_ride/presentation/long_ride_sheet.dart';
import 'package:movera_rider/features/safety/application/ride_check_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/formatters/money.dart';

/// How "End the ride" from the question went.
enum LongRideEnd {
  /// The ride is over; [LongRidePrompt.onEnded] shows the summary.
  done,

  /// Nothing arrived and nothing is kept for later: the question stays.
  offline,

  /// The server said no; the screen told the rider why.
  refused,
}

/// Opens the longer-ride question over the live ride and closes it when it
/// is over (plan job 21).
///
/// Swiped down is no answer and sends nothing. While the question is open
/// it comes back with the reminder push, when the app is opened again and
/// when the ride screen opens again. A Ride Check question goes first.
class LongRidePrompt with WidgetsBindingObserver {
  LongRidePrompt({
    required this.controller,
    required this.context,
    required this.mayShow,
    required this.onEnd,
    required this.onEnded,
    required Stream<PushPayload> pushes,
    RideCheckController? rideCheck,
  }) : _rideCheck = rideCheck ?? RideCheckController.shared {
    WidgetsBinding.instance.addObserver(this);
    moveraNavigationEpoch.addListener(_later);
    _rideCheck.addListener(_later);
    _pushSub = pushes.listen(_onPush);
  }

  final LongRideController controller;

  /// The ride screen's context; null once it is gone.
  final BuildContext? Function() context;

  /// The rider is on board and nothing else is open or on its way.
  final bool Function() mayShow;
  final Future<LongRideEnd> Function() onEnd;
  final Future<void> Function() onEnded;
  final RideCheckController _rideCheck;
  late final StreamSubscription<PushPayload> _pushSub;

  Route<Object?>? _route;
  Future<void>? _closed;
  bool _swipedDown = false;
  bool _wasAway = false;
  bool _disposed = false;

  bool get _rideCheckOpen => _rideCheck.sessionFor(controller.tripId) != null;

  /// Every update of the trip: the newest question, and whether the rider
  /// is on board.
  void update(TripLongRide? question, {required bool onBoard}) {
    final before = controller.question;
    controller.take(question);
    final now = controller.question;
    if (now?.askId != before?.askId) _swipedDown = false;
    if (_closed == null) return _show();
    if (controller.busy != null) return;
    if (!onBoard) {
      unawaited(_close());
    } else if (!controller.isOpen) {
      unawaited(_close().then((_) => _tell(controller.newsAfter(null))));
    }
  }

  void _later() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => _show())
    ..ensureVisualUpdate();

  void _onPush(PushPayload push) {
    if (push.moment != PushPayload.longRideMoment ||
        push.routedRideId != controller.tripId) {
      return;
    }
    _askAgain();
  }

  void _askAgain() {
    _swipedDown = false;
    _show();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _wasAway = true;
    if (state == AppLifecycleState.resumed && _wasAway) {
      _wasAway = false;
      _askAgain();
    }
  }

  void _show() {
    final screen = context();
    if (_disposed ||
        screen == null ||
        _closed != null ||
        _swipedDown ||
        controller.busy != null ||
        !controller.isOpen ||
        _rideCheckOpen ||
        // L-BLOCKED-SHARE (contract riderModeration.runningRide): a blocked
        // rider's answer call is not open, so the server refuses Accept and
        // Continue; the app never shows a button the server refuses. With
        // no answer the agreed price stays (longRide.final).
        RiderModeration.noRideChanges ||
        !mayShow()) {
      return;
    }
    _closed =
        MoveraSheet.show<void>(
          context: screen,
          barrierColor: const Color(0x66000000),
          builder: (sheet) {
            _route = ModalRoute.of(sheet);
            return LongRideSheet(controller: controller, onChoice: _choose);
          },
        ).whenComplete(() {
          _closed = null;
          _route = null;
          if (controller.busy != null) return;
          controller.clearTrouble();
          // The Ride Check card closes what lies over it: that is not the
          // rider's swipe, so the question comes back after the card.
          if (controller.isOpen && !_rideCheckOpen) _swipedDown = true;
        });
  }

  Future<void> _close() async {
    final closed = _closed;
    closeRouteByReference(_route);
    await closed;
  }

  Future<void> _choose(LongRideChoice choice) async {
    if (choice != LongRideChoice.end) {
      final news = await controller.answer(choice);
      if (controller.isOpen) return _stillOpen();
      await _close();
      _tell(news);
      return;
    }
    controller.begin(LongRideChoice.end);
    final result = await onEnd();
    controller.finish(
      result == LongRideEnd.offline ? LongRideTrouble.offline : null,
    );
    if (result == LongRideEnd.offline) return _stillOpen();
    await _close();
    if (result == LongRideEnd.done) await onEnded();
  }

  /// The tap did not go through. The rider who swiped the sheet down
  /// meanwhile sees it again, with the reason.
  void _stillOpen() {
    if (_closed == null) _askAgain();
  }

  void _tell(LongRideNews? news) {
    final screen = context();
    final question = controller.question;
    if (_disposed || news == null || screen == null || question == null) return;
    final l10n = screen.l10n;
    final agreed = formatMoneyFull(question.agreedPrice);
    ScaffoldMessenger.maybeOf(screen)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: ValueKey('long-ride-${news.name}'),
          content: Text(switch (news) {
            LongRideNews.accepted => l10n.longRideAccepted(
              formatMoneyFull(question.maxPrice),
            ),
            LongRideNews.bankSaidNo => l10n.longRideBankSaidNo(agreed),
            LongRideNews.closed => l10n.longRideClosed(agreed),
          }),
          duration: const Duration(seconds: 8),
          showCloseIcon: true,
        ),
      );
  }

  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    moveraNavigationEpoch.removeListener(_later);
    _rideCheck.removeListener(_later);
    unawaited(_pushSub.cancel());
    // The ride's screen is gone: so is its question.
    final route = _route;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        closeRouteByReference(route);
        controller.dispose();
      })
      ..ensureVisualUpdate();
  }
}
