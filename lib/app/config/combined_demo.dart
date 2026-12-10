import 'package:flutter/painting.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/core/storage/preferences_store.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_cards_config.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_cards/home_wide_card.dart';
import 'package:movera_rider/features/wallet/data/wallet_repository.dart';
import 'package:movera_rider/features/wallet/domain/voucher_redeemer.dart';

/// COMBINED-TEST (branch claude/combined-test-20261210 ONLY, never main):
/// one TestFlight that shows all of the day's rider work on a phone.
///
/// `--dart-define=COMBINED_DEMO=true` turns on, with local fixtures:
/// - wallet pay-in-car-only + half sheet + voucher row (30 kr, DEMO50 +50 kr)
/// - Home cards story (3 demo cards)
/// - an automatic -20 % Movera discount on every quote
/// - pay-in-car Movera credit lines on the receipt and the trip screen
/// - the new categories in Choose a ride, with RECOMMENDED / FASTER badges
///
/// The real server is still asked for everything it answers today; the
/// demo only adds to or reshapes its answers on the phone. OFF (every other
/// build) = nothing here runs.
const bool kCombinedDemo = bool.fromEnvironment('COMBINED_DEMO');

abstract final class CombinedDemo {
  /// Can be flipped by tests; the build value otherwise.
  static bool on = kCombinedDemo;

  static const discountPercent = 20;
  static const walletStartKr = 30.0;
  static const voucherCode = 'DEMO50';
  static const voucherMinor = 5000;

  /// Before runApp: Home cards and the demo wallet balance.
  static Future<void> start() async {
    if (!on) return;
    HomeCardsSettings.enabled = true;
    HomeCardsSettings.config.value = homeCards();
    HomeCardImages.provider = cardPicture;
    await _seedWallet();
  }

  static const _seededKey = 'combined_demo_wallet_seeded';

  static Future<void> _seedWallet() async {
    try {
      final prefs = await PreferencesStore.load();
      if (prefs.getBool(_seededKey) == true) return;
      await WalletStore().saveBalance(walletStartKr);
      await prefs.setBool(_seededKey, true);
    } catch (_) {
      // The demo carries on with whatever the phone holds.
    }
  }

  // ---------------------------------------------------------------- Home

  static Map<String, String> _l(String sv, String en, String fr) => {
    'sv': sv,
    'en': en,
    'fr': fr,
  };

  /// The demo cards' pictures are app assets, named by a made-up https
  /// address (the card only takes https pictures from the server).
  static const pictureHost = 'demo.movera.invalid';
  static String _picture(String asset) => 'https://$pictureHost/$asset';

