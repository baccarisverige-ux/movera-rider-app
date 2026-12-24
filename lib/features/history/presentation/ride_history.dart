import 'package:movera_rider/shared/widgets/button_min_height.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/calls/presentation/call_window_gate.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/presentation/expandable_ride_card.dart';
import 'package:movera_rider/features/history/presentation/trip_details_page.dart';
import 'package:movera_rider/features/history/presentation/past_ride_route_map.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/history/presentation/ride_history_result.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/safety/presentation/ride_check_trip_entry.dart';
import 'package:movera_rider/features/history/application/on_demand_history_controller.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/domain/ride_history_repository.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_widgets.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/design_system/movera_loader.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/design_system/movera_hit_area.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/l10n/l10n.dart';

class RideHistory extends StatefulWidget {
  const RideHistory({
    super.key,
    this.reservations,
    this.onDemandReader,
    this.onDemandPageReader,
    this.receiptLoader,
    this.pathLoader,
    this.initialTab = 0,
    this.showBackButton = true,
    this.onStartBooking,
    this.expandableCards = false,
    this.onRebook,
    this.summaryLoader,
    this.detailsSource,
  });

  /// P1b: the trip details page's server (tests give their own).
  final TripDetailsSource? detailsSource;

  /// RIDES-EXPAND (owner mockup 2026-12-10): ride cards open in place (the
  /// first of each list open) with the route, Rebook and Get help, instead
  /// of the ride sheet. Off until the owner approves the mockup.
  final bool expandableCards;

  /// RIDES-EXPAND: "Rebook" on an open card (same pickup and drop-off).
  final ValueChanged<Reservation>? onRebook;

  /// RIDES-EXPAND: the trip's length and time for the map pill.
  final Future<RideRouteSummary?> Function(String tripId)? summaryLoader;

  /// ACTIVITY-TAB (owner 2026-12-08): the inner tab shown first (0
  /// Upcoming, 1 Completed, 2 Cancelled). Home's Activity tab opens on
  /// Completed; every other opener keeps today's Upcoming.
  final int initialTab;

  /// False on Home's Activity tab (a tab, not a pushed page: no back
  /// arrow). True everywhere else, as today.
  final bool showBackButton;

  /// "Book a ride" on the empty Completed / Cancelled list. Null (pushed
  /// page, today): the page pops with [startBookingResult] and the opener
  /// starts booking. Home's Activity tab gives the same flow here, since
  /// popping there would pop Home.
  final VoidCallback? onStartBooking;

  /// Pop result asking the opener to start a booking (D-026). The side menu
  /// answers it by opening Home's destination sheet.
  static const startBookingResult = rideHistoryStartBookingResult;

  final ReservationController? reservations;
  final Future<List<Reservation>> Function()? onDemandReader;

  /// One page of on-demand history (null cursor = newest). Wins over
  /// [onDemandReader]; the default reads the repository page by page.
  final Future<RideHistoryPage> Function(String? cursor)? onDemandPageReader;

  /// `GET /trips/{tripId}/receipt` (tests give their own).
  final Future<ServerReceipt?> Function(String rideId)? receiptLoader;

  /// BQ-V16: `GET /trips/{tripId}/path` for the past ride's map (tests
  /// give their own).
  final Future<TripPath?> Function(String tripId)? pathLoader;

  @override
  State<RideHistory> createState() => _RideHistoryState();
}

class _RideHistoryState extends State<RideHistory> {
  static const Color _ink = Color(0xFF1D252C);
  static const Color _muted = Color(0xFF5C656C);
  static const Color _line = Color(0xFFE7EBEE);
  static const Color _accent = Color(0xFF2D5878);
  static const Color _cta = Color(0xFF11181D);
  static const OnDemandHistoryController _onDemandController =
      OnDemandHistoryController();
  late final ReservationController _reservations;
  List<Reservation> _onDemand = const [];
  bool _onDemandLoading = true;
  bool _onDemandFailed = false;

  /// RIDES-EXPAND: per tab, the cards the rider opened or closed (the
  /// first card is open until closed).
  final Map<int, Set<String>> _toggled = {};

  /// Cursor of the next older page; null when all pages are shown.
  String? _nextCursor;
  bool _moreLoading = false;
  bool _moreFailed = false;

