import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:movera_rider/features/account_status/application/blocked_ride_watch.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/blocked_ride_check.dart';
import 'package:movera_rider/features/auth/presentation/sign_out_flow.dart';
import 'package:movera_rider/features/content/presentation/content_gate.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/safety/application/emergency_call_service.dart';
import 'package:movera_rider/features/support/presentation/support.dart';
import 'package:movera_rider/features/support/presentation/support_contact_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

/// v0.18.43 §64 (fix job 10, owner G16 Q16-1, `contract.json#blockedPairs.
/// riderLevels`): the rider's level screens. Paused: title, reason, end
/// date, Contact support, Sign out. Banned: the same without a date.
class AccountStatusScreen extends StatelessWidget {
  const AccountStatusScreen({
    super.key,
    required this.moderation,
    required this.onContactSupport,
    required this.onSignOut,
    this.bookedRides = const [],
    this.onViewBooked,
  });

  final RiderModeration moderation;
  final VoidCallback onContactSupport;
  final VoidCallback onSignOut;

  /// L-BOOKED-BLOCKED-RESTART (contract 0.18.246
  /// limitedSession.bookedRide): the rider's own booked rides that have not
  /// started, one line each with "View booked ride".
  final List<Reservation> bookedRides;
  final ValueChanged<Reservation>? onViewBooked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final paused = moderation.level == ModerationLevel.paused;
    final until = moderation.until;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Material(
      color: Colors.white,
      child: RiderBlueTop(
        child: SafeArea(
          // Job 19, F2: scrolls only when it does not fit (small phone, large
          // text), so the ways to reach Movera are never cut off.
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Same button and place as on "Update the app".
                        Align(
                          alignment: Alignment.centerRight,
                          child: SosButton(
                            onTap:
                                EmergencyCallService.shared.callEmergencyNumber,
                          ),
                        ),
                        const Spacer(),
                        // The drawing is 64 in the room of 56 the icon had.
                        SizedBox(
                          height: 56,
                          child: OverflowBox(
                            maxHeight: 64,
                            child:
                                (paused
                                        ? RiderPlainDrawing.accountPaused
                                        : RiderPlainDrawing.accountBlocked)
                                    .picture(64),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          paused
                              ? l10n.accountPausedTitle
                              : l10n.accountBlockedTitle,
                          key: const ValueKey('account-status-title'),
                          textAlign: TextAlign.center,
                          style: moveraFont(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: RiderLook.ink,
                          ),
                        ),
                        if (moderation.reason case final reason?) ...[
                          const SizedBox(height: 12),
                          Text(
                            reason,
                            key: const ValueKey('account-status-reason'),
                            textAlign: TextAlign.center,
                            style: moveraFont(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: RiderPlain.strong,
                            ),
                          ),
                        ],
                        if (paused && until != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            l10n.accountPausedUntil(
                              DateFormat.yMMMd(
                                locale,
                              ).add_Hm().format(until.toLocal()),
                            ),
                            key: const ValueKey('account-status-until'),
                            textAlign: TextAlign.center,
                            style: moveraFont(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: RiderLook.ink,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Text(
                          l10n.accountStatusBody,
                          textAlign: TextAlign.center,
                          style: moveraFont(
                            fontSize: 14,
                            color: RiderPlain.words,
                          ),
                        ),
                        for (final ride in bookedRides) ...[
                          const SizedBox(height: 16),
                          Text(
                            l10n.accountStatusBookedLine(
                              ReservationFormat.weekdayDate(
                                ride.pickupWallTime,
                              ),
                              ReservationFormat.time(ride.pickupWallTime),
                            ),
                            key: ValueKey(
                              'account-status-booked-${ride.reservationId}',
                            ),
                            textAlign: TextAlign.center,
                            style: moveraFont(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: RiderLook.ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            key: ValueKey(
                              'account-status-view-${ride.reservationId}',
                            ),
                            style: riderGreyButtonStyle(fontSize: 15),
                            onPressed: onViewBooked == null
                                ? null
                                : () => onViewBooked!(ride),
                            child: Text(l10n.accountStatusViewBooked),
                          ),
                        ],
                        // The booked rides never touch the button below.
                        if (bookedRides.isNotEmpty) const SizedBox(height: 24),
                        const Spacer(),
                        FilledButton(
                          key: const ValueKey('account-status-support'),
                          style: riderRoundButtonStyle(
                            height: 52,
                            fontSize: 15,
                          ),
                          onPressed: onContactSupport,
                          child: Text(l10n.accountStatusContactSupport),
                        ),
                        TextButtonTheme(
                          data: TextButtonThemeData(
                            style: TextButton.styleFrom(
                              textStyle: moveraFont(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          child: const SupportContactLines(),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          key: const ValueKey('account-status-sign-out'),
                          style: riderGreyButtonStyle(fontSize: 15),
                          onPressed: onSignOut,
                          child: Text(l10n.accountStatusSignOut),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Warning level: the rider rides; a banner says why (closable for now).
class ModerationWarningBanner extends StatelessWidget {
  const ModerationWarningBanner({
    super.key,
    required this.moderation,
    this.onClose,
  });

  final RiderModeration moderation;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const ValueKey('moderation-warning'),
      color: const Color(0xFFFFF4E5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            RiderIconSpot(RiderPlainDrawing.warning.asset, box: 24, size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.l10n.moderationWarningTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111111),
                    ),
                  ),
                  if (moderation.reason case final reason?)
                    Text(
                      reason,
                      style: const TextStyle(color: Color(0xFF333333)),
                    ),
                ],
              ),
            ),
            // No tooltip: the banner sits above the app's Navigator, where
            // there is no Overlay for one (found by the job 10 Home shot).
            if (onClose != null)
              Semantics(
                button: true,
                label: MaterialLocalizations.of(context).closeButtonLabel,
                child: InkResponse(
                  onTap: onClose,
                  radius: 22,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.close),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Android back while the paused / blocked screen shows. Stands above the app:
/// the app's own Navigator would else take it and go back behind the screen.
class ModerationBack extends StatefulWidget {
  const ModerationBack({super.key, required this.child});

  final Widget child;

  @override
  State<ModerationBack> createState() => _ModerationBackState();
}

class _ModerationBackState extends State<ModerationBack>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    // Before the app's own observer, so this one is asked first.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final pages = ModerationGate.pages;
    if (pages == null) return false;
    if (await pages.maybePop()) return true;
    if (!kIsWeb) await SystemNavigator.pop();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Puts the level over the whole app: paused / banned cover every screen;
/// a warning shows the banner on top until closed.
class ModerationGate extends StatefulWidget {
  const ModerationGate({super.key, required this.child});

  /// The pages above the paused / blocked screen; null when it is not shown.
  static NavigatorState? get pages => _pages.currentState;
  static final _pages = GlobalKey<NavigatorState>();

  /// Tests: the read of the level while the screen shows.
  @visibleForTesting
  static Future<void> Function()? debugReadLevel;

  final Widget child;

  @override
  State<ModerationGate> createState() => _ModerationGateState();
}

/// The paused / blocked screen with the level as it is now.
class _LevelPage extends StatefulWidget {
  const _LevelPage();

  @override
  State<_LevelPage> createState() => _LevelPageState();
}

class _LevelPageState extends State<_LevelPage> {
  @override
  void initState() {
    super.initState();
    // L-BOOKED-BLOCKED-RESTART: the own booked rides are read again when
    // the screen shows (contract 0.18.246: GET /rider/trips?kind=scheduled
    // stays open to a blocked rider).
    unawaited(AppScope.instance.reservations.refresh(now: true));
  }

  Future<void> _signOut() async {
    RiderModeration.current.value = RiderModeration.none;
    await signOutAndShowSignIn(navigator: moveraNavigatorKey.currentState);
  }

  /// Booked and not started: booked, a driver searched for, or accepted.
  /// A ride whose driver is on the way or there is going, not booked
  /// (server limitedSession.ts RIDE_GOING; 3B's read of ecccafad4).
  static const _notStarted = {
    ReservationStatus.scheduled,
    ReservationStatus.driverAssignmentPending,
    ReservationStatus.driverAssigned,
  };

  static List<Reservation> _booked() => [
    for (final ride in AppScope.instance.reservations.upcoming())
      if (_notStarted.contains(ride.status)) ride,
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      RiderModeration.current,
      AppScope.instance.reservations,
    ]),
    builder: (context, _) => AccountStatusScreen(
      moderation: RiderModeration.current.value,
      bookedRides: _booked(),
      onViewBooked: (ride) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          // Read and cancel only: the page hides every change for a
          // blocked rider (L-BLOCKED-SHARE, resPausedCancel).
          builder: (_) =>
              UpcomingReservationPage(reservationId: ride.reservationId),
        ),
      ),
      onContactSupport: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          // Job 19, F2 (owner "Yes, he can do that"): he may write too, on
          // the topics the server answers.
          builder: (_) => const SupportMessages(canWrite: true),
        ),
      ),
      onSignOut: _signOut,
    ),
  );
}

class _ModerationGateState extends State<ModerationGate> {
  RiderModeration? _closedWarning;
  final BlockedRideWatch _ride = BlockedRideWatch();

  @override
  void initState() {
    super.initState();
    RiderModeration.current.addListener(_watchRide);
    _ride.addListener(_cover);
    _watchRide();
  }

  @override
  void dispose() {
    RiderModeration.current.removeListener(_watchRide);
    _ride.removeListener(_cover);
    _levelTimer?.cancel();
    _ride.dispose();
    super.dispose();
  }

  void _watchRide() {
    RiderModeration.current.value.blocksRiding ? _ride.start() : _ride.stop();
    _cover();
  }

  /// Reads the level while the screen shows, so an ended block opens the app.
  Timer? _levelTimer;

  bool get _covers =>
      RiderModeration.current.value.blocksRiding && _ride.value == RideGoing.no;

  void _cover() {
    if (_covers == (_levelTimer != null)) return;
    if (_covers) {
      _levelTimer = Timer.periodic(const Duration(seconds: 60), (_) {
        final app = WidgetsBinding.instance.lifecycleState;
        if (app != null && app != AppLifecycleState.resumed) return;
        unawaited(
          (ModerationGate.debugReadLevel ??
              AppScope.instance.profile.readLevel)(),
        );
      });
    } else {
      _levelTimer?.cancel();
      _levelTimer = null;
      // The screen's own pages told Android who takes back; the app does now.
      unawaited(SystemNavigator.setFrameworkHandlesBack(true));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([RiderModeration.current, _ride]),
      builder: (context, child) {
        final moderation = RiderModeration.current.value;
        if (moderation.blocksRiding) {
          // Job 19, safety: never over a ride that is going (or may be).
          if (!_covers) return child!;
          // Support opens on top of the level screen (its own route).
          return Stack(
            children: [
              child!,
              // Its own navigator, so Contact support opens above it.
              Positioned.fill(
                child: HeroControllerScope.none(
                  // Own navigator under MaterialApp's: no shared HeroController.
                  child: Navigator(
                    // Kept when the level changes: a message half written to
                    // support stays (job 19, F2).
                    key: ModerationGate._pages,
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                      builder: (_) => const _LevelPage(),
                    ),
                  ),
                ),
              ),
              const Positioned.fill(child: BlockedRideCheck()),
            ],
          );
        }
        if (moderation.level == ModerationLevel.warning &&
            _closedWarning != moderation) {
          return Column(
            children: [
              SafeArea(
                bottom: false,
                child: ModerationWarningBanner(
                  moderation: moderation,
                  onClose: () => setState(() => _closedWarning = moderation),
                ),
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: child!,
                ),
              ),
            ],
          );
        }
        return child!;
      },
      child: widget.child,
    );
  }
}