  static ImageProvider cardPicture(String url) {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host == pictureHost) {
      return AssetImage(uri.path.substring(1));
    }
    return NetworkImage(url);
  }

  /// The approved story (plan/mockups/home-card-today-vs-new.png and
  /// home-cards-banner-story-big.mp4): wide card, text and button left,
  /// picture right, story bars above.
  static HomeCardsConfig homeCards() => HomeCardsConfig.fromJson({
    'serve': true,
    'storySeconds': 4,
    'switchMs': 900,
    'cards': [
      {
        'id': 'demo-plan-ahead',
        'kind': 'plan_ahead',
        'order': 1,
        'title': _l(
          'Planera i förväg. Res i tid.',
          'Plan ahead. Ride on time.',
          "Planifiez. Partez à l'heure.",
        ),
        'body': _l(
          'Boka din resa i förväg.',
          'Book your ride in advance.',
          "Réservez votre trajet à l'avance.",
        ),
        'button': _l('Boka en resa', 'Schedule a ride', 'Planifier'),
        'action': 'open_schedule',
        'colour': '#2D5878',
        'imageUrl': _picture('assets/images/demo_card_plan.webp'),
        'alt': _l('Resenär i en bil', 'Rider in a car', 'Passager en voiture'),
      },
      {
        'id': 'demo-promo',
        'kind': 'default',
        'order': 2,
        'title': _l(
          '20 % rabatt på varje resa',
          '20% off every ride',
          '20 % sur chaque trajet',
        ),
        'body': _l(
          'Rabatten dras automatiskt.',
          'The discount is applied automatically.',
          'La remise est appliquée automatiquement.',
        ),
        'button': _l('Boka en resa', 'Book a ride', 'Réserver'),
        'action': 'open_plan_ride',
        'colour': '#D6E4F6',
        'imageUrl': _picture('assets/images/demo_card_promo.webp'),
        'alt': _l('En Movera-bil', 'A Movera car', 'Une voiture Movera'),
      },
      {
        'id': 'demo-wallet',
        'kind': 'default',
        'order': 3,
        'title': _l(
          'Koden DEMO50 ger 50 kr',
          'Code DEMO50 adds 50 kr',
          'Le code DEMO50 ajoute 50 kr',
        ),
        'body': _l(
          'Lägg in koden i plånboken.',
          'Enter the code in your wallet.',
          'Saisissez le code dans le portefeuille.',
        ),
        'button': _l('Boka en resa', 'Book a ride', 'Réserver'),
        'action': 'open_plan_ride',
        'colour': '#3A3F4B',
        'imageUrl': _picture('assets/images/demo_card_wallet.webp'),
        'alt': _l('Movera-plånboken', 'The Movera wallet', 'Le portefeuille'),
      },
    ],
  })!;

  // -------------------------------------------------------------- Wallet

  /// DEMO50 adds 50 kr, kept on the phone so the half sheet shows it again.
  static VoucherRedeemer vouchers() => _DemoVoucherRedeemer();

  // ----------------------------------------------------------- Categories

  static const _extra = <RiderConfigCategory>[
    RiderConfigCategory(id: 'priority', label: 'Priority', seats: 4, sort: 15),
    RiderConfigCategory(
      id: 'wheelchair',
      label: 'Wheelchair',
      seats: 4,
      sort: 60,
    ),
    RiderConfigCategory(
      id: 'child_seat',
      label: 'Booster seat',
      seats: 4,
      sort: 61,
    ),
    RiderConfigCategory(id: 'pet', label: 'Pet', seats: 4, sort: 62),
    RiderConfigCategory(
      id: 'premium_electric',
      label: 'Premium Electric',
      seats: 4,
      sort: 63,
    ),
    RiderConfigCategory(
      id: 'women_for_women',
      label: 'Women for women',
      seats: 4,
      sort: 64,
    ),
    RiderConfigCategory(id: 'courier', label: 'Courier', seats: 1, sort: 65),
    RiderConfigCategory(
      id: 'transport',
      label: 'Transport',
      seats: 2,
      sort: 66,
    ),
  ];

  /// The zone's categories plus the new ones it does not serve yet; every
  /// badge object dropped so the built-in RECOMMENDED / FASTER show.
  static List<RiderConfigCategory> categories(
    List<RiderConfigCategory> served,
  ) {
    final ids = {for (final c in served) c.id};
    final out = [
      for (final c in served)
        RiderConfigCategory(
          id: c.id,
          label: c.label,
          seats: c.seats,
          sort: c.sort,
          line: c.line,
        ),
      for (final c in _extra)
        if (!ids.contains(c.id)) c,
    ];
    if (!ids.contains('economy')) {
      out.add(
        const RiderConfigCategory(
          id: 'economy',
          label: 'Movera',
          seats: 4,
          sort: 0,
        ),
      );
    }
    return out;
  }

  // --------------------------------------------------------------- Quotes

  /// Price factor of a demo category against the cheapest served quote.
  static const _factor = <String, double>{
    'economy': 1.0,
    'priority': 1.25,
    'wheelchair': 1.3,
    'child_seat': 1.1,
    'pet': 1.15,
    'premium_electric': 1.8,
    'women_for_women': 1.1,
    'courier': 0.9,
    'transport': 1.6,
  };

  /// The server's quote list with a -20 % Movera promotion on every quote
  /// and a quote for each demo category the server does not price.
  static List<Object?> quotes(Object? raw) {
    final served = [
      if (raw is List)
        for (final q in raw)
          if (q is Map) Map<String, dynamic>.from(q),
    ];
    if (served.isEmpty) return const [];
    final ids = {for (final q in served) q['categoryId']};
    Map<String, dynamic> base = served.first;
    for (final q in served) {
      if (q['categoryId'] == 'economy') base = q;
    }
    final added = <Map<String, dynamic>>[
      for (final entry in _factor.entries)
        if (!ids.contains(entry.key)) _scaled(base, entry.key, entry.value),
    ];
    return [
      for (final q in [...served, ...added]) _discounted(q),
    ];
  }

  static int? _minor(Object? money) =>
      money is Map && money['amountMinor'] is num
      ? (money['amountMinor'] as num).round()
      : null;

  static Map<String, dynamic> _scaled(
    Map<String, dynamic> base,
    String id,
    double factor,
  ) {
    final total = _minor(base['total']) ?? 0;
    final currency =
        (base['total'] as Map?)?['currency'] as String? ??
        Money.defaultCurrency;
    final minor = ((total * factor) / 100).round() * 100;
    return {
      ...base,
      'quoteId': 'demo-$id-${base['quoteId']}',
      'categoryId': id,
      'total': {'amountMinor': minor, 'currency': currency},
      'fareLines': [
        {
          'code': 'base',
          'amount': {'amountMinor': minor, 'currency': currency},
        },
      ],
    };
  }

  static Map<String, dynamic> _discounted(Map<String, dynamic> q) {
    final total = _minor(q['total']);
    final currency = (q['total'] as Map?)?['currency'];
    if (total == null || total <= 0 || currency is! String) return q;
    if (q['appliedDiscount'] != null) return q;
    final off = (total * discountPercent / 100).round();
    final lines = [
      if (q['fareLines'] is List)
        for (final l in q['fareLines'] as List)
          if (l is Map && l['code'] != 'discount') l,
      {
        'code': 'discount',
        'amount': {'amountMinor': -off, 'currency': currency},
        'paidBy': 'movera',
      },
    ];
    return {
      ...q,
      'total': {'amountMinor': total - off, 'currency': currency},
      'fareLines': lines,
      'appliedDiscount': {
        'source': 'promotion',
        'id': 'demo-20',
        'amount': {'amountMinor': off, 'currency': currency},
        'paidBy': 'movera',
      },
    };
  }

  // -------------------------------------------------------------- Receipt

  /// A receipt as a pay-in-car trip with the -20 % Movera discount and
  /// 30 kr from the wallet; [served] is the server's receipt when it has
  /// one.
  static Map<String, dynamic> receipt(
    String tripId,
    Map<String, dynamic>? served,
  ) {
    final base = served ?? const <String, dynamic>{};
    final currency =
        (base['total'] as Map?)?['currency'] as String? ??
        Money.defaultCurrency;
    final total = _minor(base['total']) ?? 18900;
    final discount = (total * discountPercent / 100).round();
    final wallet = total - discount >= 3000 ? 3000 : 0;
    final cash = total - discount - wallet;
    return {
      ...base,
      'tripId': base['tripId'] ?? tripId,
      'paymentMethod': 'cash',
      'total': {'amountMinor': total, 'currency': currency},
      'walletPaid': {'amountMinor': wallet, 'currency': currency},
      'cashPaid': {'amountMinor': cash, 'currency': currency},
      'fareLines': [
        {
          'code': 'base',
          'amount': {'amountMinor': total, 'currency': currency},
        },
        {
          'code': 'discount',
          'amount': {'amountMinor': -discount, 'currency': currency},
          'paidBy': 'movera',
        },
      ],
    };
  }

  /// The trip screen's Movera credit for a fare (the -20 % discount).
  static Money? tripCredit(Money? fare) {
    if (fare == null || fare.amountMinor <= 0) return null;
    return Money(
      (fare.amountMinor * discountPercent / 100).round(),
      fare.currency,
    );
  }
}

class _DemoVoucherRedeemer implements VoucherRedeemer {
  final Set<String> _used = {};

  @override
  Future<VoucherOutcome> redeem(String code, {required String currency}) async {
    final key = code.trim().toUpperCase();
    if (key != CombinedDemo.voucherCode) return const VoucherInvalid();
    if (!_used.add(key)) return const VoucherUsed();
    final store = WalletStore(currency: currency);
    final now = await store.loadBalance();
    final next = now + CombinedDemo.voucherMinor / 100;
    await store.saveBalance(next);
    return VoucherCredited(
      Money(CombinedDemo.voucherMinor, currency),
      balance: Money((next * 100).round(), currency),
    );
  }
}
