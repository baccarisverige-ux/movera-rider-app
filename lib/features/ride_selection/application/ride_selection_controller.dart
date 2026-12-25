import 'package:movera_rider/features/payments/domain/card_hold.dart';
import 'package:movera_rider/features/wallet/domain/card_debt.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/features/scheduled_rides/application/stockholm_schedule.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/core/contracts/category_ids.dart';
import 'package:flutter/foundation.dart';

import 'dart:async';

import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/config/zone_settings.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/core/performance/performance_budgets.dart';
import 'package:movera_rider/features/fare/application/fare_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/booking/domain/later_ride_methods.dart';
import 'package:movera_rider/features/booking/domain/trip_payment_fields.dart';
import 'package:movera_rider/features/ride_booking/data/mock_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';
import 'package:movera_rider/features/ride_booking/domain/entities/quote.dart';
import 'package:movera_rider/features/ride_selection/application/quote_retry.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_selection_repository.dart';
import 'package:movera_rider/features/ride_selection/domain/booking_mode.dart';
import 'package:movera_rider/features/ride_selection/domain/ride_selection.dart';
import 'package:movera_rider/features/wallet/domain/wallet_split.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';

class RideSelectionController {
  /// Categories come from [catalog] (the server's list, see
  /// [RideCatalogController]). A test that passes its own [store] gets a
  /// fixed catalog instead; the default is the app's shared controller.
  RideSelectionController({
    RideSelectionRepository? store,
    RideCatalogController? catalog,
    QuoteRepository? quotes,
    FareController? fare,
    FeatureFlags? flags,
    DefaultPaymentStore? paymentStore,
    SavedCardsController? savedCards,
    this.bookingMode = BookingMode.now,
    this.lockBookingMode = false,
    String currency = Money.defaultCurrency,
    Money? Function(String currency)? owedIn,
  }) : _currency = currency,
       _owedIn = owedIn ?? _riderOwes,
       _store = store ?? RideSelectionRepository(),
       _catalog = catalog ?? (store == null ? AppScope.instance.catalog : null),
       _quotes = quotes ?? AppScope.instance.quotes,
       _fare = fare ?? FareController(),
       _flags = flags ?? AppScope.instance.flags,
       _paymentStore = paymentStore,
       _savedCards = savedCards ?? AppScope.instance.savedCards {
    _selectDefaultPayment();
  }

  final RideSelectionRepository _store;

  /// What the rider owes in a currency as the server last said it
  /// (`Rider.outstandingByCurrency`, J8: derived from the wallet).
  ///
  /// J10 (contract v0.18.84 `debtModel.readAtPayment`, owner Q-M2 "read at
  /// payment"): the debt is never in a price, so it is no longer added to
  /// the list price (the 2026-11-07 item 12 "no jump" rule is gone with
  /// it: the quote does not carry the debt any more).
  final Money? Function(String currency) _owedIn;

  static Money? _riderOwes(String currency) =>
      RiderOutstanding.current.value.inCurrency(currency);

  /// An unpaid earlier fee inside [id]'s quoted price: only a quote from a
  /// server before J8 carries the `outstanding_fee` line. Null when none.
  Money? unpaidFeeFor(String id) {
    final quote = authoritativeQuotes[id];
    if (quote == null || quote.outstandingFeeMinor <= 0) return null;
    return Money(quote.outstandingFeeMinor, quote.currency);
  }

  /// J10 (v0.18.84 `debtModel.quoteInfo`, owner Q-S5-5): what the rider
  /// owes from earlier trips, from [id]'s quote (`Quote.walletDebt`). Shown
  /// under the price as information only: it is not in the price and is
  /// paid once, at payment. Null when the quote has none.
  Money? quoteDebtFor(String id) => authoritativeQuotes[id]?.walletDebt;

  /// P3 (v0.18.228 `Quote.cardDebt`, owner W4b): the unpaid card rides [id]'s
  /// quote takes, only when the chosen method is card / Apple Pay / Google Pay.
  Money? quoteCardDebtFor(String id) => cardDebtForMethod(
    selectedPaymentItem()?.brand,
    authoritativeQuotes[id]?.cardDebt,
  );

  /// J10 (v0.18.84 `debtModel.walletSwitch`, owner Q-M1 "when wallet is
  /// negative so can't switch it off"): the rider owes in this trip's
  /// currency (a negative wallet balance, or the server's owed amount), so
  /// "Use wallet balance first" is on and locked.
  bool get walletFirstLocked => walletOwed != null;

  /// What the rider owes in this trip's currency, as the server said it:
  /// the negative wallet balance shown as an amount owed, else
  /// `Rider.outstandingByCurrency`. Null when nothing is owed.
  Money? get walletOwed {
    if (walletMatchesTrip && walletBalance < 0) {
      return Money.fromLegacyMajor(-walletBalance, walletCurrency);
    }
    return _owedIn(currency);
  }

  final RideCatalogController? _catalog;
  final QuoteRepository _quotes;
  final FareController _fare;
  final FeatureFlags _flags;
  final DefaultPaymentStore? _paymentStore;
  final SavedCardsController _savedCards;

  /// Q7: the currency of the pickup's zone. Every price below is in whole
  /// units of it. Select Ride sets it from the pickup; a quote the server
  /// prices in another currency moves it (the server decides). A change
  /// drops the prices held in the old currency. The wallet row may come
  /// or go with it (Q8), so the chosen method is kept by brand
  /// (rider-u184).
  String get currency => _currency;
  String _currency;
  set currency(String value) {
    if (value == _currency) return;
    _keepPayment(() {
      _currency = value;
      offeredPrices.clear();
    });
  }

  /// The currency of [walletBalance]: the trip's (Q8: one balance per
  /// currency), once Select Ride has read it.
  String walletCurrency = Money.defaultCurrency;

  /// Whether the wallet can pay this trip: only in its own currency. The
  /// app never converts between currencies.
  bool get walletMatchesTrip => walletCurrency == currency;

  /// Q7 FINAL: the contract payment methods the pickup zone's config
  /// offers (`cash`, `card`, `apple_pay`; v0.18.10 no Google Pay). Select Ride sets
  /// it from the zone's config; the wallet is separate.
  /// Rule D: until the zone's config arrives a live build offers pay in
  /// car only ([UnservedPaymentMethods]).
  List<String> zonePaymentMethods = UnservedPaymentMethods.current;

  /// The contract zone method a payment row is ([zonePaymentMethods]), or
  /// null for the wallet (never a zone method).
  static String? zoneMethodOf(String brand) {
    if (brand == 'cash') return 'cash';
    if (brand == 'cards' || brand.startsWith('card')) return 'card';
    if (brand == 'apple') return 'apple_pay';
    if (brand == 'google_pay') return 'google_pay';
    return null;
  }

