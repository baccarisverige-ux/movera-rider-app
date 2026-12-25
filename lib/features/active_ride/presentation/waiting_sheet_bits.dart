import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/app/theme/app_font.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/safety/application/safety_controller.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/core/contracts/ride_status.dart';
import 'package:movera_rider/features/safety/presentation/share_trip_sheet.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/app/deferred_screens.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/shared/accessibility/a11y.dart';
import 'package:movera_rider/shared/design_system/movera_empty_state.dart';
import 'package:movera_rider/shared/design_system/tokens.dart';
import 'package:movera_rider/features/wallet/domain/wallet_split.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/driver_arriving/presentation/driver_photo_avatar.dart';

String shortPickupPlace(String raw) {
  final value = L10n.place(raw);
  final noisy = RegExp(
    r'^(sweden|sverige|stockholms?\s*län|stockholm\s*county|'
    r'kommun|municipality|county|län|europe)$',
    caseSensitive: false,
  );
  final parts = value
      .split(RegExp(r'[,|]'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .where((part) => !RegExp(r'^\d{3,}(\s?\d{2})?$').hasMatch(part))
      .where((part) => !noisy.hasMatch(part))
      .toList();
  if (parts.isEmpty) {
    final fallback = value.trim();
    return fallback.length <= 42 ? fallback : '${fallback.substring(0, 40)}…';
  }
  if (parts.length == 1) {
    final only = parts.first;
    return only.length <= 42 ? only : '${only.substring(0, 40)}…';
  }
  final short = '${parts[0]}, ${parts[1]}';
  return short.length <= 48 ? short : '${short.substring(0, 46)}…';
}

TextStyle waitingText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
}) {
  return moveraFont(
    fontSize: size,
    fontWeight: weight,
    color: color ?? RiderLook.ink,
  );
}

class WaitingShareButton extends StatelessWidget {
  const WaitingShareButton({
    super.key,
    this.rideId,
    this.status,
    this.driverShown = true,
    this.here = false,
  });

  /// The round button of the driver sheet's head (owner 2026-12-25).
  final bool here;

  final String? rideId;

  /// The trip's status and whether the rider is shown a driver, where the
  /// screen knows them.
  final RideStatus? status;
  final bool driverShown;

  /// Contract `shareTrip.notLive`: a booked ride held in `accepted`, whose
  /// driver the rider is not shown yet, cannot be shared (409
  /// trip_not_live), so the button waits until the driver is on the way.
  ///
  /// Contract `shareTrip.statuses` / `shareTrip.rider`: hidden outside the
  /// live statuses (searching, before a driver, after the end), so a tap
  /// can never meet 409 trip_not_live. No status known = the in-trip panel.
  static bool canShare(RideStatus? status, {required bool driverShown}) {
    if (status == null) return true;
    if (status == RideStatus.driverAssigned) return driverShown;
    return _liveStatuses.contains(status);
  }

  static const Set<RideStatus> _liveStatuses = {
    RideStatus.driverArriving,
    RideStatus.driverWaiting,
    RideStatus.tripStarted,
    RideStatus.tripInProgress,
    RideStatus.approachingDropoff,
  };

  @override
  Widget build(BuildContext context) {
    // Listens, so a 403 share_trip_off hides it at once, not on the next
    // rebuild of the trip screen.
    final safety = SafetyController.shared;
    return ListenableBuilder(
      listenable: safety,
      builder: (context, _) => _button(context, safety),
    );
  }

  Widget _button(BuildContext context, SafetyController safety) {
    // Share my trip (contract v0.18.116 contract.json#shareTrip.setting):
    // the zone's switch decides (shareTrip.on = features.shareTrip, on by
    // default; hidden after a 403 share_trip_off). The phone's own Trip
    // share setting no longer gates it. The button opens the Share trip
    // sheet straight away.
    if (!safety.shareTripOn ||
        safety.shareRefusedFor(rideId ?? '') ||
        !canShare(status, driverShown: driverShown)) {
      return const SizedBox.shrink();
    }
    return Semantics(
      button: true,
      label: context.l10n.shareTrip,
      child: Material(
        color: here ? HereLook.button : RiderLook.softButton,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => showShareTripSheet(context, rideId: rideId),
          // rider-u64 / D5 (V39-7): the 48 px Android floor (the 20 px icon
          // was a 40 px target, then 44).
          child: SizedBox.square(
            dimension: A11y.minTap,
            child: here
                ? const Center(child: HereShareMark())
                : const Icon(
                    Icons.ios_share_rounded,
                    size: 20,
                    color: RiderLook.blueText,
                  ),
          ),
        ),
      ),
    );
  }
}

class WaitingRideDetailsCard extends StatelessWidget {
  const WaitingRideDetailsCard({
    super.key,
    required this.rideType,
    required this.pickupAddress,
    this.destinationAddress,
    this.inTrip = false,
    required this.paymentMethod,
    this.walletAmountMinor = 0,
    required this.price,
    this.currency = Money.defaultCurrency,
    this.onMore,
  });

