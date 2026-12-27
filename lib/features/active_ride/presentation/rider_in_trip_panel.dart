import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/ride_sheet_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/core/config/driver_profile_settings.dart';
import 'package:movera_rider/features/driver_profile/presentation/driver_on_way_card.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/matched_driver.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_selection/presentation/ride_labels.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/features/wallet/domain/wallet_split.dart';
import 'package:movera_rider/features/active_ride/application/long_ride_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/long_ride_accepted_line.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_sheet_bits.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart'
    show isCashPayment;
import 'package:movera_rider/shared/formatters/money.dart';

class RiderInTripPanel extends StatelessWidget {
  const RiderInTripPanel({
    super.key,
    required this.destinationAddress,
    required this.rideType,
    required this.paymentMethod,
    this.paymentName,
    this.walletAmountMinor = 0,
    required this.price,
    this.currency = Money.defaultCurrency,
    required this.driver,
    required this.rideId,
    this.status = RideStatus.tripInProgress,
    this.headline,
    required this.onOpenProfile,
    this.onCall,
    this.onMore,
    required this.onCancel,
    this.stopNote,
    this.stopPaused = false,
    this.moveraCredit,
    this.payInCar,
    this.paidInCar,
    this.longRide,
  });

  /// Whether the ride is paid in the car, from its method; null: the name
  /// in [paymentMethod] says it.
  final bool? paidInCar;
  bool get _inCar => paidInCar ?? isCashPayment(paymentMethod);

  /// Plan job 21: the longer-ride question of this trip, once asked.
  final LongRideController? longRide;

  /// Lane B job 1 (contract 0.18.209 `TripProjection.moveraCredit`, fixed
  /// when the trip starts; only when `money.moveraCredit.enabled` was ON in
  /// the trip's country): the part of the fare Movera pays the driver. The
  /// server may lower it (weekly cap, owner D6). Null = none, and the panel
  /// is today's.
  final Money? moveraCredit;

  /// Lane B job 1 (owner D4, wallet first): the server's pay-in-car amount
  /// (`TripProjection.cashToCollect`), shown as it is. Null when the
  /// projection does not carry it.
  final Money? payInCar;

  /// "Pay the driver {amount} in the car" on a pay-in-car trip with a
  /// Movera credit. The amount is the server's [payInCar]; only when the
  /// projection does not carry one it is the contract's cashDue (fare −
  /// wallet part − [moveraCredit], never below 0; contract.json
  /// #moveraCredit.cashDue). The credit itself is never worked out here.
  String? get _payInCarLine => payInCarLine(
    moveraCredit: moveraCredit,
    payInCar: payInCar,
    inCar: _inCar,
    price: price,
    currency: currency,
    walletAmountMinor: walletAmountMinor,
  );

  final String destinationAddress;
  final String rideType;
  final String paymentMethod;

  /// The method's full name ("Visa •••• 4242"); null = [paymentMethod]'s.
  final String? paymentName;

  /// The part of [price] booked to the Movera Wallet, in öre.
  final int walletAmountMinor;
  final double price;

  /// ISO-4217 code of [price] (the trip's zone).
  final String currency;
  final MatchedDriver? driver;
  final String? rideId;
  final RideStatus status;

  /// The live arrival time ("Arrive by 08:19") when known; otherwise the
  /// stage name is shown.
  final String? headline;
  final VoidCallback onOpenProfile;

  /// Null: calls are off in the trip's zone (0.18.252 callsOn), no button.
  final VoidCallback? onCall;

  /// Null where the route cannot change (rider-u55).
  final VoidCallback? onMore;
  final VoidCallback onCancel;

  /// v0.18.9 (G7 decision 4): the price of waiting at a stop, when the trip
  /// has stops ("Waiting at a stop: 4,50 kr/min").
  final String? stopNote;

  /// v0.18.108 (`contract.json#autoArrive.stops`, job C9b; owner
  /// decisions/driver-g7.md:84 "At the pickup AND at stops"): the server
  /// stopped the wait at the open stop (`stops[i].away`, the driver is away
  /// from it). Says so (texts.riderStopPaused); no amounts.
  final bool stopPaused;

