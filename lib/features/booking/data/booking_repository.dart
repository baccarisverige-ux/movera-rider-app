import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/booking/application/booking_coordinator.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';

class BookingRepository {
  BookingRepository({BookingCoordinator? coordinator})
    : _coordinator = coordinator ?? AppScope.instance.booking;

  final BookingCoordinator _coordinator;

  /// D-4a: the next [submitFinding] repeats the booking with this
  /// bank-checked PaymentIntent (BookingCoordinator.useCardCheck).
  void useCardCheck(String paymentIntentId) =>
      _coordinator.useCardCheck(paymentIntentId);

  /// D-4a: forgets a bank check not used yet (every way out of a booking).
  void clearCardCheck() => _coordinator.clearCardCheck();

  /// W2: the sheet's pm_ is forgotten whatever is unanswered (a new ride).
  void forgetWalletPaymentMethod() => _coordinator.forgetWalletPaymentMethod();

  /// W2: keeps the sheet pm_ (BookingCoordinator).
  void clearCardCheckKeepingWalletPaymentMethod() =>
      _coordinator.clearCardCheckKeepingWalletPaymentMethod();

  /// D-4b: this flow's wallet agreement (BookingCoordinator
  /// .useWalletAgreement).
  void useWalletAgreement(int version, String method) =>
      _coordinator.useWalletAgreement(version, method);

  /// W2: this flow's Apple Pay / Google Pay sheet payment method
  /// (BookingCoordinator.useWalletPaymentMethod).
  void useWalletPaymentMethod(String method, String paymentMethodId) =>
      _coordinator.useWalletPaymentMethod(method, paymentMethodId);

  /// W2 (Fable M1): the sheet's pm_ with its amount and time.
  void useWalletSheetPaymentMethod(
    String method,
    String paymentMethodId,
    Money amount,
  ) =>
      _coordinator.useWalletSheetPaymentMethod(method, paymentMethodId, amount);

  /// W2 (Fable M1): whether the kept pm_ fits this booking.
  bool walletPaymentMethodFits(String method, Money amount) =>
      _coordinator.walletPaymentMethodFits(method, amount);

  /// W2: whether this flow already has the sheet's payment method.
  bool get holdsWalletPaymentMethod => _coordinator.holdsWalletPaymentMethod;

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
    return _coordinator.submitFinding(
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

  /// rider-u107: see [BookingCoordinator.freshQuote].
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
  }) => _coordinator.freshQuote(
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

  Future<String> reconcileCreatedFinding(String createdRideId) {
    return _coordinator.reconcileCreatedFinding(createdRideId);
  }
}