  /// v0.18.10 (owner G8 item 2): the server's `paymentOptions` (method →
  /// `available | coming_soon`); null from an older server.
  Map<String, String>? paymentOptions;

  /// The server says which methods it takes: from then on only those are
  /// picked, the ones still coming are shown greyed ([comingSoonPayments])
  /// and anything not listed (Google Pay, the wallet as a method) is hidden.
  bool get _served => paymentOptions != null;

  /// [brand]'s state from [paymentOptions]: `available`, `coming_soon`, or
  /// null when not listed.
  String? paymentStatusOf(String brand) {
    final method = zoneMethodOf(brand);
    if (method == null) return null;
    return paymentOptions?[method];
  }

  /// The methods on in admin that the server does not take yet (card and
  /// Apple Pay until a payment company is chosen): shown "Coming soon",
  /// never picked. Empty before the server says.
  List<RidePaymentItem> comingSoonPayments() {
    if (!_served) return const [];
    return _store
        .payments()
        .where((item) => item.brand == 'cards' || item.brand == 'apple')
        .where((item) => paymentStatusOf(item.brand) == 'coming_soon')
        .toList();
  }

  /// v0.18.10: sets [paymentOptions], keeping the chosen method when it is
  /// still taken.
  void setPaymentOptions(Map<String, String>? options) {
    _keepPayment(() => paymentOptions = options);
  }

  /// Whether this build offers the wallet at all.
  bool get walletEnabled => _flags.enableWallet;

  /// [major] whole units of [currency] as Money.
  Money moneyOf(double major) => Money.fromLegacyMajor(major, currency);

  /// [quote]'s total in whole units of its currency.
  static double majorOf(RideQuote quote) =>
      Money(quote.totalMinor, quote.currency).major;

  final Map<String, double> offeredPrices = {};
  final Map<String, String> quoteIds = {};
  final Map<String, DateTime> quoteExpiresAt = {};
  final Map<String, RideQuote> authoritativeQuotes = {};
  final Set<String> unavailableQuoteIds = <String>{};

  /// v0.11.0 §21: the server refused a quote because the pickup lies in no
  /// open zone (`403 forbidden service_not_available`).
  bool notServed = false;

  /// v0.18.44 §67: the server refused the route with dropoff_too_close (the
  /// drop-off is closer to the pickup than the zone's minTripMeters).
  bool dropoffTooClose = false;

  /// The terminal the rider picked is not offered any more
  /// (airport_point_invalid): forgotten, she chooses again.
  bool airportPointGone = false;

  /// Rides whose quote ran out: until a new one lands they have no price
  /// to show, and their list price is never taken as the fare
  /// (rider-u185, P4).
  final Set<String> _expiredQuoteIds = <String>{};
  int _quoteGeneration = 0;
  final Set<void Function()> _cancelQuoteTimeouts = <void Function()>{};

  /// fastDispatch.clients: when Select ride asks for the prices again
  /// after a busy round (503 / 429 / timeout), and whether it gave up.
  final QuoteRetry busyRetry = QuoteRetry();
  bool _busyRound = false;

  /// Follow-up #641 (owner option A): rides whose price failed in the
  /// last round, and whether a failure in it was not retryable.
  final Set<String> _failedQuoteIds = <String>{};
  bool _failedRound = false;

  /// [id]'s price failed and no automatic retry is waiting: the tile shows
  /// no price (not the '…' loader) and the screen offers "Try again".
  bool quoteFailed(String id) =>
      _failedQuoteIds.contains(id) && busyRetry.nextWait == null;
  Duration? _busyRetryAfter;
  bool _disposed = false;
  bool usedFallback = false;
  String selectedRideId = CategoryIds.economy;

  /// The chosen payment row by its stable id (its brand: cash, apple,
  /// wallet, `card:<id>`), never by its position: the rows are built live
  /// (saved cards can be added, removed or expire elsewhere while Choose
  /// your ride is open), so a position could point at another card or at
  /// cash (orchestrator order via Fable, rider #810).
  String? _selectedBrand;

  /// The chosen row's position in [payments], derived from its id. When the
  /// chosen row is not offered any more: the default rule once (the method
  /// asked for first, else cash, else the first row), remembered.
  int get selectedPayment {
    final list = payments();
    if (list.isEmpty) return 0;
    final brand = _selectedBrand;
    final i = brand == null
        ? -1
        : list.indexWhere((item) => item.brand == brand);
    if (i >= 0) return i;
    _reselect(null);
    final j = list.indexWhere((item) => item.brand == _selectedBrand);
    return j >= 0 ? j : 0;
  }

  /// Stores the id of the row at [index] (clamped); no rows: none.
  set selectedPayment(int index) {
    final list = payments();
    final before = quotePaymentMethodOf(_selectedBrand);
    _selectedBrand = list.isEmpty
        ? null
        : list[index.clamp(0, list.length - 1).toInt()].brand;
    if (quotePaymentMethodOf(_selectedBrand) != before) {
      onPriceMethodChanged?.call();
    }
  }

  /// The method the prices are asked for changed (Pay in car to a card; not
  /// one card to another), whoever changed it. It may be called while the
  /// screen builds.
  VoidCallback? onPriceMethodChanged;

  DateTime? scheduledFor;
  BookingMode bookingMode;
  bool lockBookingMode;

  bool get isScheduled =>
      bookingMode == BookingMode.scheduled && scheduledFor != null;

  bool get entersFindingDriver => bookingMode.entersFindingDriver;

  bool get createsReservation => bookingMode.createsReservation;

  /// Contract v0.18.17 Book later: a ride for later is priced as a booked
  /// ride by the server (`POST /quotes` kind scheduled, its pickup
  /// instant), so the price shown is the price booked.
  /// PROMOTIONS wire (0.18.213, 409 `discount_not_available`): the server
  /// did not book at the quoted price, so the next prices are asked from
  /// it, never taken from the answers kept for a few seconds (as R2).
  void forgetQuoteAnswers() {
    final quotes = _quotes;
    if (quotes is ApiQuoteRepository) quotes.forgetAnswers();
  }

  QuoteRepository? _priceForMode(GeoPoint? pickupPoint) {
    final quotes = _quotes;
    if (quotes is! ApiQuoteRepository) return null;
    final wall = scheduledFor;
    quotes.scheduledAt =
        createsReservation && wall != null && pickupPoint != null
        ? PickupSchedule.at(
            pickupPoint.latitude,
            pickupPoint.longitude,
          ).toUtc(wall)
        : null;
    quotes.paymentMethod = _priceMethod;
    return quotes;
  }

