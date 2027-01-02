import 'package:flutter/foundation.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/payments/data/card_action_confirmer.dart';
import 'package:movera_rider/features/payments/data/platform_pay_available.dart';
import 'package:movera_rider/features/payments/data/platform_pay_sheet.dart'
    deferred as platform_pay;
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/logging/app_log.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/booking/data/booking_repository.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/active_trip_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';

/// W2: opens the Apple Pay (iPhone) / Google Pay (Android) sheet for
/// [amount] labelled [label]: [paymentMethodId] set = approved, [cancelled]
/// = closed by the rider, neither = failed / not available.
typedef WalletSheetOpener =
    Future<({String? paymentMethodId, bool cancelled})> Function({
      required Money amount,
      required String label,
    });

class BookingController {
  /// PICKUP-CIRCLE-300 (contract.json#pickupLock.circle.booking): the pin
  /// rests inside the shown quote's circle; the booking of [quoteId] names
  /// the pin as its pickup (the server checks the circle and price area).
  static void movePickupWithinCircle(
    String quoteId,
    double lat,
    double lng,
    String? address,
  ) => ApiQuoteRepository.movePickupWithinCircle(quoteId, lat, lng, address);

  BookingController({BookingRepository? store})
    : _store = store ?? BookingRepository();
  final BookingRepository _store;

  /// RC-09: the booking failed in a way that may still have created the
  /// ride (timeout, dropped connection, 5xx) after its own recovery.
  static bool mayHaveBooked(Object error) =>
      BookingCoordinator.maybeCreated(error);

  /// Nothing was booked: the rider already has a ride going.
  static bool rideAlreadyGoing(Object error) =>
      error is ApiError && error.detail == 'active_trip_exists';

  /// A booking refused with `active_trip_exists` (owner, live test
  /// 2026-10-26): the rider's live trip on the server, saved as this
  /// device's ride so it can be opened. Null when there is none or it
  /// cannot be read.
  Future<RideSnapshot?> adoptRideAlreadyGoing({
    ActiveTripRepository? activeTrips,
  }) async {
    try {
      final trip = await (activeTrips ?? AppScope.instance.activeTrips)
          .fetchActive();
      if (trip == null || trip.status.isTerminal) return null;
      await RideSnapshotStore.save(trip);
      return trip;
    } catch (error) {
      AppLog.warning(
        'booking.active_trip_lookup_failed',
        extra: {'error': '$error'},
      );
      return null;
    }
  }

  /// rider-u107: a fresh quote for booking the same route again.
  Future<RideQuote> freshQuote({
    required String rideType,
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    List<RouteStop> stops = const <RouteStop>[],
    String? paymentMethod,
  }) => _store.freshQuote(
    rideType: rideType,
    pickupAddress: pickupAddress,
    destinationAddress: destinationAddress,
    pickupLat: pickupLat,
    pickupLng: pickupLng,
    destinationLat: destinationLat,
    destinationLng: destinationLng,
    stops: stops,
    paymentMethod: paymentMethod,
  );

  /// D-4a: the next [submitFinding] repeats the booking with this
  /// bank-checked PaymentIntent (BookingCoordinator.useCardCheck).
  void useCardCheck(String paymentIntentId) =>
      _store.useCardCheck(paymentIntentId);

  /// D-4a: forgets a bank check not used yet (every way out of a booking).
  void clearCardCheck() => _store.clearCardCheck();

  /// W2: the sheet's pm_ is forgotten whatever is unanswered (a new ride).
  void forgetWalletPaymentMethod() => _store.forgetWalletPaymentMethod();

  /// W2: the same booking again (pickup-circle refusal): the bank check is
  /// forgotten, the sheet pm_ kept (no second sheet).
  void clearCardCheckKeepingWalletPaymentMethod() =>
      _store.clearCardCheckKeepingWalletPaymentMethod();

  /// D-4b: this flow's wallet agreement (BookingCoordinator
  /// .useWalletAgreement).
  void useWalletAgreement(int version, String method) =>
      _store.useWalletAgreement(version, method);

  /// W2: this flow's sheet payment method (BookingCoordinator
  /// .useWalletPaymentMethod).
  void useWalletPaymentMethod(String method, String paymentMethodId) =>
      _store.useWalletPaymentMethod(method, paymentMethodId);

