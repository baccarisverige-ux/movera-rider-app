import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_screen_memory.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/wallet/application/rider_refunds_repository.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'payment_screen_fakes.dart';

/// Job C9: a server that answers every read after [delays] (default
/// [delay]); [fails] answer with an error after their delay. It records
/// when each read started, on the test's fake clock.
class SlowServer {
  SlowServer(
    this.delay, {
    this.delays = const {},
    this.fails = const {},
    this.balanceMinor = 5000,
    this.refunds = true,
  });

  final Duration delay;
  final Map<String, Duration> delays;
  final Set<String> fails;
  final int balanceMinor;
  final bool refunds;

  /// Each network read the Payments tab makes.
  static const reads = [
    'cards',
    'config',
    'cardAddable',
    'vouchers',
    'balance',
    'defaults',
    'refunds',
  ];

  final starts = <String, Duration>{};

  /// The end of the step being pumped (set by [openAndWatch]).
  Duration now = Duration.zero;

  Future<T> _read<T>(String name, T Function() answer) async {
    starts.putIfAbsent(name, () => now);
    await Future<void>.delayed(delays[name] ?? delay);
    if (fails.contains(name)) throw StateError('$name failed');
    return answer();
  }

  late final store = _SlowCards(this, [visa]);
  late final defaultsServer = _SlowDefaults(
    this,
    const ProfilePaymentDefaults(
      personal: PaymentDefault(method: 'card', paymentMethodId: 'pm_visa'),
    ),
  );

  /// One zone config read per opening; the methods are asked from it.
  Future<void>? _config;
  Future<MethodOffer> offer(String method) async {
    await (_config ??= _read('config', () {}));
    return MethodOffer.available;
  }

  PaymentScreenController controller({PaymentScreenMemory? memory}) =>
      PaymentScreenController(
        defaults: ProfilePaymentDefaultController(
          repository: defaultsServer,
          legacy: MemoryDefaultPaymentStore('cash'),
          offer: offer,
          cards: () async => store.cards,
          platform: () => TargetPlatform.iOS,
          clock: () => paymentNow,
        ),
        cards: SavedCardsController(store: store),
        offer: offer,
        // The live build lists Pay in car at once (Rule D).
        initialMethods: const ['cash'],
        shownBalance: () => _read('balance', () => Money(balanceMinor, 'SEK')),
        // A local read (the phone's own storage).
        loadBusiness: () async => false,
        saveBusiness: (_) async {},
        cardAddable: () => _read('cardAddable', () => true),
        vouchersAvailable: () => _read('vouchers', () => true),
        platform: () => TargetPlatform.iOS,
        clock: () => paymentNow,
        memory: memory,
      );

  RiderRefundsRepository refundsRepository() => RiderRefundsRepository(
    api: ApiClient(
      env: const AppEnv(
        flavor: AppFlavor.staging,
        apiBaseUrl: 'https://x.invalid',
      ),
      client: MockClient(
        (_) => _read(
          'refunds',
          () => http.Response(
            jsonEncode({
              'items': [
                if (refunds)
                  {
                    'refundId': 'rfd_waits',
                    'tripId': 'trp_1',
                    'amount': {'amountMinor': 300, 'currency': 'SEK'},
                    'reason': 'x',
                    'status': 'done',
                    'destination': null,
                    'payoutStatus': null,
                    'createdAt': DateTime.now()
                        .subtract(const Duration(days: 1))
                        .toUtc()
                        .toIso8601String(),
                    'choices': ['wallet', 'swish', 'bank'],
                  },
              ],
              'nextCursor': null,
            }),
            200,
          ),
        ),
      ),
    ),
  );
}

class _SlowCards extends MemorySavedCardsStore {
  _SlowCards(this.server, super.cards);
  final SlowServer server;

  @override
  Future<List<SavedCard>> read() => server._read('cards', () => cards);
}

class _SlowDefaults extends FakeDefaults {
  _SlowDefaults(this.server, super.defaults);
  final SlowServer server;

  @override
  Future<ProfilePaymentDefaults?> load() =>
      server._read('defaults', () => defaults);
}

/// What the rider sees in one frame.
@immutable
class Seen {
  const Seen({
    required this.at,
    required this.parts,
    required this.places,
    required this.balance,
    required this.marked,
  });

  final Duration at;

  /// The parts shown, top to bottom.
  final List<String> parts;

  /// Where each part's top is (pt).
  final Map<String, double> places;
  final String? balance;
  final String? marked;

  bool sameAs(Seen other) =>
      listEquals(parts, other.parts) &&
      mapEquals(places, other.places) &&
      balance == other.balance &&
      marked == other.marked;

  @override
  String toString() =>
      '${at.inMilliseconds} ms: $parts, balance $balance, mark $marked';
}

Seen look(WidgetTester tester, Duration at) {
  final parts = <String, double>{};
  void part(String name, Finder finder) {
    if (finder.evaluate().isEmpty) return;
    parts[name] = tester.getTopLeft(finder.first).dy;
  }

  part('refund', find.byKey(const ValueKey('refund-waiting-rfd_waits')));
  part('payingAs', find.textContaining('Paying as'));
  part('balance', find.byKey(const ValueKey('movera-credit-line')));
  part('balanceQuiet', find.byKey(const ValueKey('movera-balance-quiet')));
  part('voucher', find.byKey(const ValueKey('movera-add-voucher')));
  part('heading', find.byKey(const ValueKey('payment-methods-heading')));
  for (final brand in ['apple', 'cash', 'card:pm_visa']) {
    part(brand, find.byKey(ValueKey('payment-row-$brand')));
  }
  part('addCard', find.byKey(const ValueKey('payment-add-method')));
  final names = parts.keys.toList()
    ..sort((a, b) => parts[a]!.compareTo(parts[b]!));
  String? balance;
  final line = find.byKey(const ValueKey('movera-credit-line'));
  if (line.evaluate().isNotEmpty) {
    balance = [
      for (final e
          in find
              .descendant(of: line, matching: find.byType(RichText))
              .evaluate())
        (e.widget as RichText).text.toPlainText(),
    ].join(' ');
  }
  String? marked;
  final mark = find.byKey(const ValueKey('payment-row-selected'));
  if (mark.evaluate().isNotEmpty) {
    final row = find.ancestor(
      of: mark.first,
      matching: find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('payment-row-'),
      ),
    );
    marked = (tester.widget(row.first).key! as ValueKey<String>).value
        .substring('payment-row-'.length);
  }
  return Seen(
    at: at,
    parts: names,
    places: parts,
    balance: balance,
    marked: marked,
  );
}

/// Opens the Payments tab on 390x844 and looks at it every [step] for
/// [length]. Returns every frame that differed from the one before.
Future<List<Seen>> openAndWatch(
  WidgetTester tester,
  SlowServer server, {
  PaymentScreenMemory? memory,
  PaymentScreenController? controller,
  Duration length = const Duration(seconds: 5),
  Duration step = const Duration(milliseconds: 50),
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  server.now = Duration.zero;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: WalletPaymentsTab(
          key: UniqueKey(),
          refunds: server.refundsRepository(),
          controller:
              controller ??
              server.controller(memory: memory ?? PaymentScreenMemory()),
          onAddPaymentMethod: () async => false,
          onAddVoucher: () async => false,
        ),
      ),
    ),
  );
  final frames = <Seen>[look(tester, Duration.zero)];
  var at = Duration.zero;
  while (at < length) {
    server.now = at + step;
    await tester.pump(step);
    at += step;
    final seen = look(tester, at);
    if (!seen.sameAs(frames.last)) frames.add(seen);
  }
  return frames;
}