  /// R1 (owner 2026-11-20): whether a server quote was priced as a booked
  /// ride (`POST /quotes` kind scheduled: its reservation fee is in the
  /// price) or as a ride now. Only quotes of movera-server are noted; any
  /// other quote is taken as it is.
  final Map<String, bool> _quotePricedAsBooked = {};

  /// The method a price is asked for now; null: none chosen.
  String? get _priceMethod =>
      quotePaymentMethodOf(selectedPaymentItem()?.brand);

  /// The method each server quote was asked for (as [_quotePricedAsBooked]).
  final Map<String, String?> _quoteMethods = {};

  /// Whether [id]'s quote may be shown and booked with the method chosen
  /// now: a price with a discount only with the method it was asked for.
  bool quoteFitsMethod(String id) =>
      !_heldOffers.contains(id) && _askedForMethod(id);

  bool _askedForMethod(String id) =>
      !_quoteMethods.containsKey(id) ||
      (authoritativeQuotes[id]?.appliedOffMinor ?? 0) <= 0 ||
      _quoteMethods[id] == _priceMethod;

  /// L-SEARCH-AGAIN-DISCOUNT: the screen opened before the rider's default
  /// method is known. A price with a discount may be for another method
  /// than that one, so it is not shown until then (it is still "being
  /// priced"), at most [_defaultWait]. Other prices show at once.
  bool _awaitingDefault = false;
  static const _defaultWait = Duration(seconds: 4);
  Timer? _defaultLimit;
  final Set<String> _heldOffers = {};

  /// Held prices may be shown now ([settleDefaultPayment]).
  VoidCallback? onHeldOffersShown;

  void awaitDefaultPayment() => _awaitingDefault = true;

  bool _defaultRead = false;
  bool _platformPayChecked = false;

  /// The saved cards and the default were read. A default that is not
  /// offered yet (Apple Pay, before the phone was asked) is waited for
  /// until [setPlatformPayReady].
  void defaultPaymentRead() {
    _defaultRead = true;
    if (_wanted == null || _platformPayChecked) settleDefaultPayment();
  }

  void _holdOffer(String id) {
    if (!_awaitingDefault || authoritativeQuotes[id]!.appliedOffMinor <= 0) {
      _heldOffers.remove(id);
      return;
    }
    _heldOffers.add(id);
    _defaultLimit ??= Timer(_defaultWait, settleDefaultPayment);
  }

  /// The method is known (the default came, or the rider chose one), or it
  /// takes too long. A held price asked for another method was never shown:
  /// it goes, and nothing is said about it.
  void settleDefaultPayment() {
    _awaitingDefault = false;
    _defaultLimit?.cancel();
    _defaultLimit = null;
    if (_heldOffers.isEmpty) return;
    for (final id in _heldOffers.toList()) {
      if (_askedForMethod(id)) _heldOffers.remove(id);
    }
    if (_disposed) return;
    if (_heldOffers.isNotEmpty) onPriceMethodChanged?.call();
    onHeldOffersShown?.call();
  }

  /// Prices with a discount dropped because the method changed, and the
  /// method each was asked for ([takeOfferLostByMethod]).
  final Map<String, String?> _offersOfOtherMethod = {};

  /// Drops every price asked for another method than the one chosen now;
  /// true: the prices must be asked again. Only when a discount is at
  /// stake: one is on such a price, or [promotion] (the rider has one);
  /// else the prices are the same for every method and stay.
  bool dropPricesOfOtherMethod({required bool promotion}) {
    if (_disposed || !_pricesByMode) return false;
    final now = _priceMethod;
    final other = [
      for (final entry in _quoteMethods.entries)
        if (entry.value != now) entry.key,
    ];
    if (other.isEmpty) return false;
    if (!promotion && other.every(quoteFitsMethod)) return false;
    _quoteGeneration += 1;
    _pinQuoteGeneration += 1;
    for (final id in other) {
      if (!_askedForMethod(id) && !_heldOffers.contains(id)) {
        _offersOfOtherMethod[id] = _quoteMethods[id];
      }
      _dropPrice(id);
    }
    return true;
  }

  /// True once when a price that had a discount came back without one
  /// because of the method chosen (the server's answer says so). Prices
  /// still on their way are waited for.
  bool takeOfferLostByMethod() {
    final answered = [
      for (final id in _offersOfOtherMethod.keys)
        if (authoritativeQuotes.containsKey(id)) id,
    ];
    if (answered.isEmpty) return false;
    final lost = answered.any(
      (id) =>
          authoritativeQuotes[id]!.appliedOffMinor <= 0 &&
          _quoteMethods[id] != _offersOfOtherMethod[id],
    );
    _offersOfOtherMethod.clear();
    return lost;
  }

  /// [id]'s price is no longer shown or booked, as a quote that ran out:
  /// the list price is not this ride's fare.
  void _dropPrice(String id) {
    _heldOffers.remove(id);
    offeredPrices.remove(id);
    quoteIds.remove(id);
    quoteExpiresAt.remove(id);
    authoritativeQuotes.remove(id);
    _quotePickups.remove(id);
    _quotePricedAsBooked.remove(id);
    _quoteMethods.remove(id);
    unavailableQuoteIds.add(id);
    _expiredQuoteIds.add(id);
  }

  /// Whether the server prices by booking mode here (the contract wire).
  bool get _pricesByMode {
    final quotes = _quotes;
    return quotes is ApiQuoteRepository && quotes.api.contractWire;
  }

  /// What a price must be for in the booking mode shown now: a booked
  /// ride once its pickup time is picked, else a ride now.
  bool get _pricedAsBooked => createsReservation && scheduledFor != null;

  bool _bookingModeRequote = false;

  /// Whether [id]'s quote is the price of the booking mode shown: a ride
  /// now is never booked at a booked ride's price (its reservation fee),
  /// nor a ride for later shown at the price of a ride now.
  bool quoteIsForBookingMode(String id) {
    final booked = _quotePricedAsBooked[id];
    return booked == null || booked == _pricedAsBooked;
  }

  /// The booking mode changed since the list was priced: true once, and
  /// the screen prices the list again.
  bool takeBookingModeRequote() {
    final due = _bookingModeRequote;
    _bookingModeRequote = false;
    return due;
  }

