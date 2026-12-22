// Contract v0.18.229 P2 step K5a (contract.json#appPaymentMethods; Fable K5
// ruling 2026-12-17: split, K5a builds the data and the labels only). The
// rider app reads Klarna, Revolut Pay and Link from its zone config into
// fields of their own (never into the lists today's screens read), knows
// which are served and when Klarna is hidden for Business, and names them on
// a ride (the server sends paymentMethod "card" + appPaymentMethod) and on a
// receipt (the real id). Nothing on screen changes.
// 2026-12-22 (Fable 1): the app claims 0.18.245, so a server could list them;
// the app's own lock (kAppMethodsOpen) keeps them out until K5b. The groups
// below open the lock to prove what K5b will use; group (e) proves the lock.
//
// Fails before (c74d8e0): no app_payment_methods.dart, no
// RiderAppConfig.appPaymentMethods, Klarna read as "klarna", the card trip
// label is "card".
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/payments/application/payment_screen_controller.dart';
import 'package:movera_rider/features/payments/application/profile_payment_default_controller.dart';
import 'package:movera_rider/features/payments/application/zone_method_offer.dart';
import 'package:movera_rider/features/payments/domain/app_payment_methods.dart';
import 'package:movera_rider/features/payments/presentation/payment_labels.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';

import 'payment_screen_fakes.dart';

Map<String, Object?> _doc({
  List<String> methods = const ['cash', 'card', 'apple_pay', 'google_pay'],
  List<Map<String, Object?>>? options,
}) => {
  'version': 2,
  'publishedAt': '2026-12-17T00:00:00Z',
  'zoneId': 'Z001',
  'currency': 'SEK',
  'timeZone': 'Europe/Stockholm',
  'paymentMethods': methods,
  'paymentOptions': ?options,
};

const _today = [
  {'method': 'cash', 'status': 'available'},
  {'method': 'card', 'status': 'available'},
  {'method': 'apple_pay', 'status': 'available'},
  {'method': 'google_pay', 'status': 'available'},
];

/// A zone that serves Klarna and Link (and Revolut Pay with its 5 days).
final _served = RiderAppConfig.fromJson(
  _doc(
    methods: const [
      'cash',
      'card',
      'apple_pay',
      'google_pay',
      'klarna',
      'revolut_pay',
      'link',
    ],
    options: [
      ..._today,
      {'method': 'klarna', 'status': 'available'},
      {'method': 'revolut_pay', 'status': 'available', 'maxAheadDays': 5},
      {'method': 'link', 'status': 'available'},
    ],
  ),
)!;

Map<String, Object?> _ride(Map<String, Object?> extra) => {
  'tripId': 'trp_1',
  'status': 'driver_to_pickup',
  'pickup': {'lat': 59.33, 'lng': 18.06, 'address': 'Sergels torg'},
  'dropoff': {'lat': 59.31, 'lng': 18.07, 'address': 'Medborgarplatsen'},
  'fare': {'amountMinor': 21000, 'currency': 'SEK'},
  'categoryId': 'economy',
  'createdAt': '2026-12-17T08:00:00Z',
  'updatedAt': '2026-12-17T08:00:00Z',
  ...extra,
};