  final String rideType;
  final String pickupAddress;
  final String? destinationAddress;
  final bool inTrip;
  final String paymentMethod;

  /// The part of [price] booked to the Movera Wallet, in öre.
  final int walletAmountMinor;
  final double price;

  /// ISO-4217 code of [price] (the trip's zone).
  final String currency;

  /// Null where the route cannot change (rider-u55): no ⋯ button.
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rideNameFor(rideType),
                  style: waitingText(
                    12,
                    weight: FontWeight.w500,
                    color: RiderLook.muted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  inTrip && destinationAddress?.trim().isNotEmpty == true
                      ? context.l10n.toPlace(
                          shortPickupPlace(destinationAddress!),
                        )
                      : context.l10n.meetAt(shortPickupPlace(pickupAddress)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: waitingText(
                    15,
                    weight: FontWeight.w600,
                  ).copyWith(height: 1.3),
                ),
                const SizedBox(height: 8),
                Text(
                  bookedPaymentLine(
                    // rider-u231: the method in the app language.
                    paymentMethod: paymentLabelFor(paymentMethod),
                    priceKr: price,
                    currency: currency,
                    walletMinor: walletAmountMinor,
                  ),
                  style: waitingText(
                    12,
                    weight: FontWeight.w500,
                    color: RiderLook.blueTextOnGrey,
                  ),
                ),
              ],
            ),
          ),
          if (onMore != null)
            IconButton(
              onPressed: onMore,
              icon: const Icon(Icons.more_horiz_rounded, color: RiderLook.ink),
              tooltip: context.l10n.rideDetails,
            ),
        ],
      ),
    );
  }
}

class WaitingDriverCard extends StatefulWidget {
  const WaitingDriverCard({
    super.key,
    required this.driver,
    this.rideId,
    required this.onOpenProfile,
    this.onCall,
    this.onMore,
  });

  final MatchedDriver? driver;
  final String? rideId;
  final VoidCallback onOpenProfile;

  /// Null: calls are off in the trip's zone (0.18.252 callsOn), no button.
  final VoidCallback? onCall;

  /// Null where the route cannot change (rider-u55): no ⋯ button.
  final VoidCallback? onMore;

  @override
  State<WaitingDriverCard> createState() => _WaitingDriverCardState();
}

class _WaitingDriverCardState extends State<WaitingDriverCard> {
  bool _openingChat = false;

  /// The ride's conversation, for the unread badge. It follows what the
  /// trip screen polls on the live wire (and what the demo ingests), so a
  /// message that arrives while this card is up shows at once.
  late MessagesController _messages = MessagesController.forRide(widget.rideId);

  @override
  void initState() {
    super.initState();
    _messages.addListener(_onMessagesChanged);
  }