  /// The prices were asked as [before] (a booked ride or a ride now); when
  /// the mode is the other one now, every price held or on its way is the
  /// other mode's: it is no longer shown or booked, and the list is priced
  /// again.
  void _onPricingChanged(bool before) {
    if (before == _pricedAsBooked || !_pricesByMode) return;
    _quoteGeneration += 1;
    _pinQuoteGeneration += 1;
    for (final id in _quotePricedAsBooked.keys.toList()) {
      if (quoteIsForBookingMode(id)) continue;
      _dropPrice(id);
    }
    _bookingModeRequote = true;
  }

  List<RideCatalogItem> rides() {
    final all = _catalog?.current ?? _store.rides();
    if (notOfferedIds.isEmpty) return all;
    final offered = [
      for (final ride in all)
        if (!notOfferedIds.contains(ride.id)) ride,
    ];
    return offered.isEmpty ? all : offered;
  }

  /// Categories the server priced the route without (contract `POST
  /// /quotes`: the pickup's zone does not offer them). They are not
  /// listed, as a category that can never be booked here.
  final Set<String> notOfferedIds = <String>{};

  /// Fires when the catalog changes (a server answer arrived). Null when
  /// the catalog is a fixed store.
  Listenable? get catalogChanges => _catalog;

  /// Re-asks the server for the categories; [rides] updates in place and
  /// [catalogChanges] fires. A fixed store has nothing to refresh.
  Future<void> refreshCatalog() async {
    final catalog = _catalog;
    if (catalog == null) return;
    await catalog.load();
  }

  RideCatalogItem rideById(String id) {
    final catalog = rides();
    if (catalog.isEmpty) {
      throw StateError('ride catalog is empty');
    }
    for (final ride in catalog) {
      if (ride.id == id) return ride;
    }
    return catalog.first;
  }

  RideCatalogItem? rideByIdOrNull(String id) {
    for (final ride in rides()) {
      if (ride.id == id) return ride;
    }
    return null;
  }

  RideCatalogItem? ensureCatalogSelection() {
    final catalog = rides();
    if (catalog.isEmpty) return null;
    final current = rideByIdOrNull(selectedRideId);
    if (current != null) return current;
    final fallback = catalog.first;
    selectedRideId = fallback.id;
    if (fallback.currency == currency &&
        !_expiredQuoteIds.contains(fallback.id)) {
      offeredPrices.putIfAbsent(fallback.id, () => fallback.price);
    }
    return fallback;
  }

  /// Movera Wallet balance in whole units of [walletCurrency], once known.
  /// The wallet is only offered when there is money in it.
  double walletBalance = 0;

  /// "Use wallet balance first": the balance is taken off the fare before
  /// the chosen method pays the rest. Owner Q6 (fix job 5, v0.18.33): a
  /// switch per ride that starts ON every time; sent as `walletFirst`.
  /// J10: always on while the rider owes ([walletFirstLocked]); a switch
  /// off then is not kept.
  bool get useWalletFirst => _useWalletFirst || walletFirstLocked;
  set useWalletFirst(bool value) {
    if (walletFirstLocked) return;
    _useWalletFirst = value;
  }

  bool _useWalletFirst = true;

  /// The part of [priceKr] the wallet covers for the current payment
  /// choice, or 0. Paying the whole ride from the wallet is its own method
  /// and is not a split.
  /// [priceKr] is in whole units of [currency].
  double walletAppliedKr(double priceKr) => Money(
    walletSplitFor(moneyOf(priceKr).amountMinor).walletMinor,
    currency,
  ).major;

  /// Whether the wallet alone can pay [priceKr] (whole units of
  /// [currency]): a balance of the trip's currency of at least the fare.
  /// Below it the wallet is not a method for the whole ride (rider-74).
  bool walletCovers(double priceKr) =>
      walletMatchesTrip &&
      Money.fromLegacyMajor(walletBalance, walletCurrency).amountMinor >=
          moneyOf(priceKr).amountMinor;

  /// What the chosen method is charged after the wallet part.
  double remainderKr(double priceKr) => Money(
    walletSplitFor(moneyOf(priceKr).amountMinor).remainderMinor,
    currency,
  ).major;

  /// The wallet / method split of [totalMinor] (minor units of [currency]),
  /// worked out in minor units so the parts always add up to the total.
  /// None until the balance of this trip's currency is known (Q8).
  ///
  /// Fix job 5 (contract v0.18.33, owner Q6): Book for later shows it too:
  /// the booked ride now carries `walletFirst` and the server reserves the
  /// wallet part at booking (before, rider-r4-31, it was never applied).
  WalletSplit walletSplitFor(int totalMinor) {
    if (!useWalletFirst || !_flags.enableWallet || !walletMatchesTrip) {
      return WalletSplit.none(totalMinor, currency);
    }
    if (selectedPaymentItem()?.brand == 'wallet') {
      return WalletSplit.none(totalMinor, currency);
    }
    return WalletSplit.of(
      totalMinor: totalMinor,
      balanceMinor: Money.fromLegacyMajor(
        walletBalance,
        walletCurrency,
      ).amountMinor,
      currency: currency,
    );
  }

  /// The card hold of [quote] with this ride's credit taken off, as the
  /// server holds it (L-CREDIT-PART-HOLD-TEXT). Null: no card in the zone.
  Money? cardHoldFor(RideQuote quote) => CardHold.afterCredit(
    quote.cardHold,
    totalMinor: quote.totalMinor,
    creditMinor: walletSplitFor(quote.totalMinor).walletMinor,
  );

  /// The card hold a price-rise popup asks with for [quote] paid by
  /// [brand]: the hold less the part Movera credit pays, 0 when the credit
  /// pays it all, null when [brand] holds nothing. Book now and Book later
  /// ask with the same hold (L-LATER-POPUP-HOLD).
  Money? holdToAsk(String brand, RideQuote quote) => CardHold.shownFor(
    brand,
    cardHoldFor(quote),
    creditPaysAll: walletSplitFor(quote.payMinor).paidByWallet,
  );

  /// Whether the rider has a saved card. Without one, the generic "Card"
  /// method opens Add card first.
  bool get hasSavedCard => _savedCards.usable().isNotEmpty;

  /// The saved cards as payment items (`card:<id>`, "Visa •••• 4242",
  /// "Expires 08/28").
  List<RidePaymentItem> savedCardItems() => [
    // rider-u131: an expired card is not offered (nor kept as default).
    for (final card in _savedCards.usable())
      RidePaymentItem(
        brand: card.methodBrand,
        name: card.displayName,
        detail: L10n.current.cardExpires(card.expiryLabel),
      ),
  ];

  /// The saved card behind a `card:<id>` brand, or null.
  SavedCard? savedCardFor(String brand) {
    final card = _savedCards.byMethodBrand(brand);
    if (card == null) return null;
    return _savedCards.usable().contains(card) ? card : null;
  }

