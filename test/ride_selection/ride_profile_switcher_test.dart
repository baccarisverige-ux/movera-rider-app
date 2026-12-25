import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/booking/application/ride_profile_wire.dart';
import 'package:movera_rider/features/ride_selection/application/ride_profile_switcher.dart';
import 'package:movera_rider/features/wallet/application/ride_profile_choice.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Owner 2026-12-25, the Business / Personal button on Choose a ride: the
/// profile and the method change together, the last touch counts, an order
/// carries exactly what is shown.
void main() {
  late Map<bool, Completer<String?>> defaults;
  late List<bool> saved;
  late String method;
  late bool sending;
  late List<(bool, String)> shown;
  late RideProfileSwitcher switcher;

  void create({Set<String> offered = const {'cash', 'apple', 'card:1'}}) {
    defaults = {true: Completer(), false: Completer()};
    saved = [];
    method = 'cash';
    sending = false;
    shown = [];
    switcher = RideProfileSwitcher(
      loadBusiness: () async => false,
      saveBusiness: (business) async => saved.add(business),
      methodOf: (business) => defaults[business]!.future,
      useMethod: (brand) {
        if (offered.contains(brand)) method = brand!;
      },
      maySwitch: () => !sending,
    );
    switcher.addListener(() => shown.add((switcher.business, method)));
    addTearDown(switcher.dispose);
  }

  test('the method is known: both change in one moment', () async {
    create();
    await switcher.read();
    defaults[true]!.complete('card:1');
    await pumpEventQueue();
    unawaited(switcher.touch());
    // At once, without waiting for anything.
    expect(shown, [(true, 'card:1')]);
    expect(saved, [true]);
  });

  test('not known yet: nothing changes until both can', () async {
    create();
    await switcher.read();
    unawaited(switcher.touch());
    expect(switcher.waiting, isTrue);
    expect((switcher.business, method), (false, 'cash'));
    expect(saved, isEmpty);
    defaults[true]!.complete('card:1');
    await pumpEventQueue();
    expect(switcher.waiting, isFalse);
    expect(shown.last, (true, 'card:1'));
    expect(shown, isNot(contains((true, 'cash'))));
    expect(shown, isNot(contains((false, 'card:1'))));
  });

  test('quick touches: the last one counts', () async {
    create();
    await switcher.read();
    defaults[true]!.complete('card:1');
    defaults[false]!.complete('cash');
    await pumpEventQueue();
    for (var i = 0; i < 5; i++) {
      unawaited(switcher.touch());
    }
    await pumpEventQueue();
    expect((switcher.business, method), (true, 'card:1'));
    unawaited(switcher.touch());
    await pumpEventQueue();
    expect((switcher.business, method), (false, 'cash'));
    expect(saved.last, isFalse);
  });

  test('a second touch while it waits takes the first one back', () async {
    create();
    await switcher.read();
    unawaited(switcher.touch());
    unawaited(switcher.touch());
    defaults[true]!.complete('card:1');
    await pumpEventQueue();
    expect((switcher.business, method), (false, 'cash'));
    expect(saved, isEmpty);
  });

  test('an order drops a switch that waits', () async {
    create();
    await switcher.read();
    unawaited(switcher.touch());
    sending = true;
    switcher.cancelWaiting();
    defaults[true]!.complete('card:1');
    await pumpEventQueue();
    expect((switcher.business, method), (false, 'cash'));
    expect(saved, isEmpty);
    expect(switcher.waiting, isFalse);
  });

  test('while an order is sent the button does nothing', () async {
    create();
    await switcher.read();
    defaults[true]!.complete('card:1');
    await pumpEventQueue();
    sending = true;
    await switcher.touch();
    expect((switcher.business, method), (false, 'cash'));
    expect(saved, isEmpty);
  });

  test('a method the ride does not offer: the ride keeps its own', () async {
    create(offered: {'cash'});
    await switcher.read();
    defaults[true]!.complete('card:1');
    await pumpEventQueue();
    await switcher.touch();
    expect((switcher.business, method), (true, 'cash'));
  });

  test(
    'the method cannot be read: the profile changes, not the method',
    () async {
      create();
      await switcher.read();
      unawaited(switcher.touch());
      defaults[true]!.completeError(StateError('offline'));
      await pumpEventQueue();
      expect((switcher.business, method), (true, 'cash'));
    },
  );

  test("there and back: each time the profile's own default", () async {
    create();
    await switcher.read();
    defaults[true]!.complete('card:1');
    defaults[false]!.complete('cash');
    await pumpEventQueue();
    // Another method was picked for this ride only.
    method = 'apple';
    await switcher.touch();
    expect((switcher.business, method), (true, 'card:1'));
    await pumpEventQueue();
    await switcher.touch();
    expect((switcher.business, method), (false, 'cash'));
  });

  test('back at once, the first default not read yet: it waits', () async {
    create();
    await switcher.read();
    defaults[true]!.complete('card:1');
    await pumpEventQueue();
    await switcher.touch();
    unawaited(switcher.touch());
    expect(switcher.waiting, isTrue);
    expect((switcher.business, method), (true, 'card:1'));
    defaults[false]!.complete('cash');
    await pumpEventQueue();
    expect((switcher.business, method), (false, 'cash'));
  });

  group('the order carries the profile shown', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      RideProfileChoice.forget();
    });
    tearDown(RideProfileChoice.forget);

    test('also when the choice is still being written', () async {
      unawaited(RideProfileChoice.save(true));
      expect(await RideProfileWire.now(), 'business');
      unawaited(RideProfileChoice.save(false));
      expect(await RideProfileWire.now(), isNull);
      await pumpEventQueue();
      expect(RideProfileChoice.writing, isNull);
      expect(await RideProfileWire.now(), isNull);
    });

    test('quick choices: the last one is kept on the phone', () async {
      for (final business in [true, false, true]) {
        unawaited(RideProfileChoice.save(business));
      }
      await pumpEventQueue();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(RideProfileChoice.key), isTrue);
    });
  });
}
