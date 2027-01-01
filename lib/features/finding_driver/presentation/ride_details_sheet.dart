import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:movera_rider/features/guest_booking/presentation/guest_name_line.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/rider_look/rider_trip_look.dart';

import 'ride_details/ride_details_route.dart';
import 'ride_details/ride_details_row.dart';
import 'ride_details/ride_details_style.dart';

/// The route and the money of the current ride. c4 redesign (approved
/// mock-up 2026-12-18, c4-ridedetails-en/sv.png): white sheet, title left
/// with "×", route with Edit links, 48 px receipt rows (Price, Payment,
/// Faster pickup), a grey Cancel trip button and a black Close button.
class RideDetailsSheet extends StatelessWidget {
  const RideDetailsSheet({
    super.key,
    required this.pickupAddress,
    required this.destinationAddress,
    this.stops = const <RouteStop>[],
    required this.rideType,
    required this.price,
    this.currency = Money.defaultCurrency,
    required this.paymentMethod,
    required this.notes,
    this.allowCancel = true,
    required this.onCancelTrip,
    this.cancelLabel,
    this.onMovePickup,
    this.onEditPickup,
    this.onEditDestination,
    this.onAddStop,
    this.rideId,
    this.onChangePayment,
    this.onFasterPickup,
    this.fasterPickupOn,
    this.priceListenable,
    this.paymentListenable,
    this.paymentOpening,
  });

  /// c4 / mock-up (a): the Payment row opens the payment list (null = the
  /// row shows the method without "›").
  final VoidCallback? onChangePayment;

  /// c4: the "Faster pickup · Add money ›" row (null hides it).
  final VoidCallback? onFasterPickup;

  /// Whether that row stands there now, while the sheet is open (a raise
  /// ends when a driver is found); null = as long as [onFasterPickup].
  final ValueListenable<bool>? fasterPickupOn;

  /// The ride's price while the sheet is open (the server may change it);
  /// null = [price] in [currency].
  final ValueListenable<Money>? priceListenable;

  /// The ride's current method while the sheet is open (after a switch);
  /// null = [paymentMethod].
  final ValueListenable<String>? paymentListenable;

  /// True while the payment list is on its way: the row shows a ring.
  final ValueListenable<bool>? paymentOpening;

  /// Guest booking R6: the ride, for its guest line; null = this session's.
  final String? rideId;

  final String pickupAddress;
  final String destinationAddress;
  final List<RouteStop> stops;
  final String rideType;
  final double price;

  /// ISO-4217 code of [price].
  final String currency;
  final String paymentMethod;
  final RideNotes notes;
  final bool allowCancel;
  final VoidCallback onCancelTrip;

  /// Owner 2026-11-23 (screen 3): the red row's words; on board "Avsluta
  /// resan här" (end early), else "Avboka resan".
  final String? cancelLabel;

  /// Owner 2026-11-23: "Flytta upphämtning" as a row of the menu where the
  /// pickup may move (null hides it).
  final VoidCallback? onMovePickup;

  /// v0.18.143: the pencil on the pickup; no longer shown (owner
  /// 2026-12-19). Moving the pickup is the [onMovePickup] row.
  final VoidCallback? onEditPickup;

  /// The pencil on the destination (the route screen).
  final VoidCallback? onEditDestination;

  /// The "+" under the destination (the route screen with a new stop).
  final VoidCallback? onAddStop;