  /// Loads the saved cards once and keeps the chosen method afterwards.
  Future<void> loadSavedCards() async {
    final current = selectedPaymentItem()?.brand;
    await _savedCards.load();
    _reselect(current);
  }

  /// W3 (Fable M2): true only once the trip zone's public key came and the
  /// phone said Apple Pay / Google Pay is set up; until then the row is
  /// hidden (no key = no sheet).
  bool platformPayReady = false;

  /// W3: [ready] from the phone; keeps the chosen method by brand.
  void setPlatformPayReady(bool ready) {
    _keepPayment(() => platformPayReady = ready);
    _platformPayChecked = true;
    if (_defaultRead) settleDefaultPayment();
  }

  List<RidePaymentItem> payments() {
    final platform = defaultTargetPlatform;
    final mobile =
        platform == TargetPlatform.iOS || platform == TargetPlatform.android;
    final cards = savedCardItems();
    return _store
        .payments()
        .expand<RidePaymentItem>((item) {
          // The generic "Card" row becomes the saved cards once there are any.
          if (item.brand == 'cards') {
            // Step 16: there is no in-app Add card form, so without a saved
            // card the generic row would lead nowhere.
            return cards;
          }
          return [item];
        })
        .where((item) {
          // The wallet is not a payment method of its own (it pays first,
          // the rest in the car) and stays under its own rules below.
          if (_served &&
              item.brand != 'wallet' &&
              paymentStatusOf(item.brand) != 'available') {
            return false;
          }
          final zoneMethod = zoneMethodOf(item.brand);
          if (zoneMethod != null && !zonePaymentMethods.contains(zoneMethod)) {
            return false;
          }
          if (createsReservation &&
              item.brand != bookedPayment &&
              // A ride kept without the method itself has only its name.
              item.name != bookedPayment &&
              !LaterRideMethods.offers(item.brand)) {
            return false;
          }
          if (item.brand == 'cash') return _flags.enableCash;
          // Apple Pay on iPhone (and the web). No Google Pay (G8).
          // W3 (Fable): never on the web, and only when the phone's wallet
          // is set up ([platformPayReady]).
          if (item.brand == 'apple') {
            return _flags.enableApplePay &&
                !kIsWeb &&
                platformPayReady &&
                (!mobile || platform == TargetPlatform.iOS);
          }
          if (item.brand == 'google') return false;
          // W3 (cardPayments.googlePay): Google Pay on Android only, where
          // the zone lists it (above); never on the web or an iPhone.
          if (item.brand == 'google_pay') {
            return !kIsWeb &&
                platformPayReady &&
                platform == TargetPlatform.android;
          }
          if (item.brand == 'wallet') {
            // Q8: the balance of the trip's own currency; no conversion.
            return _flags.enableWallet &&
                walletBalance > 0 &&
                walletMatchesTrip;
          }
          return true;
        })
        .toList();
  }

  /// Cash is the default until the rider picks something else.
  void _selectDefaultPayment() {
    final list = payments();
    final i = list.indexWhere((item) => item.brand == 'cash');
    selectedPayment = i >= 0 ? i : 0;
  }

  /// Runs [change], which may add or drop payment rows, and keeps the
  /// chosen method on its brand: [selectedPayment] is an index, so a row
  /// that drops out above it would otherwise move the choice to another
  /// method. When the chosen brand itself is gone, the default.
  void _keepPayment(void Function() change) {
    final current = selectedPaymentItem()?.brand;
    change();
    _reselect(current);
  }

  /// After the payment rows changed: the method asked for before it was
  /// offered ([_wanted]) when it now is, else [current] by brand, else
  /// the default.
  void _reselect(String? current) {
    final list = payments();
    final wanted = _wanted;
    if (wanted != null) {
      final i = list.indexWhere(wanted);
      if (i >= 0) {
        selectedPayment = i;
        _wanted = null;
        return;
      }
    }
    if (current != null && list.any((item) => item.brand == current)) {
      selectPaymentByBrand(current);
    } else {
      _selectDefaultPayment();
    }
  }

  /// A method that was asked for (the saved default, or the reservation's
  /// method) before it was offered: the wallet row appears only once the balance has loaded, so
  /// it is chosen when it does (rider-75). A choice the rider makes
  /// meanwhile wins.
  bool Function(RidePaymentItem item)? _wanted;

  int beginQuotes() => ++_quoteGeneration;

  Future<T> _withManagedTimeout<T>(Future<T> source, Duration timeout) {
    final completer = Completer<T>();
    Timer? timer;

    void cancel() {
      timer?.cancel();
      if (!completer.isCompleted) {
        completer.completeError(const _QuoteLoadCancelled());
      }
    }

    _cancelQuoteTimeouts.add(cancel);
    timer = Timer(timeout, () {
      _cancelQuoteTimeouts.remove(cancel);
      if (!completer.isCompleted) {
        completer.completeError(
          TimeoutException('Quote request timed out', timeout),
        );
      }
    });

    source.then<void>(
      (value) {
        timer?.cancel();
        _cancelQuoteTimeouts.remove(cancel);
        if (!completer.isCompleted) completer.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        timer?.cancel();
        _cancelQuoteTimeouts.remove(cancel);
        if (!completer.isCompleted) completer.completeError(error, stack);
      },
    );

    return completer.future;
  }

  void cancelPendingQuotes() {
    if (_disposed) return;
    _quoteGeneration += 1;
    final cancels = _cancelQuoteTimeouts.toList(growable: false);
    _cancelQuoteTimeouts.clear();
    _quotingIds.clear();
    for (final cancel in cancels) {
      cancel();
    }
  }

  bool get hasPendingQuoteRequests => _cancelQuoteTimeouts.isNotEmpty;

  /// Rider job 7 idea 1 (Fable option b): the rides the current list round
  /// is pricing now, for the tile's shimmer only. Read-only for the
  /// screen; no price, selection or booking reads it.
  final Set<String> _quotingIds = <String>{};
  int _quotingGeneration = -1;

  /// Whether [id] is being priced by the current list round: true from
  /// the round's start until its quote lands, fails or times out, and
  /// false once the round ends, is cancelled or superseded, or on dispose.
  bool isQuoting(String id) =>
      !_disposed &&
      (_heldOffers.contains(id) ||
          (_quotingGeneration == _quoteGeneration && _quotingIds.contains(id)));

  void dispose() {
    if (_disposed) return;
    cancelPendingQuotes();
    _defaultLimit?.cancel();
    _disposed = true;
  }

