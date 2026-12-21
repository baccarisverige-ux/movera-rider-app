import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_booking_overlay.dart';

export 'package:movera_rider/features/pickup/presentation/set_pickup_booking_overlay.dart'
    show DeclinedChoice;

/// Owner decision "Confirm and search" (2026-11-07, "Chargement sur le
/// bouton"): after Confirm and search, Set pickup stays on screen with a
/// spinner on its button while the caller prices the pickup and books the
/// ride. The caller then either replaces Set pickup with the next screen
/// ([replaceWith], Finding your driver) or closes it ([close]) and shows its
/// message on the screen below, as before.
class SetPickupHold {
  SetPickupHold(this._route, [ValueNotifier<HeldBookingStage?>? stage])
    : stage = stage ?? ValueNotifier<HeldBookingStage?>(null);

  final Route<Object?> _route;

  /// Payment screens D-4a: what Set pickup shows over its map while a card,
  /// Apple Pay or Google Pay ride is booked (null: the page as before).
  final ValueNotifier<HeldBookingStage?> stage;

  /// D15-a/b/d: the veil, the spinner, the zoom-out, "Confirming your ride".
  void startConfirming() {
    if (stage.value is! HeldConfirming) stage.value = const HeldConfirming();
  }

  /// Owner 2026-12-20: the full-screen Searching look; completes once it
  /// has painted and (owner 2026-12-21, L-RIDER-SEARCH-ZOOMOUT) the map has
  /// zoomed out around the pickup, so the payment sheet rises after that.
  /// Never waits longer than [D15Timing.searchZoomMaxWait] for the zoom.
  /// Nothing when closed.
  ///
  /// Owner 2026-12-21 ("When no screen normal behave"): only a payment
  /// screen (wallet sheet, bank check) waits for the zoom-out; pass
  /// [waitForZoom] false before a card hold with no screen (the map still
  /// zooms out, the hold is not delayed). A later call with the default
  /// (e.g. right before a bank check) waits for what is left of the zoom.
  Future<void> startSearching({bool waitForZoom = true}) async {
    if (!isOpen) return;
    final current = stage.value;
    final HeldSearching searching;
    if (current is HeldSearching) {
      searching = current;
    } else {
      searching = HeldSearching(
        zoomed: Completer<void>(),
        zoomStarted: ValueNotifier<bool>(false),
      );
      stage.value = searching;
    }
    final binding = SchedulerBinding.instance;
    binding.ensureVisualUpdate();
    await binding.endOfFrame;
    if (!waitForZoom) return;
    final zoomed = searching.zoomed;
    if (zoomed == null || zoomed.isCompleted) return;
    if (!(searching.zoomStarted?.value ?? false)) return;
    await zoomed.future.timeout(D15Timing.searchZoomMaxWait, onTimeout: () {});
  }

  /// D15-e1: the declined sheet naming [card]; answers the rider's choice
  /// (Close when Set pickup is already gone).
  Future<DeclinedChoice> showDeclined(String card) {
    if (!isOpen) return Future.value(DeclinedChoice.close);
    final declined = HeldDeclined(
      card,
      overSearching: stage.value is HeldSearching,
    );
    stage.value = declined;
    return declined.choice.future;
  }

  /// Whether Set pickup is still on the stack.
  bool get isOpen => _route.isActive;

  /// Shows [next] in place of Set pickup: Set pickup stays under it until
  /// [next] has come in, then it is removed (no screen in between). When
  /// Set pickup is already gone, [next] is pushed on [fallback].
  Future<T?> replaceWith<T extends Object?>(
    NavigatorState fallback,
    Route<T> next,
  ) {
    final navigator = _route.navigator;
    if (navigator == null || !_route.isActive) return fallback.push(next);
    if (_route.isCurrent) return navigator.pushReplacement<T, Object?>(next);
    final shown = navigator.push(next);
    navigator.removeRoute(_route);
    return shown;
  }

  /// Closes Set pickup (as its own Confirm used to) and waits until it has
  /// gone, so what follows shows on the screen below. Nothing when closed.
  Future<void> close() async {
    final route = _route;
    final navigator = route.navigator;
    if (navigator == null || !route.isActive) return;
    if (!route.isCurrent) {
      navigator.removeRoute(route);
      return;
    }
    navigator.pop();
    if (route is TransitionRoute<Object?>) await route.completed;
  }
}