  @override
  void didUpdateWidget(WaitingDriverCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rideId == widget.rideId) return;
    _messages.dispose();
    _messages = MessagesController.forRide(widget.rideId)
      ..addListener(_onMessagesChanged);
  }

  @override
  void dispose() {
    _messages.dispose();
    super.dispose();
  }

  void _onMessagesChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openChat(String? rideId, String driverName) async {
    if (_openingChat) return;
    _openingChat = true;
    try {
      await Navigator.push(
        context,
        BottomToTopTransition(
          chatScreen(driverName: driverName, rideId: rideId),
        ),
      );
    } finally {
      _openingChat = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final driver = widget.driver;
    final rideId = widget.rideId;
    final onOpenProfile = widget.onOpenProfile;
    final onCall = widget.onCall;
    final onMore = widget.onMore;
    if (driver == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          border: Border.all(color: MoveraTokens.line),
          borderRadius: BorderRadius.circular(20),
        ),
        child: MoveraEmptyState(
          drawing: RiderSticker.person.asset,
          title: context.l10n.driverDetailsUnavailable,
          message: context.l10n.driverDetailsUnavailableBody,
          compact: true,
        ),
      );
    }
    final d = driver;
    final unreadMessages = _messages.unreadCount;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        border: Border.all(color: MoveraTokens.line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: onOpenProfile,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // G2-D3: the driver's approved photo, else the
                    // Movera avatar.
                    DriverPhotoAvatar(
                      driver: d,
                      radius: 28,
                      fallback: (d.initial.isEmpty
                          ? const Icon(
                              Icons.person_outline_rounded,
                              size: 22,
                              color: Color(0xFF6E7881),
                            )
                          : Text(
                              d.initial,
                              style: waitingText(18, weight: FontWeight.w700),
                            )),
                    ),
                    if (d.ratingLabel != null)
                      Positioned(
                        left: 2,
                        right: 2,
                        bottom: -9,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: RiderLook.ink,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '★ ${d.ratingLabel}',
                            textAlign: TextAlign.center,
                            style: waitingText(
                              10,
                              weight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.displayFirstName,
                        style: waitingText(18, weight: FontWeight.w700),
                      ),
                      if (d.tripsLabel != null)
                        Text(
                          context.l10n.driverTripCount(d.tripCount!),
                          style: waitingText(12, color: RiderLook.muted),
                        ),
                      if (d.vehicleLabel.isNotEmpty)
                        Text(
                          d.vehicleLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: waitingText(
                            13,
                            weight: FontWeight.w500,
                            color: RiderLook.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (d.vehicleImageAsset != null)
                      Image.asset(
                        excludeFromSemantics: true,
                        d.vehicleImageAsset!,
                        height: 40,
                        width: 72,
                        fit: BoxFit.contain,
                      ),
                    if (d.plate != null) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: RiderLook.card,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: MoveraTokens.line),
                        ),
                        child: Text(
                          d.plate!,
                          style: waitingText(
                            14,
                            weight: FontWeight.w700,
                          ).copyWith(letterSpacing: 0.4),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Material(
                  color: RiderLook.card,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    key: const ValueKey('waiting-chat'),
                    onTap: () => _openChat(rideId, d.displayFirstName),
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                            color: RiderLook.ink,
                          ),
                          const SizedBox(width: 8),
                          // rider-u65: ellipsize rather than run under the
                          // call chip (Swedish, large text, unread badge).
                          Flexible(
                            child: Text(
                              context.l10n.message,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: waitingText(14, weight: FontWeight.w600),
                            ),
                          ),
                          if (unreadMessages > 0) ...[
                            const SizedBox(width: 7),
                            Container(
                              key: const ValueKey('waiting-chat-unread'),
                              constraints: const BoxConstraints(minWidth: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: RiderLook.blueText,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                unreadMessages > 99 ? '99+' : '$unreadMessages',
                                textAlign: TextAlign.center,
                                style: waitingText(
                                  10,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Calls off in the trip's zone (0.18.252 callsOn): no Call.
              if (onCall != null) ...[
                const SizedBox(width: 8),
                _IconChip(
                  key: const ValueKey('waiting-call'),
                  icon: Icons.phone_outlined,
                  onTap: onCall,
                  semanticLabel: context.l10n.callDriver,
                ),
              ],
              if (onMore != null) ...[
                const SizedBox(width: 8),
                _IconChip(
                  icon: Icons.more_horiz_rounded,
                  onTap: onMore,
                  semanticLabel: context.l10n.moreOptions,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class WaitingNotesAndPin extends StatelessWidget {
  const WaitingNotesAndPin({
    super.key,
    required this.notes,
    this.rideId,
    this.safetyRow = true,
  });

  /// False: the Safety Kit has its own row on that sheet.
  final bool safetyRow;

  final RideNotes notes;

  /// rider-u66: the screen's ride (a reservation's id on a scheduled live
  /// ride), which SOS, trip sharing and recording target. Null: the
  /// on-demand session's ride.
  final String? rideId;

  @override
  Widget build(BuildContext context) {
    final safety = SafetyController.shared;
    // The notes chips depend only on `notes` (this widget's own field), not
    // on SafetyController at all - building them once here, instead of
    // inside ListenableBuilder's builder, avoids rebuilding them on every
    // unrelated safety/PIN notification.
    final notesContent = notes.isEmpty
        ? const SizedBox.shrink()
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final label in notes.selected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: RiderLook.blueFill,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        RideNotes.labelFor(label),
                        style: waitingText(
                          12,
                          weight: FontWeight.w600,
                          color: RiderLook.blueTextOnGrey,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
    return ListenableBuilder(
      listenable: safety,
      child: notesContent,
      builder: (context, child) => _buildContent(context, safety, child!),
    );
  }

  Widget _buildContent(
    BuildContext context,
    SafetyController safety,
    Widget notesContent,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        notesContent,
        if (safety.loading || !safety.hasLoaded) ...[
          const SizedBox(height: 12),
          Text(
            context.l10n.loadingPin,
            style: waitingText(12, color: RiderLook.muted),
          ),
        ] else if (
        // R4: on movera-server the ride's PIN is the server's (the PIN
        // card above); an old on-phone setting shows no second box.
        safety.serverKeepsSettings && safety.preferences.pinRequired) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: RiderLook.card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  safety.pin.isAvailable
                      ? context.l10n.showPinToDriver
                      : context.l10n.pinUnavailable,
                  style: waitingText(12, color: RiderLook.muted),
                ),
                if (safety.pin.isAvailable)
                  Text(
                    safety.pin.pin,
                    style: waitingText(22, weight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ],
        if (safetyRow) ...[
          const SizedBox(height: 12),
          SafetyKitSheetRow(rideId: rideId ?? AppScope.instance.ride.rideId),
        ],
      ],
    );
  }
}

class _IconChip extends StatelessWidget {
  const _IconChip({
    super.key,
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: RiderLook.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(icon, size: 20, color: RiderLook.ink),
          ),
        ),
      ),
    );
  }
}