  Future<void> loadQuotes({
    required int generation,
    required String pickup,
    required String destination,
    int distanceMeters = 3000,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    // Audit finding B7 / contract §3: quotes MUST include the stops.
    List<RouteStop> stops = const <RouteStop>[],
    int parallelism = PerformanceBudgets.quoteParallelism,
    Duration timeout = PerformanceBudgets.quoteTimeout,
    // Job 7 idea 1, step 1c: called after each batch of quotes lands (not
    // after a superseded one), so the list can show each answer as it
    // comes instead of all at the round's end.
    void Function()? onProgress,
  }) async {
    usedFallback = false;
    notServed = false;
    dropoffTooClose = false;
    airportPointGone = false;
    final catalog = rides();
    if (catalog.isEmpty) return;
    // rider-r4-29: a category the catalog no longer offers keeps no quote;
    // its row is never built, so its expiry would never be discarded and
    // would hold the expiry re-quote in the past for good.
    final offered = {for (final ride in catalog) ride.id};
    for (final id in quoteExpiresAt.keys.toList()) {
      if (offered.contains(id)) continue;
      offeredPrices.remove(id);
      quoteIds.remove(id);
      quoteExpiresAt.remove(id);
      authoritativeQuotes.remove(id);
      _quotePickups.remove(id);
      _quotePricedAsBooked.remove(id);
      _quoteMethods.remove(id);
    }
    final width = parallelism.clamp(1, catalog.length).toInt();
    _busyRound = false;
    _busyRetryAfter = null;
    _failedRound = false;
    _failedQuoteIds.clear();
    _quotingGeneration = generation;
    _quotingIds
      ..clear()
      ..addAll(offered);
    try {
      await _loadRound(
        catalog: catalog,
        width: width,
        generation: generation,
        pickup: pickup,
        destination: destination,
        distanceMeters: distanceMeters,
        pickupPoint: pickupPoint,
        destinationPoint: destinationPoint,
        stops: stops,
        timeout: timeout,
        onProgress: onProgress,
      );
    } finally {
      if (_quotingGeneration == generation) _quotingIds.clear();
    }
  }

  Future<void> _loadRound({
    required List<RideCatalogItem> catalog,
    required int width,
    required int generation,
    required String pickup,
    required String destination,
    required int distanceMeters,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    required List<RouteStop> stops,
    required Duration timeout,
    void Function()? onProgress,
  }) async {
    for (var start = 0; start < catalog.length; start += width) {
      if (generation != _quoteGeneration) return;
      final end = (start + width).clamp(0, catalog.length).toInt();
      final batch = catalog.sublist(start, end);
      await Future.wait<void>(
        batch.map(
          (ride) => _loadQuote(
            rideId: ride.id,
            generation: generation,
            pickup: pickup,
            destination: destination,
            distanceMeters: distanceMeters,
            pickupPoint: pickupPoint,
            destinationPoint: destinationPoint,
            stops: stops,
            timeout: timeout,
          ),
        ),
      );
      if (generation == _quoteGeneration && !_disposed) onProgress?.call();
      // The rest of the round would be priced without the terminal.
      if (airportPointGone) return;
    }
    if (generation != _quoteGeneration) return;
    busyRetry.record(busy: _busyRound, retryAfter: _busyRetryAfter);
    if (_failedRound && !_busyRound) busyRetry.giveUp();
  }

  Future<void> _loadQuote({
    required String rideId,
    required int generation,
    required String pickup,
    required String destination,
    required int distanceMeters,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
    required Duration timeout,
  }) async {
    if (generation != _quoteGeneration) return;
    try {
      final server = _priceForMode(pickupPoint);
      final asBooked =
          server is ApiQuoteRepository && server.scheduledAt != null;
      final method = server is ApiQuoteRepository ? server.paymentMethod : null;
      final quote = await _withManagedTimeout(
        (server ?? _quotes).quote(
          rideType: rideId,
          distanceMeters: distanceMeters,
          pickup: pickup,
          destination: destination,
          pickupPoint: pickupPoint,
          destinationPoint: destinationPoint,
          stops: stops,
        ),
        timeout,
      );
      if (generation != _quoteGeneration) return;
      adoptQuote(rideId, quote, pickupPoint: pickupPoint);
      if (_pricesByMode) {
        _quotePricedAsBooked[rideId] = asBooked;
        _quoteMethods[rideId] = method;
      }
    } catch (error) {
      if (generation != _quoteGeneration) return;
      if (error is QuoteCategoryNotOffered) notOfferedIds.add(rideId);
      if (isNotServedError(error)) notServed = true;
      if (isDropoffTooCloseError(error)) dropoffTooClose = true;
      if (isAirportPointGoneError(error)) airportPointGone = true;
      if (isRetryableQuoteFailure(error)) {
        _busyRound = true;
        final wait = error is ApiError ? error.retryAfter : null;
        final kept = _busyRetryAfter;
        if (wait != null && (kept == null || wait > kept)) {
          _busyRetryAfter = wait;
        }
      } else if (error is! QuoteCategoryNotOffered &&
          !isNotServedError(error) &&
          !isDropoffTooCloseError(error) &&
          !isAirportPointGoneError(error)) {
        _failedRound = true;
      }
      _failedQuoteIds.add(rideId);
      _heldOffers.remove(rideId);
      offeredPrices.remove(rideId);
      quoteIds.remove(rideId);
      quoteExpiresAt.remove(rideId);
      authoritativeQuotes.remove(rideId);
      _quotePickups.remove(rideId);
      _quotePricedAsBooked.remove(rideId);
      _quoteMethods.remove(rideId);
      unavailableQuoteIds.add(rideId);
    } finally {
      if (_quotingGeneration == generation) _quotingIds.remove(rideId);
    }
  }

  int _pinQuoteGeneration = 0;

  /// Prices [rideId] again from a moved pickup pin. Only the latest call
  /// wins: an older answer that arrives late returns null and is not
  /// adopted, and list loads begun before this call are dropped so they
  /// cannot put the old point's price back (RIDE-11). The adopted quote is
  /// what booking then sends.
  Future<RideQuote?> quoteFromPin({
    required String rideId,
    required int distanceMeters,
    String? pickup,
    String? destination,
    GeoPoint? pickupPoint,
    GeoPoint? destinationPoint,
    List<RouteStop> stops = const <RouteStop>[],
    Duration timeout = PerformanceBudgets.quoteTimeout,
    // R2: a price the server did not book at is never asked from the
    // answers kept for a few seconds.
    bool fresh = false,
  }) async {
    if (_disposed) return null;
    final generation = ++_pinQuoteGeneration;
    _quoteGeneration += 1;
    final server = _priceForMode(pickupPoint);
    if (fresh && server is ApiQuoteRepository) server.forgetAnswers();
    final asBooked = server is ApiQuoteRepository && server.scheduledAt != null;
    final method = server is ApiQuoteRepository ? server.paymentMethod : null;
    final quote = await _withManagedTimeout(
      (server ?? _quotes).quote(
        rideType: rideId,
        distanceMeters: distanceMeters,
        pickup: pickup,
        destination: destination,
        pickupPoint: pickupPoint,
        destinationPoint: destinationPoint,
        stops: stops,
      ),
      timeout,
    );
    if (_disposed || generation != _pinQuoteGeneration) return null;
    adoptQuote(rideId, quote, pickupPoint: pickupPoint);
    if (_pricesByMode) {
      _quotePricedAsBooked[rideId] = asBooked;
      _quoteMethods[rideId] = method;
    }
    return quote;
  }

