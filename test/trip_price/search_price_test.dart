// DEEP-RIDER-UPGRADE-OLD-PRICE, DEEP-RIDER-RAISE-LOST-ANSWER: while
// searching the price and the car class shown, saved and counted from are
// those of the newest trip, in whatever order answers and events come.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/data/ride_projection.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'trip_price_world.dart';

const _raise = Money(5000, 'SEK');

Map<String, Object?> _priority(String id, int version, {int off = 0}) =>
    serverTrip(
      id,
      version: version,
      fare: 33900,
      category: 'priority',
      off: off,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
  });

  Map<String, Object?>? upgradeThenRaise(http.BaseRequest request) {
    final id = request.url.pathSegments.reversed.elementAt(1);
    if (request.url.path.endsWith('/upgrade')) return _priority(id, 3);
    if (request.url.path.endsWith('/raise-price')) {
      return serverTrip(
        id,
        version: 4,
        fare: 38900,
        raised: 5000,
        category: 'priority',
      );
    }
    return null;
  }

  group('1 upgrade', () {
    for (final (name, before, line, pays) in [
      ('without a discount', 0, 0, 339.0),
      ('with its discount line', 5000, 5000, 289.0),
      ('that dropped the discount line', 5000, 0, 339.0),
    ]) {
      test('$name: the price to pay is the new one, saved too', () async {
        const id = 'up';
        final s = Search(
          id,
          (_) => _priority(id, 3, off: line),
          ride: booked(id).copyWith(moveraDiscountMinor: before),
        );
        await s.controller.confirmUpgrade('q');
        expect(s.controller.currentPrice, 339);
        expect(s.controller.payPrice, pays);
        final saved = (await s.saved())!;
        expect(saved.payPrice, pays);
        expect(saved.categoryId, 'priority');
        expect(saved.rideType, 'Priority');
        expect(saved.quoteId, 'qte_priority');
      });
    }

    test('then a raise, the driver, a reopen: 389 and Priority all along; '
        'the raise limit counts from the upgraded fare', () async {
      final s = Search('chain', upgradeThenRaise);
      await s.controller.confirmUpgrade('q');
      expect(s.controller.maxOfferPrice, 678);
      expect(await s.controller.confirmPriceIncreaseBy(_raise), isTrue);
      expect(s.controller.currentPrice, 389);
      // Booked at 339, raised by 50: the limit did not move with the raise.
      expect(s.controller.maxOfferPrice, 678);
      await s.event(
        serverTrip(
          'chain',
          version: 5,
          fare: 38900,
          raised: 5000,
          category: 'priority',
          status: 'accepted',
        ),
        RideStatus.driverAssigned,
      );
      final saved = (await s.saved())!;
      expect(saved.status, RideStatus.driverAssigned);
      expect(saved.price, 389);
      expect(saved.rideType, 'Priority');
      expect(saved.bookedFareMinor, 33900);
    });

    test('the answer is lost, the event says it', () async {
      final s = Search('lost', (_) => null);
      expect(await s.controller.confirmUpgrade('q'), isA<UpgradeFailed>());
      expect(s.controller.currentPrice, 259);
      await s.event(_priority('lost', 3));
      expect(s.controller.currentPrice, 339);
      expect((await s.saved())!.categoryId, 'priority');
    });

    test('the event comes before the answer', () async {
      final answer = Completer<Map<String, Object?>>();
      final s = Search('early', (_) => answer.future);
      final sent = s.controller.confirmUpgrade('q');
      await s.event(_priority('early', 3));
      expect(s.controller.currentPrice, 339);
      answer.complete(_priority('early', 3));
      await sent;
      expect(s.controller.currentPrice, 339);
      expect((await s.saved())!.price, 339);
    });

    test('an older event last changes nothing', () async {
      final s = Search('old', upgradeThenRaise);
      await s.controller.confirmUpgrade('q');
      await s.event(serverTrip('old', version: 2));
      expect(s.controller.currentPrice, 339);
      expect((await s.saved())!.categoryId, 'priority');
    });

    test('"Try again" asks for the class the ride had', () async {
      final s = Search('again', upgradeThenRaise);
      s.session.bookedCategoryId = 'economy';
      await s.controller.confirmUpgrade('q');
      expect(s.controller.ownershipSnapshot!.categoryId, 'priority');
      expect(s.session.bookedCategoryId, 'priority');
      expect(s.session.bookedQuoteId, 'qte_priority');
    });
  });

  group('2 raise', () {
    Map<String, Object?> raised(String id, int version, [int by = 5000]) =>
        serverTrip(id, version: version, fare: 25900 + by, raised: by);

    test('one answer lost: the repeat says 309', () async {
      var n = 0;
      final s = Search('once', (_) => n++ == 0 ? null : raised('once', 3));
      expect(await s.controller.confirmPriceIncreaseBy(_raise), isTrue);
      expect(s.controller.currentPrice, 309);
    });

    test(
      'both lost, then a read of the trip: 309 and "Updated offer"',
      () async {
        final s = Search(
          'twice',
          (r) => r.method == 'GET' ? raised('twice', 3) : null,
        );
        expect(await s.controller.confirmPriceIncreaseBy(_raise), isFalse);
        expect(s.controller.editFeedback, isNotEmpty);
        await s.controller.checkServerSearchState();
        expect(s.controller.currentPrice, 309);
        expect(s.controller.editFeedback, 'Updated offer: 309,00 kr');
        // An event of an older version after it changes nothing.
        await s.event(serverTrip('twice', version: 2));
        expect(s.controller.currentPrice, 309);
        expect((await s.saved())!.price, 309);
      },
    );

    test('both lost, the event came while it was asked: it says 309', () async {
      late Search s;
      var n = 0;
      s = Search('during', (_) async {
        if (n++ == 1) await s.event(raised('during', 3));
        return null;
      });
      expect(await s.controller.confirmPriceIncreaseBy(_raise), isTrue);
      expect(s.controller.currentPrice, 309);
      expect(s.controller.editFeedback, 'Updated offer: 309,00 kr');
    });

    test('both lost, then staff changed the fare as well: the false words go '
        'away, no raise is claimed', () async {
      final s = Search('more', (_) => null);
      await s.controller.confirmPriceIncreaseBy(_raise);
      await s.event(raised('more', 4, 9000));
      expect(s.controller.currentPrice, 349);
      expect(s.controller.editFeedback, isNull);
      expect(s.controller.offerConfirmation, isNull);
    });

    test('"Updated offer: 309" goes away when the price is another', () async {
      final s = Search('next', (_) => raised('next', 3));
      expect(await s.controller.confirmPriceIncreaseBy(_raise), isTrue);
      await s.event(raised('next', 3));
      expect(s.controller.offerConfirmation, 'Updated offer: 309,00 kr');
      await s.event(serverTrip('next', version: 4, fare: 33900));
      expect(s.controller.currentPrice, 339);
      expect(s.controller.offerConfirmation, isNull);
    });

    test(
      'a trip with the old price leaves the words: it was not made',
      () async {
        final s = Search('not', (_) => null);
        await s.controller.confirmPriceIncreaseBy(_raise);
        final words = s.controller.editFeedback;
        await s.event(serverTrip('not', version: 3));
        expect(s.controller.editFeedback, words);
        expect(s.controller.currentPrice, 259);
      },
    );

    test('an older answer last never lowers a newer price', () async {
      final answer = Completer<Map<String, Object?>>();
      final s = Search('late', (_) => answer.future);
      final sent = s.controller.confirmPriceIncreaseBy(_raise);
      await settle();
      await s.event(raised('late', 5, 10000));
      answer.complete(raised('late', 3));
      expect(await sent, isTrue);
      expect(s.controller.currentPrice, 359);
      expect((await s.saved())!.price, 359);
    });

    test('the app is opened again: the saved 259 becomes 309 with the same '
        'version', () async {
      final s = Search(
        'open',
        (_) => null,
        ride: booked('open').copyWith(version: 3),
      );
      s.session.authoritativeVersion = 3;
      await s.event(raised('open', 3));
      expect(s.controller.currentPrice, 309);
      expect((await s.saved())!.price, 309);
    });
  });

  test('a pickup moved while the price rose keeps the new price', () async {
    late Search s;
    s = Search('move', (_) async {
      await s.event(_priority('move', 3));
      return {'tripId': 'move', 'version': 4};
    });
    expect(
      await s.controller.updatePickup(
        address: 'Hötorget',
        latitude: 59.3345,
        longitude: 18.0632,
      ),
      isTrue,
    );
    expect(s.controller.currentPrice, 339);
    expect((await s.saved())!.pickupAddress, 'Hötorget');
    expect((await s.saved())!.price, 339);
  });

  test('6 staff changed the fare while searching: shown and saved', () async {
    final s = Search('staff', (_) => null);
    await s.event(serverTrip('staff', version: 3, fare: 21900));
    expect(s.controller.currentPrice, 219);
    expect((await s.saved())!.price, 219);
  });

  test('7 a promotion on the trip comes and goes: the price to pay follows, '
      'saved too', () async {
    final s = Search('promo', (_) => null);
    await s.event(serverTrip('promo', version: 3, off: 5000));
    expect(s.controller.payPrice, 209);
    expect((await s.saved())!.payPrice, 209);
    await s.event(serverTrip('promo', version: 4));
    expect(s.controller.payPrice, 259);
    expect((await s.saved())!.payPrice, 259);
  });

  test('10 a saved ride from the server holds its wallet part', () {
    final ride = RideProjection.toSnapshot(
      serverTrip('e', version: 3, wallet: 4000),
    )!;
    expect(ride.walletAmountMinor, 4000);
  });

  test('a terminal event brings no price', () async {
    final s = Search('end', (_) => null);
    s.feed.c.add(
      eventOf(serverTrip('end', version: 3, fare: 0), RideStatus.noDriverFound),
    );
    await settle();
    expect(s.controller.currentPrice, 259);
  });
}
