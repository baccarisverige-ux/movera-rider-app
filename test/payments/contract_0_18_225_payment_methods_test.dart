import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/config/zone_settings.dart';
import 'package:movera_rider/core/contracts/trip_transitions.dart';
import 'package:movera_rider/features/payments/application/card_entry_policy.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';

/// Contract 0.18.225 (movera-contracts dbc3bd5): the app claims the copy's
/// version, and `zonePaymentMethods` / `configDefaults` list google_pay again
/// (0.18.223 cardPayments.googlePay, Android only). The server's
/// `paymentOptions` still decides what a rider sees: a zone with card off
/// shows pay in car only, exactly as before; card, Apple Pay and Google Pay
/// show only when the server lists them.
void main() {
  final contract =
      jsonDecode(File('contracts/contract.json').readAsStringSync())
          as Map<String, dynamic>;

  setUp(() => CardEntryPolicy.debugOverride = true);
  tearDown(() {
    CardEntryPolicy.debugOverride = null;
    debugDefaultTargetPlatformOverride = null;
  });

  group('contract 0.18.225', () {
    test('the app claims the copy\'s version (X-Contract-Version)', () {
      expect(contract['version'], '0.18.225');
      expect(TripStateMachine.contractVersion, '0.18.225');
      expect(ApiClient.contractVersion, contract['version']);
    });

    test('zone methods equal the contract, google_pay included', () {
      expect(
        ZoneDefaults.paymentMethods,
        (contract['zonePaymentMethods'] as Map)['values'],
      );
      expect(ZoneDefaults.paymentMethods, contains('google_pay'));
      expect(
        readZonePaymentMethods(['cash', 'card', 'apple_pay', 'google_pay']),
        ['cash', 'card', 'apple_pay', 'google_pay'],
      );
    });
  });

  List<String> rideBrands(
    TargetPlatform platform,
    Map<String, String>? options, {
    List<String>? zone,
  }) {
    debugDefaultTargetPlatformOverride = platform;
    final selection = RideSelectionController()
      ..setZonePaymentMethods(zone ?? ZoneDefaults.paymentMethods)
      ..setPaymentOptions(options);
    return selection.payments().map((p) => p.brand).toList();
  }

  group('(1) card off in the zone: pay in car only, as today', () {
    const cashOnly = {'cash': 'available'};
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      test('Select Ride on ${platform.name}', () {
        expect(rideBrands(platform, cashOnly), ['cash']);
        expect(rideBrands(platform, cashOnly, zone: const ['cash']), ['cash']);
      });
    }

    test('Payments tab: only pay in car is listed', () {
      for (final method in ZoneDefaults.paymentMethods) {
        expect(
          walletMethodState(method, ZoneDefaults.paymentMethods, cashOnly),
          method == 'cash'
              ? WalletMethodState.available
              : WalletMethodState.hidden,
          reason: method,
        );
      }
    });
  });

  group('(2) card, Apple Pay, Google Pay only when the server lists them', () {
    const all = {
      'cash': 'available',
      'card': 'available',
      'apple_pay': 'available',
      'google_pay': 'available',
    };

    test('listed: card everywhere, Apple Pay on iPhone only', () {
      final ios = rideBrands(TargetPlatform.iOS, all);
      expect(ios, containsAll(<String>['cash', 'cards', 'apple']));
      final android = rideBrands(TargetPlatform.android, all);
      expect(android, containsAll(<String>['cash', 'cards']));
      expect(android, isNot(contains('apple')));
    });

    test('Google Pay is never offered on iPhone; the app has no Google Pay '
        'ride method yet, so nothing named Google Pay shows anywhere', () {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
        expect(rideBrands(platform, all), isNot(contains('google')));
      }
    });

    test('not listed: hidden, whatever the zone list says', () {
      const cardOnly = {'cash': 'available', 'card': 'available'};
      final ios = rideBrands(TargetPlatform.iOS, cardOnly);
      expect(ios, containsAll(<String>['cash', 'cards']));
      expect(ios, isNot(contains('apple')));
      expect(ios, isNot(contains('google')));
      for (final method in ['apple_pay', 'google_pay']) {
        expect(
          walletMethodState(method, ZoneDefaults.paymentMethods, cardOnly),
          WalletMethodState.hidden,
          reason: method,
        );
      }
      expect(
        walletMethodState('google_pay', ZoneDefaults.paymentMethods, all),
        WalletMethodState.available,
      );
    });
  });
}