  /// Takes [quote] as the authoritative price for [rideId], exactly as a
  /// loaded quote is. Set location calls this after pricing the ride from
  /// the exact pin, so booking sends that quote. [pickupPoint] is the
  /// pickup it was priced at, when known.
  void adoptQuote(String rideId, RideQuote quote, {GeoPoint? pickupPoint}) {
    if (_disposed) return;
    // The server priced the pickup in another zone's currency: every
    // price held so far was in the old one, and is dropped.
    currency = quote.currency;
    offeredPrices[rideId] = majorOf(quote);
    quoteIds[rideId] = quote.id;
    quoteExpiresAt[rideId] = quote.expiresAt;
    authoritativeQuotes[rideId] = quote;
    _holdOffer(rideId);
    _quotePricedAsBooked.remove(rideId);
    _quoteMethods.remove(rideId);
    if (pickupPoint == null) {
      _quotePickups.remove(rideId);
    } else {
      _quotePickups[rideId] = pickupPoint;
    }
    unavailableQuoteIds.remove(rideId);
    _expiredQuoteIds.remove(rideId);
    _failedQuoteIds.remove(rideId);
  }

  /// R3 (owner 2026-11-20): whether [quote] was asked under the pickup
  /// address [label]. movera-server keeps a quote's pickup as the trip's
  /// pickup, so the address a quote was asked under is the one the driver
  /// sees. A quote this app holds no route for (the demo wire, another
  /// repository) is booked with the address the booking sends: true.
  bool quoteNamesPickup(RideQuote quote, String label) {
    final route = ApiQuoteRepository.routeOf(quote.id);
    if (route == null) return true;
    // Compared as the app sends it (trimmed, at most 512 characters).
    final asked = ApiQuoteRepository.contractPlace(0, 0, label)['address'];
    return route.pickup['address'] == asked;
  }

  /// The pickup point each held quote was priced at, when known.
  final Map<String, GeoPoint> _quotePickups = {};

  /// How far (in degrees, either axis) a pickup may be from the point a
  /// quote was priced at and still be that quote's pickup: the distance
  /// Set pickup moves before it prices the pin again.
  static const quotePickupTolerance = 0.00015;

  /// Whether [id]'s quote was priced at [pickup] (rider-79): after the
  /// rider confirms a moved pickup, a quote from the old point is not the
  /// price of that ride. A quote of unknown pickup is taken as it is.
  bool quoteIsAt(String id, GeoPoint pickup) {
    final at = _quotePickups[id];
    if (at == null) return true;
    return (at.latitude - pickup.latitude).abs() <= quotePickupTolerance &&
        (at.longitude - pickup.longitude).abs() <= quotePickupTolerance;
  }

  /// rider-r4-32: a quote's expiry is server time; without [now] it is
  /// judged on the server clock, not the raw device clock.
  bool quoteIsFresh(String id, {DateTime? now}) {
    final expiresAt = quoteExpiresAt[id];
    if (expiresAt == null) return false;
    return expiresAt.isAfter(now ?? ServerClock.now());
  }

  bool quoteIsAvailable(String id, {DateTime? now}) {
    if (unavailableQuoteIds.contains(id)) return false;
    if (!quoteIsForBookingMode(id) || !quoteFitsMethod(id)) return false;
    final quote = authoritativeQuotes[id];
    if (quote == null || !quote.bookable) {
      return false;
    }
    if (!quoteIsFresh(id, now: now)) return false;
    if (quote.rideType != id) return false;
    if (quote.currency != currency) return false;
    final offered = offeredPrices[id];
    if (offered == null) return false;
    return moneyOf(offered).amountMinor == quote.totalMinor;
  }

  void _discardExpiredQuote(String id, {DateTime? now}) {
    final expiresAt = quoteExpiresAt[id];
    if (expiresAt == null || expiresAt.isAfter(now ?? ServerClock.now())) {
      return;
    }
    _dropPrice(id);
  }

  /// rider-r4-29: drops every quote spent by [now] (default the server
  /// clock), as a row's build does for its own, and says whether any was.
  bool discardExpiredQuotes({DateTime? now}) {
    final at = now ?? ServerClock.now();
    final spent = [
      for (final entry in quoteExpiresAt.entries)
        if (!entry.value.isAfter(at)) entry.key,
    ];
    for (final id in spent) {
      _discardExpiredQuote(id, now: at);
    }
    return spent.isNotEmpty;
  }

  /// The earliest time a quote held now runs out, or null.
  DateTime? get nextQuoteExpiry {
    DateTime? next;
    for (final at in quoteExpiresAt.values) {
      if (next == null || at.isBefore(next)) next = at;
    }
    return next;
  }

  double priceFor(String id, double catalog, {DateTime? now}) {
    _discardExpiredQuote(id, now: now);
    return offeredPrices[id] ?? catalog;
  }

  double? authoritativePriceFor(String id, {DateTime? now}) {
    if (!quoteIsAvailable(id, now: now)) return null;
    final quote = authoritativeQuotes[id]!;
    return majorOf(quote);
  }

  /// Selects [id]. [catalog] is its list price, held as the price only when
  /// it is in this pickup's currency ([catalogCurrency]).
  void selectRide(
    String id,
    double catalog, {
    String catalogCurrency = Money.defaultCurrency,
  }) {
    selectedRideId = id;
    // G26 (G-S2): a 0 list price means "not quoted yet", never a fare.
    if (catalog > 0 &&
        catalogCurrency == currency &&
        !_expiredQuoteIds.contains(id)) {
      offeredPrices.putIfAbsent(id, () => catalog);
    }
  }

