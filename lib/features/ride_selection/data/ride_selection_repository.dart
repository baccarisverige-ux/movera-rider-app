import 'package:movera_rider/features/ride_selection/domain/ride_selection.dart';

class RideSelectionRepository {
  /// The built-in catalog: what the app ships with. Live categories come
  /// from the server through `RideCatalogController`; this list is the last
  /// fallback when neither the server nor the cache can answer.
  List<RideCatalogItem> rides() => builtInRides;

  static const List<RideCatalogItem> builtInRides = [
    RideCatalogItem(
      id: 'economy',
      image: 'assets/images/rides/movera.webp',
      name: 'Movera',
      note: 'Affordable and convenient rides',
      arrival: '8 min',
      etaMin: 8,
      price: 259,
      seats: 4,
      badge: 'RECOMMENDED',
    ),
    RideCatalogItem(
      id: 'comfort',
      image: 'assets/images/rides/comfort.webp',
      name: 'Comfort',
      note: 'Newer cars with extra legroom',
      arrival: '11 min',
      etaMin: 11,
      price: 339,
      seats: 4,
    ),
    RideCatalogItem(
      id: 'premium',
      image: 'assets/images/rides/premium.webp',
      name: 'Premium',
      note: 'Premium cars with top-rated drivers',
      arrival: '11 min',
      etaMin: 11,
      price: 369,
      seats: 4,
    ),
    RideCatalogItem(
      id: 'priority',
      image: 'assets/images/rides/priority.webp',
      name: 'Priority',
      note: 'More options, less waiting',
      arrival: '6 min',
      etaMin: 6,
      price: 289,
      seats: 4,
      badge: 'FASTER',
    ),
    RideCatalogItem(
      id: 'xl',
      image: 'assets/images/rides/xl.webp',
      name: 'Movera XL',
      note: 'Cars for larger groups (6 people)',
      arrival: '12 min',
      etaMin: 12,
      price: 399,
      seats: 6,
    ),
    RideCatalogItem(
      id: 'electric',
      image: 'assets/images/rides/electric.webp',
      name: 'Electric',
      note: 'Quiet and fossil-free cars',
      arrival: '9 min',
      etaMin: 9,
      price: 259,
      seats: 4,
      glyph: 'bolt',
    ),
    RideCatalogItem(
      id: 'pet',
      image: 'assets/images/rides/pet.webp',
      name: 'Movera Pet',
      note: 'Pet-friendly rides',
      arrival: '10 min',
      etaMin: 10,
      price: 279,
      seats: 4,
      glyph: 'pets',
    ),
    // Categories the admin may switch on later; the pictures ship with the
    // app, the admin decides what is shown.
    RideCatalogItem(
      id: 'van',
      image: 'assets/images/rides/van.webp',
      name: 'Van',
      note: 'Groups and luggage',
      arrival: '14 min',
      etaMin: 14,
      price: 449,
      seats: 8,
      glyph: 'van',
    ),
    RideCatalogItem(
      id: 'wheelchair',
      image: 'assets/images/rides/wheelchair.webp',
      name: 'Wheelchair',
      note: 'Ramp or lift, driver helps on board',
      arrival: '15 min',
      etaMin: 15,
      price: 289,
      seats: 4,
      glyph: 'wheelchair',
    ),
    RideCatalogItem(
      id: 'business',
      image: 'assets/images/rides/business.webp',
      name: 'Business',
      note: 'Quiet ride, receipt for your company',
      arrival: '10 min',
      etaMin: 10,
      price: 399,
      seats: 4,
      glyph: 'briefcase',
    ),
    RideCatalogItem(
      id: 'airport',
      image: 'assets/images/rides/airport.webp',
      name: 'Airport',
      note: 'Fixed price, flight tracked, extra luggage',
      arrival: '12 min',
      etaMin: 12,
      price: 429,
      seats: 4,
      glyph: 'plane',
    ),
    RideCatalogItem(
      id: 'child_seat',
      image: 'assets/images/rides/kids.webp',
      name: 'Kids seat',
      note: 'Child seat already fitted',
      arrival: '12 min',
      etaMin: 12,
      price: 279,
      seats: 4,
      glyph: 'child',
    ),
    RideCatalogItem(
      id: 'women',
      image: 'assets/images/rides/women.webp',
      name: 'Women driver',
      note: 'A woman behind the wheel',
      arrival: '13 min',
      etaMin: 13,
      price: 279,
      seats: 4,
      glyph: 'person',
    ),
    RideCatalogItem(
      id: 'delivery',
      image: 'assets/images/rides/delivery.webp',
      name: 'Delivery',
      note: 'Send a parcel across town',
      arrival: '9 min',
      etaMin: 9,
      price: 199,
      seats: 2,
      glyph: 'parcel',
    ),
  ];

  /// Ride payment methods (owner Q7 FINAL, G8 item 2): Cash ("Pay in
  /// car"), Card and Apple Pay in every country, as the zone's config lists them, plus the
  /// Movera Wallet balance. No Swish, Klarna or PayPal anywhere.
  List<RidePaymentItem> payments() => const [
    RidePaymentItem(
      brand: 'wallet',
      name: 'Movera Wallet',
      detail: 'Pay from your balance',
    ),
    RidePaymentItem(
      brand: 'apple',
      name: 'Apple Pay',
      detail: 'Pays when the search starts',
    ),
    // W3 (cardPayments.googlePay, v0.18.223): Google Pay, Android only.
    RidePaymentItem(
      brand: 'google_pay',
      name: 'Google Pay',
      detail: 'Pays when the search starts',
    ),
    RidePaymentItem(brand: 'cards', name: 'Card', detail: 'Visa, Mastercard'),
    RidePaymentItem(
      brand: 'cash',
      name: 'Cash',
      detail: 'Pay the driver in cash',
    ),
  ];
}