  /// Bumped on every first-page read so a late older page is dropped.
  int _generation = 0;

  late int _tab = widget.initialTab.clamp(0, 2);

  @override
  void initState() {
    super.initState();
    _reservations = widget.reservations ?? AppScope.instance.reservations;
    _reservations.addListener(_onReservations);
    _loadOnDemand();
  }

  @override
  void dispose() {
    _reservations.removeListener(_onReservations);
    super.dispose();
  }

  void _onReservations() {
    if (mounted) setState(() {});
  }

  Future<RideHistoryPage> _readPage(String? cursor) async {
    final pageReader = widget.onDemandPageReader;
    if (pageReader != null) return pageReader(cursor);
    final reader = widget.onDemandReader;
    if (reader != null) return RideHistoryPage(await reader());
    return _onDemandController.loadPage(cursor: cursor);
  }

  /// The newest page; it shows as soon as it arrives.
  Future<void> _loadOnDemand() async {
    if (!mounted) return;
    final generation = ++_generation;
    if (!_onDemandLoading || _onDemandFailed) {
      setState(() {
        _onDemandLoading = true;
        _onDemandFailed = false;
      });
    }
    try {
      final page = await _readPage(null);
      if (!mounted || generation != _generation) return;
      setState(() {
        _onDemand = page.items;
        _nextCursor = page.nextCursor;
        _moreLoading = false;
        _moreFailed = false;
        _onDemandLoading = false;
        _onDemandFailed = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _onDemandLoading = false;
        _onDemandFailed = true;
      });
    }
  }