void main() {
  setUp(() => debugAppMethodsOpen = true);
  tearDown(() => debugAppMethodsOpen = null);

  group('(a) the data source', () {
    test('the three, their names, isAppMethod', () {
      expect(kAppMethods, ['klarna', 'revolut_pay', 'link']);
      expect(kAppMethods.map(appMethodName), ['Klarna', 'Revolut Pay', 'Link']);
      expect(appMethodName('card'), isNull);
      expect(isAppMethod('revolut_pay'), isTrue);
      expect(isAppMethod('cash'), isFalse);
      expect(isAppMethod(null), isFalse);
    });

    test('all OFF: no config, an older server (no paymentOptions), not '
        'available → none', () {
      expect(appMethodsServed(null, business: false), isEmpty);
      final older = RiderAppConfig.fromJson(
        _doc(methods: const ['cash', 'klarna']),
      );
      expect(appMethodsServed(older, business: false), isEmpty);
      final soon = RiderAppConfig.fromJson(
        _doc(
          methods: const ['cash', 'klarna'],
          options: [
            {'method': 'cash', 'status': 'available'},
            {'method': 'klarna', 'status': 'coming_soon'},
          ],
        ),
      );
      expect(appMethodsServed(soon, business: false), isEmpty);
      // Available but not in the zone's served list: not served.
      final unlisted = RiderAppConfig.fromJson(
        _doc(
          options: [
            ..._today,
            {'method': 'link', 'status': 'available'},
          ],
        ),
      );
      expect(appMethodsServed(unlisted, business: false), isEmpty);
    });

    test('served: in contract order with names and maxAheadDays; Klarna is '
        'never offered for Business', () {
      final personal = appMethodsServed(_served, business: false);
      expect(
        [for (final m in personal) m.id],
        ['klarna', 'revolut_pay', 'link'],
      );
      expect(
        [for (final m in personal) m.name],
        ['Klarna', 'Revolut Pay', 'Link'],
      );
      expect([for (final m in personal) m.maxAheadDays], [null, 5, null]);
      final business = appMethodsServed(_served, business: true);
      expect([for (final m in business) m.id], ['revolut_pay', 'link']);
    });
  });

  group('(b) the zone config', () {
    test('the three are read into fields of their own; an unknown id is still '
        'dropped', () {
      expect(_served.appPaymentMethods, ['klarna', 'revolut_pay', 'link']);
      expect(_served.appPaymentOptions, {
        'klarna': 'available',
        'revolut_pay': 'available',
        'link': 'available',
      });
      expect(_served.paymentMaxAheadDays, {'revolut_pay': 5});
      final odd = RiderAppConfig.fromJson(
        _doc(
          methods: const ['cash', 'swish', 'klarna'],
          options: [
            {'method': 'cash', 'status': 'available'},
            {'method': 'swish', 'status': 'available'},
            {'method': 'klarna', 'status': 'available', 'maxAheadDays': 0},
          ],
        ),
      )!;
      expect(odd.appPaymentMethods, ['klarna']);
      expect(odd.appPaymentOptions, {'klarna': 'available'});
      expect(odd.paymentMaxAheadDays, isEmpty, reason: 'maxAheadDays 1-365');
      expect(odd.paymentMethods, ['cash']);
    });

    test('nothing on today\'s screens changes: the lists they read and every '
        'D-2 offer are the same with or without the three', () {
      final without = RiderAppConfig.fromJson(_doc(options: _today))!;
      expect(_served.paymentMethods, without.paymentMethods);
      expect(_served.paymentOptions, without.paymentOptions);
      expect(_served.paymentMethods, ZoneDefaults.paymentMethods);
      for (final m in ['cash', 'card', 'apple_pay', 'google_pay', 'klarna']) {
        expect(methodOfferIn(_served, m), methodOfferIn(without, m), reason: m);
        expect(_served.paymentStatus(m), without.paymentStatus(m), reason: m);
      }
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      test('the W&P Payment rows (D-2) are the same with or without the three '
          '(${platform.name})', () async {
        Map<String, String> offerOf(RiderAppConfig config) => {
          for (final m in ['cash', 'card', 'apple_pay', 'google_pay'])
            m: switch (methodOfferIn(config, m)) {
              MethodOffer.available => 'available',
              MethodOffer.comingSoon => 'coming_soon',
              _ => 'off',
            },
        };
        Future<List<String>> rows(RiderAppConfig config) async {
          final h = Harness(platform: platform, offer: offerOf(config));
          await h.controller.load();
          return [for (final PaymentRow r in h.controller.rows) r.value.brand];
        }

        final without = RiderAppConfig.fromJson(_doc(options: _today))!;
        expect(await rows(_served), await rows(without));
      });
    }
  });

  group('(d) labels: a ride and a receipt name the method', () {
    test('the three ids read as their names; everything else as before', () {
      expect(paymentLabelFor('klarna'), 'Klarna');
      expect(paymentLabelFor('revolut_pay'), 'Revolut Pay');
      expect(paymentLabelFor('link'), 'Link');
      expect(paymentLabelFor('Visa •••• 4242'), 'Visa •••• 4242');
    });

    test(
      'a trip with paymentMethod "card" + appPaymentMethod klarna is a '
      'Klarna ride; card alone stays as today; an unknown app id is ignored',
      () {
        final klarna = RideProjection.toSnapshot(
          _ride({'paymentMethod': 'card', 'appPaymentMethod': 'klarna'}),
        );
        expect(klarna?.paymentMethodId, 'klarna');
        expect(paymentLabelFor(klarna!.paymentMethodId!), 'Klarna');
        final card = RideProjection.toSnapshot(
          _ride({'paymentMethod': 'card'}),
        );
        expect(card?.paymentMethodId, 'card');
        final odd = RideProjection.toSnapshot(
          _ride({'paymentMethod': 'card', 'appPaymentMethod': 'swish'}),
        );
        expect(odd?.paymentMethodId, 'card');
        // A saved card's own id still wins, as today.
        final saved = RideProjection.toSnapshot(
          _ride({'paymentMethod': 'card', 'paymentMethodId': 'pm_1'}),
        );
        // W2 fix list M1: the app brand, never a bare pm_ id.
        expect(saved?.paymentMethodId, 'card:pm_1');
      },
    );
  });

  group('(e) the lock until K5b', () {
    RiderAppConfig serving() => RiderAppConfig.fromJson(
      _doc(
        methods: const ['cash', 'card', 'klarna', 'revolut_pay', 'link'],
        options: [
          {'method': 'cash', 'status': 'available'},
          {'method': 'card', 'status': 'available', 'maxAheadDays': 7},
          {'method': 'klarna', 'status': 'available'},
          {'method': 'revolut_pay', 'status': 'available', 'maxAheadDays': 5},
          {'method': 'link', 'status': 'available'},
        ],
      ),
    )!;

    setUp(() => debugAppMethodsOpen = null);

    test('it is closed in this app', () {
      expect(kAppMethodsOpen, isFalse);
      expect(appMethodsOpen, isFalse);
    });

    test('a server that serves all three: the config holds none of them, and '
        'the other methods are untouched', () {
      final config = serving();
      expect(config.appPaymentMethods, isEmpty);
      expect(config.appPaymentOptions, isEmpty);
      expect(config.paymentMaxAheadDays, {'card': 7});
      expect(config.paymentMethods, ['cash', 'card']);
      expect(config.paymentOptions, {'cash': 'available', 'card': 'available'});
    });

    test('none is offered, for a private or a Business ride, also from a '
        'config that was read while the lock was open', () {
      debugAppMethodsOpen = true;
      final read = serving();
      expect(appMethodsServed(read, business: false), hasLength(3));
      debugAppMethodsOpen = null;
      for (final config in [read, serving()]) {
        expect(appMethodsServed(config, business: false), isEmpty);
        expect(appMethodsServed(config, business: true), isEmpty);
        for (final id in kAppMethods) {
          expect(
            methodOfferIn(config, id),
            methodOfferIn(RiderAppConfig.fromJson(_doc(options: _today)), id),
            reason: id,
          );
          expect(config.paymentStatus(id), isNull, reason: id);
        }
      }
    });

    test('no row on the payment screen and no default of the three', () async {
      final config = serving();
      final h = Harness(
        platform: TargetPlatform.iOS,
        offer: {
          for (final m in [...ZoneDefaults.paymentMethods, ...kAppMethods])
            if (config.paymentStatus(m) case final status?) m: status,
        },
      );
      await h.controller.load();
      final brands = [
        for (final PaymentRow r in h.controller.rows) r.value.brand,
      ];
      for (final id in kAppMethods) {
        expect(brands, isNot(contains(id)));
        expect(brands, isNot(contains(appMethodName(id))));
      }
    });
  });
}
