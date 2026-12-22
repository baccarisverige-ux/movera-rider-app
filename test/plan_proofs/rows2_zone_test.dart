import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/api_rider_config_repository.dart';
import 'package:movera_rider/core/config/live_data_only.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Payment rows 2, row 8 (worker 5, 2026-12-22): a zone where cards are
/// off, and a zone the app cannot read. A live build ([LiveDataOnly]).
const _live = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://x.invalid',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    L10n.use('en');
    LiveDataOnly.on = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });
  tearDown(() {
    LiveDataOnly.on = false;
    debugDefaultTargetPlatformOverride = null;
    ServerFeatures.clear();
  });

  /// [methods] / [options] as the server serves them; null: no answer.
  ApiRiderConfigRepository repository(
    List<String>? methods, {
    List<String>? available,
    MemoryRiderConfigCache? cache,
  }) => ApiRiderConfigRepository(
    cache: cache ?? MemoryRiderConfigCache(),
    api: ApiClient(
      env: _live,
      client: MockClient((request) async {
        if (methods == null) throw http.ClientException('offline');
        return http.Response(
          jsonEncode({
            ...SeedRiderConfigRepository.seedDocument,
            'version': 7,
            'zoneId': request.url.queryParameters['zoneId'],
            'paymentMethods': methods,
            if (available != null)
              'paymentOptions': [
                for (final m in available) {'method': m, 'status': 'available'},
              ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    ),
  );

  /// The list on Choose a ride with [config], a saved Visa, Apple Pay ready.
  Future<List<String>> list(RiderAppConfig config) async {
    final selection = RideSelectionController(
      currency: 'SEK',
      flags: FeatureFlags(),
      savedCards: SavedCardsController(
        store: MemorySavedCardsStore(const [SavedCard.demo]),
      ),
    );
    addTearDown(selection.dispose);
    await selection.loadSavedCards();
    selection
      ..setZonePaymentMethods(config.paymentMethods)
      ..setPaymentOptions(config.paymentOptions)
      ..setPlatformPayReady(true);
    return [for (final p in selection.payments()) p.brand];
  }

  test('control: a zone with every method offers them', () async {
    final config = await repository(
      ['cash', 'card', 'apple_pay'],
      available: ['cash', 'card', 'apple_pay'],
    ).forZone('SE-STO');
    expect(
      await list(config),
      unorderedEquals(['cash', 'card:demo-visa-4242', 'apple']),
    );
  });

  test('cards off: only Pay in car, on Choose a ride and in the payment '
      'change of a ride', () async {
    final config = await repository(
      ['cash'],
      available: ['cash'],
    ).forZone('SE-STO');
    expect(await list(config), ['cash']);
    final change = await bookedRideMethods(
      current: 'cash',
      offer: (m) async => methodOfferIn(config, m),
      cards: () async => const [SavedCard.demo],
      walletReady: (_) async => true,
      platform: TargetPlatform.iOS,
      web: false,
    );
    expect(change.selectable, ['cash']);
    expect(methodOfferIn(config, 'card'), MethodOffer.off);
  });

  test('cards on in the zone but not ready at the server (coming soon): not '
      'offered', () async {
    final config = await repository(
      ['cash', 'card', 'apple_pay'],
      available: ['cash'],
    ).forZone('SE-STO');
    expect(await list(config), ['cash']);
  });

  test('a zone with Pay in car off: it is not offered', () async {
    final config = await repository(
      ['card'],
      available: ['card'],
    ).forZone('SE-STO');
    expect(await list(config), ['card:demo-visa-4242']);
  });

  for (final zone in ['SE-STO', 'ZZ-UNKNOWN', '']) {
    test(
      'the document of "$zone" cannot be read: no card, no Apple Pay',
      () async {
        final config = await repository(null).forZone(zone);
        expect(await list(config), ['cash']);
      },
    );
  }

  test('a served document that names no method the app knows: nothing it '
      'does not have', () async {
    final config = await repository([
      'klarna',
    ], available: []).forZone('SE-STO');
    expect(await list(config), isEmpty);
  });

  test('the document cannot be read and the zone has no Pay in car: Pay in '
      'car is not offered', () async {
    // What the zone has: ['card'] (the server would say so). The phone has
    // never read it and is offline: the stand-in answers.
    final config = await repository(null).forZone('SE-STO');
    expect(await list(config), isNot(contains('cash')));
  });

  test('offline with the document kept from yesterday: the kept list, not '
      'the stand-in', () async {
    final cache = MemoryRiderConfigCache();
    await repository(
      ['cash'],
      available: ['cash'],
      cache: cache,
    ).forZone('SE-STO');
    final config = await repository(null, cache: cache).forZone('SE-STO');
    expect(config.version, 7);
    expect(await list(config), ['cash']);
  });
}