  /// Opens the sheet; each action gets the sheet's context (to close it
  /// before the next screen). v0.18.143 (owner 2026-11-20): the same sheet
  /// while searching, while the driver is coming and during the trip.
  static Future<void> open(
    BuildContext context, {
    required String pickupAddress,
    required String destinationAddress,
    List<RouteStop> stops = const <RouteStop>[],
    required String rideType,
    required double price,
    String currency = Money.defaultCurrency,
    required String paymentMethod,
    required RideNotes notes,
    bool allowCancel = true,
    required void Function(BuildContext sheet) onCancelTrip,
    String? cancelLabel,
    void Function(BuildContext sheet)? onMovePickup,
    void Function(BuildContext sheet)? onEditPickup,
    void Function(BuildContext sheet)? onEditDestination,
    void Function(BuildContext sheet)? onAddStop,
    String? rideId,
    void Function(BuildContext sheet)? onChangePayment,
    void Function(BuildContext sheet)? onFasterPickup,
    ValueListenable<Money>? priceListenable,
    ValueListenable<String>? paymentListenable,
    ValueListenable<bool>? paymentOpening,
  }) => MoveraSheet.show<void>(
    context: context,
    builder: (sheet) => RideDetailsSheet(
      pickupAddress: pickupAddress,
      destinationAddress: destinationAddress,
      stops: stops,
      rideType: rideType,
      price: price,
      currency: currency,
      paymentMethod: paymentMethod,
      notes: notes,
      allowCancel: allowCancel,
      onCancelTrip: () => onCancelTrip(sheet),
      cancelLabel: cancelLabel,
      onMovePickup: onMovePickup == null ? null : () => onMovePickup(sheet),
      onEditPickup: onEditPickup == null ? null : () => onEditPickup(sheet),
      onEditDestination: onEditDestination == null
          ? null
          : () => onEditDestination(sheet),
      onAddStop: onAddStop == null ? null : () => onAddStop(sheet),
      rideId: rideId,
      onChangePayment: onChangePayment == null
          ? null
          : () => onChangePayment(sheet),
      onFasterPickup: onFasterPickup == null
          ? null
          : () => onFasterPickup(sheet),
      priceListenable: priceListenable,
      paymentListenable: paymentListenable,
      paymentOpening: paymentOpening,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    final l10n = context.l10n;
    return RiderSheetBody(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 16 + inset),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 18),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.rideDetails,
                        style: RideDetailsStyle.title(),
                      ),
                    ),
                    GestureDetector(
                      key: const ValueKey('ride-details-close'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.pop(context),
                      child: Tooltip(
                        message: l10n.close,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.close,
                            size: 24,
                            color: RideDetailsStyle.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              GuestNameLine(
                tripId: rideId ?? AppScope.instance.ride.rideId,
                padding: const EdgeInsets.only(bottom: 12),
              ),
              RideDetailsRoute(
                pickupAddress: pickupAddress,
                destinationAddress: destinationAddress,
                stops: stops,
                onEditDestination: onEditDestination,
                onAddStop: onAddStop,
              ),
              const SizedBox(height: 18),
              if (onMovePickup != null)
                RideDetailsRow(
                  key: const ValueKey('ride-details-move-pickup'),
                  leading: const Icon(
                    Icons.open_with_rounded,
                    size: 18,
                    color: RideDetailsStyle.ink,
                  ),
                  label: l10n.movePickup,
                  value: '',
                  onTap: onMovePickup,
                ),
              _price(),
              _payment(context),
              if (onFasterPickup != null)
                ListenableBuilder(
                  listenable: Listenable.merge([fasterPickupOn]),
                  builder: (_, _) => fasterPickupOn?.value ?? true
                      ? RideDetailsRow(
                          key: const ValueKey('ride-details-faster-pickup'),
                          label: l10n.rideDetailsFasterPickup,
                          value: l10n.rideDetailsAddMoney,
                          onTap: onFasterPickup,
                        )
                      : const SizedBox.shrink(),
                ),
              const Divider(height: 1, color: RideDetailsStyle.hairline),
              if (!notes.isEmpty) ...[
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
                          color: RideDetailsStyle.cancelFill,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          RideNotes.labelFor(label),
                          style: RideDetailsStyle.link(),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 32),
              if (allowCancel) ...[
                _button(
                  key: const ValueKey('ride-details-cancel'),
                  label: cancelLabel ?? l10n.cancelTrip,
                  fill: RideDetailsStyle.cancelFill,
                  text: RideDetailsStyle.cancelText,
                  onTap: onCancelTrip,
                ),
                const SizedBox(height: RideDetailsStyle.buttonGap),
              ],
              _button(
                key: const ValueKey('ride-details-close-button'),
                label: l10n.close,
                fill: RideDetailsStyle.ink,
                text: Colors.white,
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _price() => ListenableBuilder(
    listenable: Listenable.merge([priceListenable]),
    builder: (context, _) => RideDetailsRow(
      key: const ValueKey('ride-details-price'),
      label: context.l10n.rideDetailsPrice,
      value: switch (priceListenable?.value) {
        final now? => formatMajor(now.major, now.currency),
        null => formatMajor(price, currency),
      },
    ),
  );

  Widget _payment(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([paymentListenable, paymentOpening]),
    builder: (context, _) => RideDetailsRow(
      key: const ValueKey('ride-details-payment'),
      label: context.l10n.navPayment,
      // Pay in car shown in the app language (rider-u231).
      value: paymentLabelFor(paymentListenable?.value ?? paymentMethod),
      onTap: onChangePayment,
      opening: paymentOpening?.value ?? false,
    ),
  );

  Widget _button({
    required Key key,
    required String label,
    required Color fill,
    required Color text,
    required VoidCallback onTap,
  }) => SizedBox(
    key: key,
    width: double.infinity,
    height: RideDetailsStyle.buttonHeight,
    child: Material(
      color: fill,
      borderRadius: BorderRadius.circular(RideDetailsStyle.buttonRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        // Owner: no tap circles, the real look.
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: RideDetailsStyle.button(text),
          ),
        ),
      ),
    ),
  );
}

/// A value the page behind owns, for the open sheet: read new at every sign
/// of [_signs], never kept as a copy.
class RideDetailsValue<T> implements ValueListenable<T> {
  const RideDetailsValue(this._read, this._signs);

  final T Function() _read;
  final Listenable _signs;

  @override
  T get value => _read();

  @override
  void addListener(VoidCallback listener) => _signs.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _signs.removeListener(listener);
}