  @override
  Widget build(BuildContext context) {
    final approaching = status == RideStatus.approachingDropoff;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Owner 2026-11-30 (v0.18.192 searchingSheet.sheet): no radar /
          // map animation at the top of any rider sheet (widget kept, unused).
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: RiderLook.softButton,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const RiderRideMarkIcon(
                            RiderRideMark.onTrip,
                            size: 14,
                            color: RiderLook.blueTextOnGrey,
                          ),
                          const SizedBox(width: 6),
                          // rider-u39: the label ellipsizes rather than
                          // overflow the pill (Swedish, large text).
                          Flexible(
                            child: Text(
                              approaching
                                  ? context.l10n.nearDestinationUpper
                                  : context.l10n.onTripUpper,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: waitingText(
                                11,
                                weight: FontWeight.w700,
                                color: RiderLook.blueTextOnGrey,
                              ).copyWith(letterSpacing: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      headline ??
                          (approaching
                              ? context.l10n.approachingDestination
                              : context.l10n.etaRideInProgress),
                      style: waitingText(23, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      shortPickupPlace(destinationAddress),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: waitingText(
                        14,
                        weight: FontWeight.w500,
                        color: RiderLook.sheetSubtitle,
                      ).copyWith(height: 1.35),
                    ),
                    if (stopNote case final note?) ...[
                      const SizedBox(height: 4),
                      Text(
                        note,
                        key: const ValueKey('in-trip-stop-price'),
                        style: waitingText(13, color: RiderLook.sheetSubtitle),
                      ),
                    ],
                    if (stopPaused) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.l10n.stopWaitingPausedDriverAway,
                        key: const ValueKey('in-trip-stop-paused'),
                        style: waitingText(
                          13,
                          weight: FontWeight.w600,
                          color: RiderLook.ink,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              WaitingShareButton(rideId: rideId),
            ],
          ),
          // Owner 2026-11-30: the green stage line on every rider sheet.
          const SizedBox(height: 12),
          SearchProgressLine(value: approaching ? 0.9 : 0.6),
          const SizedBox(height: 12),
          // One slim line: the destination is already the subtitle above.
          Text(
            '${rideNameFor(rideType)} · ${bookedPaymentLine(
              // rider-u231: the method in the app language.
              paymentMethod: paymentLabelFor(paymentMethod),
              priceKr: price,
              currency: currency,
              walletMinor: walletAmountMinor,
            )}',
            key: const ValueKey<String>('trip-summary-line'),
            // B8 (finder 2026-11-07): the line wraps; on one line the wallet
            // part and the amount were cut off at 320 px in French.
            style: waitingText(
              13.5,
              weight: FontWeight.w500,
              color: RiderLook.sheetSubtitle,
            ),
          ),
          if (longRide case final asked?)
            LongRideAcceptedLine(controller: asked),
          if (_payInCarLine case final line?) ...[
            const SizedBox(height: 6),
            Text(
              line,
              key: const ValueKey<String>('trip-pay-in-car'),
              style: waitingText(14, weight: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 14),
          // Owner 2026-11-23: the same driver card as before pickup during
          // the trip (contract.json#driverProfile; the profile read works
          // until 24 h after the end). Zone switch off: the old block.
          if (DriverProfileSettings.current.on)
            DriverOnWayCard(
              driver: driver,
              rideId: rideId,
              onOpenProfile: onOpenProfile,
              onCall: onCall,
              onMore: onMore,
            )
          else
            WaitingDriverCard(
              driver: driver,
              rideId: rideId,
              onOpenProfile: onOpenProfile,
              onCall: onCall,
              onMore: onMore,
            ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(15, 15, 15, 13),
            decoration: BoxDecoration(
              color: RiderLook.card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const RiderStickerInRoom(
                      RiderSticker.shield,
                      room: 18,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        context.l10n.tripSafety,
                        style: waitingText(14, weight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SafetyKitSheetRow(rideId: rideId, onGrey: true),
              ],
            ),
          ),
          // Owner 2026-11-23 (screen 3): "Avsluta resan här" lives in the
          // ⋯ menu as its last red row; without that menu it stays here.
          // Without a driver card (no driver data) the ⋯ is not shown,
          // so the end button stays reachable here.
          if (onMore == null || driver == null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const ValueKey<String>('active-trip-cancel'),
                onPressed: onCancel,
                icon: const Icon(Icons.close_rounded, size: 18),
                // UI-01: on board the trip ends early (paid by distance).
                label: Text(context.l10n.endTripHere),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFB42318),
                  side: const BorderSide(color: Color(0xFFE4B8B4)),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
              ),
            ),
          ],
          // Owner 2026-11-23: the games row at the bottom of the sheet.
          const SizedBox(height: 16),
          // Owner 2026-11-30 (decision 1): the same 3D card stack.
          RideSheetCardStack(
            rideId: rideId,
            paymentName: _inCar
                ? null
                : paymentName ?? paymentLabelFor(paymentMethod),
            onDetails: onMore,
          ),
        ],
      ),
    );
  }
}

/// "Pay the driver {amount} in the car" on a pay-in-car trip with a Movera
/// credit. The amount is the server's [payInCar]; only when the projection
/// does not carry one it is the contract's cashDue (fare − wallet part −
/// [moveraCredit], never below 0; contract.json #moveraCredit.cashDue). The
/// credit itself is never worked out here.
String? payInCarLine({
  required Money? moveraCredit,
  required Money? payInCar,
  required bool inCar,
  required double price,
  required String currency,
  required int walletAmountMinor,
}) {
  final credit = moveraCredit;
  if (credit == null || credit.amountMinor <= 0) return null;
  if (credit.currency != currency || !inCar) return null;
  final server = payInCar;
  if (server != null && server.currency == currency) {
    return L10n.current.payDriverInCar(formatMoney(server));
  }
  final fare = Money.fromLegacyMajor(price, currency).amountMinor;
  final due = fare - walletAmountMinor - credit.amountMinor;
  return L10n.current.payDriverInCar(
    formatMoney(Money(due < 0 ? 0 : due, currency)),
  );
}
