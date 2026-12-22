import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/trip_zone_config.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/payment_screen_wiring.dart';
import 'package:movera_rider/features/payments/domain/payment_default.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/default_payment_store.dart';
import 'package:movera_rider/features/payments/data/profile_payment_defaults_repository.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart' show visa;

/// The server's stored default is a card that is gone.
class _CardDefault extends ApiProfilePaymentDefaultsRepository {
  _CardDefault(ApiClient api) : super(api: api);
  @override
  Future<ProfilePaymentDefaults?> load() async => const ProfilePaymentDefaults(
    personal: PaymentDefault(method: 'card', paymentMethodId: 'pm_gone'),
  );
}

/// Plan job 6, second part: "Couldn't save that change" after choosing a
/// card. The server checks the method in `?zoneId=`, else in its own
/// default zone (movera-server src/riders/paymentDefaultsRoutes.ts:33).
/// This stand-in does the same: card is ON in Paris (the rider's zone) and
/// OFF in the default zone.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late List<Uri> puts;

  ApiClient server({required String defaultZone, String cardZone = 'FR-PC'}) =>
      ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.example.test',
        ),
        client: MockClient((request) async {
          if (request.method == 'PUT') {
            puts.add(request.url);
            final zone = request.url.queryParameters['zoneId'] ?? defaultZone;
            final method = (jsonDecode(request.body) as Map)['method'];
            if (method == 'card' && zone != cardZone) {
              return http.Response(
                jsonEncode({
                  'code': 'invalid_request',
                  'reason': 'payment_method_not_available',
                  'message': 'This payment method cannot be used.',
                }),
                400,
              );
            }
          }
          return http.Response(
            jsonEncode({'personal': null, 'business': null}),
            200,
          );
        }),
      );

  Future<PaymentScreenController> pickCard({
    required String defaultZone,
    MethodOffer card = MethodOffer.available,
    String? riderZone = 'FR-PC',
    String cardZone = 'FR-PC',
  }) async {
    puts = [];
    Future<MethodOffer> offer(String m) async => m == 'cash'
        ? MethodOffer.available
        : (m == 'card' ? card : MethodOffer.off);
    final store = MemorySavedCardsStore([visa]);
    final c = PaymentScreenController(
      defaults: ProfilePaymentDefaultController(
        repository: ApiProfilePaymentDefaultsRepository(
          api: server(defaultZone: defaultZone, cardZone: cardZone),
        ),
        legacy: MemoryDefaultPaymentStore('cash'),
        offer: offer,
        cards: () async => store.cards,
      ),
      cards: SavedCardsController(store: store),
      offer: offer,
      shownBalance: () async => null,
      loadBusiness: () async => false,
      saveBusiness: (_) async {},
      businessAllowed: false,
      platform: () => TargetPlatform.iOS,
      listZoneId: () => riderZone,
    );
    addTearDown(c.dispose);
    await c.load();
    final cards = c.rows.where((r) => r.kind == PaymentRowKind.card).toList();
    if (cards.isNotEmpty) await c.select(cards.first);
    return c;
  }

  test('card off in the rider\'s own zone: no card row to choose', () async {
    final c = await pickCard(defaultZone: 'Z001', card: MethodOffer.off);
    expect(c.rows.map((r) => r.kind), [PaymentRowKind.cash]);
    expect(puts, isEmpty);
  });

  test('control: card on in the server\'s default zone is saved', () async {
    final c = await pickCard(defaultZone: 'FR-PC');
    expect(puts, hasLength(1));
    expect(c.saveFailed, isFalse);
  });

  test('card on in the rider\'s zone, off in the server\'s default zone: '
      'the card is saved', () async {
    final c = await pickCard(defaultZone: 'Z001');
    expect(puts, hasLength(1), reason: 'set-up: the card was chosen');
    expect(puts.single.queryParameters, {'zoneId': 'FR-PC'});
    expect(
      c.saveFailed,
      isFalse,
      reason: '"Couldn\'t save that change"; asked: ${puts.single.query}',
    );
  });

  test('reverse: card on in the server\'s default zone, off in the rider\'s '
      'zone (the list was read before): refused', () async {
    final c = await pickCard(defaultZone: 'Z001', cardZone: 'Z001');
    expect(puts.single.queryParameters, {'zoneId': 'FR-PC'});
    expect(c.saveFailed, isTrue);
    expect(c.selected, const PaymentDefault(method: 'cash'));
  });

  test('no zone known: none is sent, as before', () async {
    for (final zone in [null, '']) {
      await pickCard(defaultZone: 'FR-PC', riderZone: zone);
      expect(puts.single.hasQuery, isFalse, reason: 'zone "$zone"');
    }
  });

  /// The app's own wiring on a config repository whose server knows only
  /// the zones [known]; answers the PUTs made by one tap on Pay in car.
  Future<List<Uri>> appPuts(
    Set<String> known, {
    RideMethods Function()? ride,
    String? rideZone,
  }) async {
    final scope = AppScope.instance;
    final before = scope.riderConfig;
    final config = ApiRiderConfigRepository(
      cache: MemoryRiderConfigCache(),
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://api.example.test',
        ),
        client: MockClient((r) async {
          final zone = r.url.queryParameters['zoneId'];
          if (!known.contains(zone)) {
            return http.Response('{"code":"not_found","message":"zone"}', 404);
          }
          return http.Response(
            jsonEncode({
              ...SeedRiderConfigRepository.seedDocument,
              'zoneId': zone,
              'version': 40,
            }),
            200,
          );
        }),
      ),
    );
    scope.riderConfig = config;
    addTearDown(() {
      scope.riderConfig = before;
      config.dispose();
    });
    final sent = <String>[];
    final print = debugPrint;
    debugPrint = (m, {wrapWidth}) => sent.add(m ?? '');
    addTearDown(() => debugPrint = print);
    final rideConfig = rideZone == null ? null : await config.forZone(rideZone);
    final c = appPaymentScreenController(
      shownBalance: () async => null,
      ride: ride,
      rideZoneId: () => servedZoneIdOf(rideConfig),
    );
    await c.load();
    final cash = c.rows.firstWhere((r) => r.kind == PaymentRowKind.cash);
    // Another method first, when there is one, so the tap is a change.
    for (final r in c.rows) {
      if (r.selectable && r.kind != PaymentRowKind.cash) {
        await c.select(r);
        break;
      }
    }
    sent.clear();
    await c.select(cash);
    c.dispose();
    debugPrint = print;
    final path = RegExp(r'path: (\S*/rider/payment-defaults[^,]*),');
    return [
      for (final l in sent)
        if (l.contains('api.PUT'))
          if (path.firstMatch(l) case final m?) Uri.parse(m.group(1)!),
    ];
  }

  test('a removed card: the fallback is written back with the zone it was '
      'checked in; none when that zone is not known', () async {
    for (final zone in ['FR-PC', null]) {
      puts = [];
      final c = ProfilePaymentDefaultController(
        repository: _CardDefault(server(defaultZone: 'Z001')),
        legacy: MemoryDefaultPaymentStore('cash'),
        offer: (_) async => MethodOffer.available,
        offerZoneId: () => zone,
        cards: () async => const [],
        platform: () => TargetPlatform.android,
      );
      await c.defaultFor(RideProfileKind.personal);
      expect(puts.single.queryParameters, {'zoneId': ?zone});
    }
  });

  RideMethods rideMethods() => const RideMethods(
    selectable: ['cash', 'card:demo-visa-4242'],
    current: 'cash',
  );

  test('the app\'s own Payment screen sends the zone its server list is '
      'for', () async {
    final zone = (await currentRiderZone()).id;
    final puts = await appPuts({zone});
    expect(puts.single.queryParameters, {'zoneId': zone});
  });

  test('a zone the server does not know (the stand-in list): Pay in car is '
      'saved with no zone, as before', () async {
    SharedPreferences.setMockInitialValues({
      PrefsDefaultPaymentStore.key: 'apple',
    });
    final puts = await appPuts(const {});
    expect(puts.single.hasQuery, isFalse, reason: '${puts.single}');
  });

  test('a ride\'s sheet: the trip zone of a server list, none for a '
      'stand-in', () async {
    final served = await appPuts(
      {'FR-PC'},
      ride: rideMethods,
      rideZone: 'FR-PC',
    );
    expect(served.single.queryParameters, {'zoneId': 'FR-PC'});
    final standIn = await appPuts(
      const {},
      ride: rideMethods,
      rideZone: 'TN-TC',
    );
    expect(standIn.single.hasQuery, isFalse, reason: '${standIn.single}');
  });

  testWidgets('Choose a ride, opened as Home and Rebook open it (no payment '
      'name), asks for the per-profile default and shows the card', (t) async {
    SharedPreferences.setMockInitialValues({
      PrefsDefaultPaymentStore.key: 'card:demo-visa-4242',
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final log = <String>[];
    final print = debugPrint;
    debugPrint = (m, {wrapWidth}) => log.add(m ?? '');
    addTearDown(() => debugPrint = print);
    t.view.physicalSize = const Size(402, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MoveraScreenUtilInit(
        builder: (_, _) => const MaterialApp(
          home: SelectRide(
            pickupAddress: 'Pickup 1',
            destinationAddress: 'Destination 2',
            pickupPosition: LatLng(59.3326, 18.0649),
            destinationPosition: LatLng(59.3143, 18.0735),
          ),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    final row = t
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('select-ride-payment')).first,
            matching: find.byType(Text),
          ),
        )
        .map((w) => w.data)
        .join(' | ');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
    debugPrint = print;
    debugDefaultTargetPlatformOverride = null;
    expect(
      log.where((l) => l.contains('/rider/payment-defaults')),
      isNotEmpty,
      reason: 'the default of the Payment screen is asked for',
    );
    expect(row, contains('4242'));
  });
}