  /// The next older page, read when the list nears its end.
  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (!mounted || cursor == null || _moreLoading) return;
    final generation = _generation;
    setState(() {
      _moreLoading = true;
      _moreFailed = false;
    });
    try {
      final page = await _readPage(cursor);
      if (!mounted || generation != _generation) return;
      final known = {for (final ride in _onDemand) ride.reservationId};
      setState(() {
        _onDemand = [
          ..._onDemand,
          ...page.items.where((ride) => !known.contains(ride.reservationId)),
        ];
        _nextCursor = page.nextCursor;
        _moreLoading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _moreLoading = false;
        _moreFailed = true;
      });
    }
  }

  Widget _moreRow() {
    if (_moreFailed) {
      return Padding(
        key: const ValueKey('history-more-failed'),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, size: 20, color: _muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.l10n.historyLoadFailed,
                style: _text(14, color: _muted),
              ),
            ),
            TextButton(
              onPressed: _loadMore,
              child: Text(
                context.l10n.retry,
                style: _text(14, weight: FontWeight.w600, color: _accent),
              ),
            ),
          ],
        ),
      );
    }
    // Built only when the list nears its end: read the next page then.
    if (!_moreLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
    }
    return const Padding(
      key: ValueKey('history-more-loading'),
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4, color: _accent),
        ),
      ),
    );
  }

  /// ACTIVITY-TAB (Fable 1): centred as today; on Home's tab layer (less
  /// room, above the bar) it scrolls when it does not fit, so its button
  /// can always be reached above the bar.
  Widget _tabFitted(Widget child) {
    if (RiderTabScope.maybeOf(context) == null) return Center(child: child);
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Center(child: child),
        ),
      ),
    );
  }

  TextStyle _text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = _ink,
    double? height,
    double? letterSpacing,
  }) {
    return moveraFont(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  void _openSchedule() {
    // rider-u124: Book for later is off in this build; say so at once.
    if (!AppScope.instance.bookLaterAvailable) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.resErrUnavailable)));
      return;
    }
    Navigator.push(context, BottomToTopTransition(const ScheduleRide()));
  }

  Future<void> _showHowItWorks() async {
    // NAV-12: the sheet closes with a choice and Schedule opens only after
    // its exit animation has finished (MoveraSheet.show waits for that).
    final schedule = await MoveraSheet.show<bool>(
      context: context,
      builder: (context) {
        // L-RIDER-LARGE-TEXT-20: at large text the sheet's words are taller
        // than the screen; they scroll (at 1.0 nothing changes).
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _line,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  context.l10n.scheduledRides,
                  style: _text(20, weight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.historyHowBody,
                  style: _text(14, color: _muted, height: 1.45),
                ),
                const SizedBox(height: 22),
                ButtonMinHeight(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _cta,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    child: Text(
                      context.l10n.scheduleARide,
                      style: _text(
                        16,
                        weight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (schedule == true && mounted) _openSchedule();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: top + 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                if (widget.showBackButton)
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded, color: _ink),
                    tooltip: context.l10n.back,
                  )
                else
                  // Same row height as with the arrow (48 pt).
                  const SizedBox(height: 48),
                const Spacer(),
                IconButton(
                  onPressed: _showHowItWorks,
                  icon: const Icon(Icons.info_outline_rounded, color: _ink),
                  tooltip: context.l10n.historyHow,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(
              context.l10n.rides,
              style: _text(34, weight: FontWeight.w700, letterSpacing: -0.8),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _tabLabel(context.l10n.upcoming, 0),
                _tabLabel(context.l10n.resCompleted, 1),
                _tabLabel(context.l10n.resCancelled, 2),
              ],
            ),
          ),
          const Divider(height: 1, color: _line),
          Expanded(
            // ACTIVITY-TAB (Fable 1): on Home's tab layer the lists and the
            // empty states end above the bar (the layer gives the bar room
            // as the bottom padding); pushed from the menu, full height as
            // today.
            child: Padding(
              padding: EdgeInsets.only(
                bottom: RiderTabScope.maybeOf(context) == null
                    ? 0
                    : MediaQuery.paddingOf(context).bottom,
              ),
              child: _tab == 0
                  ? _upcoming()
                  : _tab == 1
                  ? _completedList()
                  : _cancelledList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabLabel(String label, int index) {
    final selected = _tab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tab = index),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 6),
              child: Text(
                label,
                style: _text(
                  15,
                  weight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? _ink : _muted,
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 3,
              width: selected ? 36 : 0,
              decoration: BoxDecoration(
                color: _accent,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _upcoming() {
    final upcoming = _reservations.upcoming();
    if (upcoming.isEmpty) return _emptyUpcoming();
    // UI-19: cards are built lazily; the last item is the Schedule button.
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      itemCount: upcoming.length + 1,
      itemBuilder: (context, index) {
        if (index < upcoming.length) {
          final ride = upcoming[index];
          return ReservationHistoryCard(
            ride: ride,
            onTap: () {
              Navigator.push(
                context,
                RightToLeftTransition(
                  UpcomingReservationPage(
                    reservationId: ride.reservationId,
                    controller: _reservations,
                  ),
                ),
              );
            },
          );
        }
        return _scheduleButton();
      },
    );
  }

  Widget _scheduleButton() {
    return Column(
      children: [
        const SizedBox(height: 8),
        ButtonMinHeight(
          width: double.infinity,
          height: 54,
          child: OutlinedButton(
            onPressed: _openSchedule,
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink,
              side: const BorderSide(color: _line),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
            child: Text(
              context.l10n.scheduleARide,
              style: _text(16, weight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyUpcoming() {
    // L-RIDER-LARGE-TEXT-20: one scroll body that fills the page: the words
    // at the top and Schedule a ride at the bottom, as before; when they do
    // not fit together (large text, small phone), all of it scrolls instead
    // of the button running over the page's edge.
    return CustomScrollView(
      physics: const ClampingScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 20),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 140,
                        // Owner 2026-12-11: the owner's own picture (was
                        // schedule_timeline_exact_v3.png, kept: Book for later
                        // still shows it).
                        child: Image.asset(
                          'assets/images/rides_upcoming_empty.webp',
                          key: const ValueKey('rides-upcoming-empty-picture'),
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        context.l10n.noUpcomingRides,
                        style: _text(22, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        context.l10n.noUpcomingBody,
                        textAlign: TextAlign.center,
                        style: _text(14.5, color: _muted, height: 1.45),
                      ),
                      const SizedBox(height: 16),
                      MoveraHitArea(
                        label: context.l10n.learnHow,
                        onTap: _showHowItWorks,
                        child: ExcludeSemantics(
                          child: Text(
                            context.l10n.learnHow,
                            style: _text(
                              15,
                              weight: FontWeight.w600,
                              color: _accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                ButtonMinHeight(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    onPressed: _openSchedule,
                    style: FilledButton.styleFrom(
                      backgroundColor: _cta,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    child: Text(
                      context.l10n.scheduleARide,
                      style: _text(
                        16.5,
                        weight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _completedList() =>
      _combinedHistory(_reservations.completed(), completed: true);

  Widget _cancelledList() =>
      _combinedHistory(_reservations.cancelled(), completed: false);

  Widget _combinedHistory(
    List<Reservation> reservations, {
    required bool completed,
  }) {
    final rides = _onDemandController.combine(
      reservations,
      _onDemand,
      completed: completed,
    );
    return _reservationHistory(rides, completed: completed);
  }

  Widget _reservationHistory(
    List<Reservation> reservations, {
    required bool completed,
  }) {
    if (_onDemandLoading && reservations.isEmpty) {
      return Center(
        child: MoveraLoader(
          title: context.l10n.loadingRides,
          message: context.l10n.checkingHistory,
        ),
      );
    }
    if (_onDemandFailed && reservations.isEmpty) {
      return Center(
        child: MoveraEmptyState(
          icon: Icons.error_outline_rounded,
          title: context.l10n.historyLoadFailed,
          message: context.l10n.historyLoadFailedBody,
          actionLabel: context.l10n.retry,
          onAction: _loadOnDemand,
        ),
      );
    }
    if (reservations.isEmpty && _nextCursor == null) {
      return _tabFitted(
        MoveraEmptyState(
          icon: completed ? Icons.route_outlined : Icons.event_busy_outlined,
          title: completed
              ? context.l10n.noCompletedRides
              : context.l10n.noCancelledRides,
          message: completed
              ? context.l10n.noCompletedBody
              : context.l10n.noCancelledBody,
          actionLabel: context.l10n.bookARide,
          onAction:
              widget.onStartBooking ??
              () => Navigator.maybePop(context, RideHistory.startBookingResult),
        ),
      );
    }
    // UI-19: cards are built lazily; the last row reads older pages.
    final more = _nextCursor != null;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
      itemCount: reservations.length + (more ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == reservations.length) return _moreRow();
        final ride = reservations[index];
        if (widget.expandableCards) {
          final toggled = _toggled.putIfAbsent(_tab, () => <String>{});
          return ExpandableRideCard(
            key: ValueKey(
              'history-ride-${ride.reservationId.replaceFirst('ondemand-', '')}',
            ),
            ride: ride,
            expanded: (index == 0) != toggled.contains(ride.reservationId),
            onToggle: () => setState(() {
              if (!toggled.remove(ride.reservationId)) {
                toggled.add(ride.reservationId);
              }
            }),
            onRebook: () => widget.onRebook?.call(ride),
            onGetHelp: () => guardedPush(
              context,
              RightToLeftTransition(RideHelpScreen(ride: ride)),
            ),
            pathLoader: widget.pathLoader,
            summaryLoader: widget.summaryLoader,
            onDetails: () => guardedPush(
              context,
              RightToLeftTransition(
                TripDetailsPage(ride: ride, source: widget.detailsSource),
              ),
            ),
          );
        }
        return ReservationHistoryCard(
          // Test name for the device suite: the server trip id.
          key: ValueKey(
            'history-ride-${ride.reservationId.replaceFirst('ondemand-', '')}',
          ),
          ride: ride,
          onTap: () => _openHistoryRide(ride),
        );
      },
    );
  }

  void _openHistoryRide(Reservation ride) {
    if (!ride.reservationId.startsWith('ondemand-')) {
      Navigator.push(
        context,
        RightToLeftTransition(
          UpcomingReservationPage(
            reservationId: ride.reservationId,
            controller: _reservations,
          ),
          settings: const RouteSettings(name: AppRoutes.reservationUpcoming),
        ),
      );
      return;
    }
    MoveraSheet.show<void>(
      context: context,
      // RIDE-DETAILS (owner, TestFlight 96-98): no native interceptor under
      // the route map on iOS, or the rows after the map vanish once it
      // opens. The web still needs it over the HTML map.
      interceptPointers: kIsWeb,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: _line,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              ride.endedEarly
                  ? context.l10n.endedEarly
                  : ride.status.isCompleted
                  ? context.l10n.completedRide
                  : context.l10n.cancelledRide,
              style: _text(21, weight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            // BQ-V16: the route the car drove (GET /trips/{id}/path).
            PastRideRouteMap(
              tripId: ride.reservationId.substring('ondemand-'.length),
              pickup: ride.pickup,
              destination: ride.destination,
              height: 132,
              loader: widget.pathLoader,
            ),
            // v0.18.113 BQ-S13: Call driver until the server's callOpenUntil.
            if (ride.status.isCompleted && !ride.endedEarly)
              CallDriverAfterTrip(
                rideId: ride.reservationId.substring('ondemand-'.length),
              ),
            const SizedBox(height: 14),
            Text(
              ride.chargedFare != null
                  ? context.l10n.historyCharged(
                      rideNameFor(ride.categoryName),
                      ReservationFormat.price(ride),
                    )
                  : context.l10n.historyBooked(
                      rideNameFor(ride.categoryName),
                      ReservationFormat.price(ride),
                    ),
              key: const ValueKey('history-detail-price'),
              style: _text(15, weight: FontWeight.w700),
            ),
            if (ride.endedEarly) ...[
              const SizedBox(height: 5),
              Text(
                context.l10n.historyEndedEarly,
                style: _text(13.5, color: _muted),
              ),
            ],
            if (ride.noShowReversed) ...[
              const SizedBox(height: 5),
              Text(
                context.l10n.noShowReversedNoFee,
                key: const ValueKey('history-no-show-reversed'),
                style: _text(13.5, color: _muted),
              ),
              if (ride.refundedToWallet case final refund?) ...[
                const SizedBox(height: 5),
                Text(
                  context.l10n.refundedToWallet(
                    ReservationFormat.money(refund),
                  ),
                  style: _text(13.5, color: _muted),
                ),
              ],
            ],
            if (ride.cancellationFee case final fee?
                when fee.isPositive && !ride.noShowReversed) ...[
              const SizedBox(height: 5),
              Text(
                context.l10n.cancelFee(ReservationFormat.money(fee)),
                style: _text(13.5, color: _muted),
              ),
            ],
            const SizedBox(height: 5),
            Text(
              ReservationFormat.historyWhen(ride),
              style: _text(13.5, color: _muted),
            ),
            const SizedBox(height: 5),
            Text(
              context.l10n.paymentMethodLine(
                // rider-38: Wallet and Card in the app language too.
                L10n.isCashLabel(ride.paymentMethod)
                    ? context.l10n.payCash
                    : paymentLabelFor(ride.paymentMethod),
              ),
              style: _text(13.5, color: _muted),
            ),
            if (ride.cancellationReason?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 5),
              Text(
                context.l10n.reasonLine(
                  ReservationFormat.reasonLabel(ride.cancellationReason!),
                ),
                style: _text(13.5, color: _muted),
              ),
            ],
            // Live sweep 2026-11-02 M-11: the server's receipt (total, tip,
            // earlier fee, refund) for a paid trip.
            if (ride.status.isCompleted || ride.endedEarly) ...[
              const SizedBox(height: 12),
              ServerReceiptLines(
                key: const ValueKey('history-receipt'),
                rideId: ride.reservationId.substring('ondemand-'.length),
                loader: widget.receiptLoader,
                showEndedEarly: false,
                showTotal: true,
              ),
            ],
            // RC5: a Ride check on this trip, with its answers.
            RideCheckTripEntry(
              rideId: ride.reservationId.substring('ondemand-'.length),
              topSpacing: 14,
            ),
            const SizedBox(height: 6),
            // UI-07: the completion screen is not the only way to report a
            // problem with a ride.
            TextButton.icon(
              key: const ValueKey('history-get-help'),
              onPressed: () {
                Navigator.pop(context);
                guardedPush(
                  this.context,
                  RightToLeftTransition(
                    SelectIssue(ride: SupportController.rideFor(ride)),
                  ),
                );
              },
              icon: const Icon(Icons.help_outline_rounded),
              label: Text(context.l10n.getHelpWithRide),
            ),
          ],
        ),
      ),
    );
  }
}