  /// Whether [id] has a price to show in this pickup's currency: a quote,
  /// or a list price in the same currency. Not once its quote ran out:
  /// the list price is not that fare (rider-u185).
  bool hasPriceFor(
    String id, {
    required String catalogCurrency,
    double? catalogPrice,
    DateTime? now,
  }) {
    _discardExpiredQuote(id, now: now);
    if (_heldOffers.contains(id)) return false;
    // L-a R1/R3 (owner Q5 A): on a live build a built-in list price is a
    // sample, not a price: only the server's quote or list is shown.
    if (LiveDataOnly.on &&
        (_catalog?.source ?? RideCatalogSource.builtIn) ==
            RideCatalogSource.builtIn) {
      return quoteIsAvailable(id, now: now);
    }
    // G26 (G-S2): a zone row without a list price in its currency is 0
    // until quoted (RideCatalogController._withConfig); that 0 is no price,
    // so the tile shows its loader instead of "0.000 DT".
    return offeredPrices.containsKey(id) ||
        (catalogCurrency == currency &&
            !_expiredQuoteIds.contains(id) &&
            (catalogPrice == null || catalogPrice > 0));
  }

  /// The chosen row, resolved by its id ([selectedPayment]).
  RidePaymentItem? selectedPaymentItem() {
    final list = payments();
    if (list.isEmpty) return null;
    return list[selectedPayment];
  }

  /// How often the rider chose a method here.
  int _choices = 0;

  /// The method is the rider's: chosen here, or the default that was read.
  bool get paymentKnown => _choices > 0 || (_defaultRead && _wanted == null);

  void selectPayment(int index) {
    final list = payments();
    if (list.isEmpty) return;
    _choices++;
    selectedPayment = index;
    _wanted = null;
    _persistSelectedBrand();
    settleDefaultPayment();
  }

  void selectPaymentNamed(String? name) {
    final needle = name?.trim();
    if (needle == null || needle.isEmpty) return;
    // Bookings saved before the change said "Pay in car" or "Swish"
    // (removed, owner Q7): both are Cash now.
    final legacy = needle.toLowerCase();
    if (legacy == 'cash' || legacy == 'swish' || legacy == 'pay in car') {
      _wanted = null;
      selectPaymentByBrand('cash');
      return;
    }
    bool named(RidePaymentItem item) =>
        item.brand == needle || item.name.toLowerCase() == needle.toLowerCase();
    final list = payments();
    final i = list.indexWhere(named);
    if (i >= 0) {
      selectedPayment = i;
      _wanted = null;
    } else {
      // A reservation or return ride paid with Movera Wallet: the wallet
      // row is offered once the balance has loaded (rider-u186).
      _wanted = named;
    }
  }

  void selectPaymentByBrand(String? brand) {
    final needle = brand?.trim();
    if (needle == null || needle.isEmpty) return;
    final list = payments();
    final i = list.indexWhere((item) => item.brand == needle);
    if (i >= 0) selectedPayment = i;
  }

  Future<void> restoreDefaultPayment() async {
    final store = _paymentStore;
    final choices = _choices;
    final saved = store == null ? null : await store.read();
    // Chosen meanwhile: the default that comes late never replaces it.
    if (choices != _choices) return;
    final list = payments();
    if (saved == null || !list.any((item) => item.brand == saved)) {
      _selectDefaultPayment();
      // Not offered yet (the wallet before its balance has loaded).
      if (saved != null) _wanted = (item) => item.brand == saved;
    } else {
      _wanted = null;
      selectPaymentByBrand(saved);
    }
    selectedPaymentItem();
  }

  /// Q7: the zone's payment methods. Keeps the chosen method when it is
  /// still offered, else falls back to the default.
  void setZonePaymentMethods(List<String> methods) {
    _keepPayment(() => zonePaymentMethods = List.unmodifiable(methods));
  }

  /// Keeps the chosen method when the list changes (e.g. the wallet
  /// appears), or takes the one asked for before the wallet was offered.
  void setWalletBalance(double balance) {
    _keepPayment(() => walletBalance = balance);
  }

  void _persistSelectedBrand() {
    final store = _paymentStore;
    if (store == null) return;
    final selected = selectedPaymentItem();
    if (selected == null) return;
    unawaited(store.save(selected.brand));
  }

  /// The method of the booked ride being changed: it stays listed, whatever
  /// a new ride for later offers (the screen shows the ride as it is).
  String? bookedPayment;

  /// Now and later offer other methods ([LaterRideMethods]). A method that
  /// drops out comes back with its mode, unless the rider chose another one
  /// meanwhile. Never stored as the rider's choice.
  void _setMode(BookingMode mode) {
    final before = selectedPaymentItem()?.brand;
    bookingMode = mode;
    _reselect(before);
    if (before != null && selectedPaymentItem()?.brand != before) {
      _wanted = (item) => item.brand == before;
    }
  }

  void setBookingMode(BookingMode mode) {
    if (lockBookingMode && mode != BookingMode.scheduled) return;
    final before = _pricedAsBooked;
    _setMode(mode);
    if (mode == BookingMode.now) {
      scheduledFor = null;
    }
    _onPricingChanged(before);
  }

  void scheduleFor(DateTime? at) {
    final before = _pricedAsBooked;
    scheduledFor = at;
    if (at == null) {
      if (!lockBookingMode) {
        _setMode(BookingMode.now);
      }
    } else {
      _setMode(BookingMode.scheduled);
    }
    _onPricingChanged(before);
  }

  String? quoteIdFor(String id, {DateTime? now}) {
    _discardExpiredQuote(id, now: now);
    return quoteIds[id];
  }

  RideQuote? quoteForBooking(String id, {DateTime? now}) {
    _discardExpiredQuote(id, now: now);
    return authoritativeQuotes[id];
  }

  DateTime? expiryFor(String id) => quoteExpiresAt[id];

  double changeOffer({
    required String id,
    required double catalog,
    required int delta,
  }) {
    final current = priceFor(id, catalog);
    final next = _fare.nudge(current: current, catalog: catalog, delta: delta);
    offeredPrices[id] = next;
    return next;
  }
}

class _QuoteLoadCancelled implements Exception {
  const _QuoteLoadCancelled();
}

/// True for the server's "no open zone here" answer (contract v0.11.0
/// §20: `403 forbidden`, reason `service_not_available`).
bool isNotServedError(Object error) =>
    error is ApiError &&
    error.statusCode == 403 &&
    error.detail == 'service_not_available';

/// v0.18.44 §67 (contract.json#sameAddress): `400 invalid_request` reason
/// `dropoff_too_close`.
bool isDropoffTooCloseError(Object error) =>
    error is ApiError &&
    error.statusCode == 400 &&
    error.detail == 'dropoff_too_close';