  /// W2 (Fable M1): the sheet's pm_ with its amount and time.
  void useWalletSheetPaymentMethod(
    String method,
    String paymentMethodId,
    Money amount,
  ) => _store.useWalletSheetPaymentMethod(method, paymentMethodId, amount);

  /// W2 (Fable M1): whether the kept pm_ fits this booking.
  bool walletPaymentMethodFits(String method, Money amount) =>
      _store.walletPaymentMethodFits(method, amount);

  /// W2: whether this flow already has the sheet's payment method.
  bool get holdsWalletPaymentMethod => _store.holdsWalletPaymentMethod;

  /// W2 (contract.json#walletSheet): the phone's wallet sheet, loaded only
  /// when a rider pays with it (web size). Tests override this.
  WalletSheetOpener get walletSheet =>
      ({required Money amount, required String label}) async {
        await platform_pay.loadLibrary();
        return platform_pay.openWalletSheet(amount: amount, label: label);
      };

  /// W3 (Fable M2): whether Apple Pay / Google Pay ([method]) can be
  /// offered in [zoneId]: the zone's public key from GET
  /// /rider/wallet-agreement (read for the key only; no agreement sheet),
  /// Stripe set up with it, then the phone asked. Never on the web. No key,
  /// a failed read or a refusal: false (the row is hidden). Tests override.
  ///
  /// [isCurrent] (Fable S2): false once a newer check started; then Stripe's
  /// key is not set and false is answered.
  Future<bool> walletPayAvailable({
    required String method,
    required String zoneId,
    bool Function()? isCurrent,
  }) async {
    if (kIsWeb) return false;
    if (defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }
    final String? key;
    try {
      key = (await walletAgreements.read(
        method: method,
        zoneId: zoneId,
      )).publishableKey;
    } catch (_) {
      return false;
    }
    if (isCurrent != null && !isCurrent()) return false;
    return platformPayAvailableWithKey(key);
  }

  /// D-4b: GET /rider/wallet-agreement (tests override this).
  WalletAgreementRepository get walletAgreements =>
      ApiWalletAgreementRepository(api: AppScope.instance.api);

  /// D-4a: the bank check (3-D Secure) of a booking: P3's helper (tests
  /// override this).
  CardActionConfirmer get cardActionConfirmer =>
      StripeCardActionConfirmer(api: AppScope.instance.api);

  Future<String> submitFinding({
    required String pickupAddress,
    required String destinationAddress,
    required double pickupLat,
    required double pickupLng,
    required double destinationLat,
    required double destinationLng,
    required String rideType,
    required double price,
    required String paymentMethod,
    String? quoteId,
    String? quoteSignedPayload,
    DateTime? quoteExpiresAt,
    int? quoteTotalMinor,
    String quoteCurrency = Money.defaultCurrency,
    String? rideTypeLabel,
    String? paymentMethodLabel,
    RideNotes notes = RideNotes.empty,
    List<RouteStop> stops = const <RouteStop>[],
    bool useWalletFirst = false,
    int walletAmountMinor = 0,
    // v0.18.174 (contract.json#priceChangeAsk): the quote whose price the
    // rider saw, and whether they accepted a higher price in the popup.
    String? agreedQuoteId,
    bool priceAccepted = false,
    // Fable research M1: the card hold the rider saw above Confirm.
    Money? cardHoldShown,
  }) {
    return _store.submitFinding(
      pickupAddress: pickupAddress,
      destinationAddress: destinationAddress,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      destinationLat: destinationLat,
      destinationLng: destinationLng,
      rideType: rideType,
      price: price,
      paymentMethod: paymentMethod,
      quoteId: quoteId,
      quoteSignedPayload: quoteSignedPayload,
      quoteExpiresAt: quoteExpiresAt,
      quoteTotalMinor: quoteTotalMinor,
      quoteCurrency: quoteCurrency,
      rideTypeLabel: rideTypeLabel,
      paymentMethodLabel: paymentMethodLabel,
      notes: notes,
      stops: stops,
      useWalletFirst: useWalletFirst,
      walletAmountMinor: walletAmountMinor,
      agreedQuoteId: agreedQuoteId,
      priceAccepted: priceAccepted,
      cardHoldShown: cardHoldShown,
    );
  }

  Future<String> reconcileCreatedFinding(String createdRideId) {
    return _store.reconcileCreatedFinding(createdRideId);
  }
}
