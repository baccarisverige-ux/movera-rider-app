// The driver sheet from accept until pickup (owner 2026-12-25, Rules repo,
// SPEC-DRIVER-HERE.md): how it moves, the message that pushes call and chat
// out, waiting without money, and that nothing of the old page is lost.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/active_ride/presentation/rider_in_trip_panel.dart';
import 'package:movera_rider/core/contracts/matched_driver.dart';
import 'package:movera_rider/core/realtime/realtime_gate.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/core/realtime/trip_calls_on.dart';
import 'package:movera_rider/features/active_ride/application/trip_pin.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_contact.dart';
import 'package:movera_rider/features/active_ride/presentation/driver_here_parts.dart';
import 'package:movera_rider/features/active_ride/presentation/waiting_fee_counter.dart';
import 'package:movera_rider/core/config/driver_profile_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/messages/application/messages_controller.dart';
import 'package:movera_rider/shared/widgets/deferred_screen.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/driver_arriving/presentation/driver_profile_page.dart';
import 'package:movera_rider/features/safety/presentation/ride_safety_kit.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'here_stand.dart';

void main() {
  HereStand.prepare();

  Finder key(String name) => find.byKey(ValueKey(name));
  final safety = key('trip-safety-button');

  group('three stops', () {
    testWidgets('closed 326, open 474, pulled up to 8 under what a touch '
        'reaches of the Safety Kit button, which is free at every stop', (
      t,
    ) async {
      final s = HereStand(t);
      await s.open();
      expect(s.height, closeTo(326, 2));
      expect(s.dark, 0);
      expect(safety.hitTestable(), findsOneWidget);
      // Head, trip card and the driver with the plate.
      final plate = t.getRect(find.byType(HerePlate));
      expect(plate.bottom, lessThan(874));
      expect(t.getRect(key('driver-on-way-card')).bottom, lessThan(874));
      expect(t.getRect(find.byType(HereContact)).top, greaterThan(840));

      await s.drag(-120);
      expect(s.height, closeTo(474, 2));
      expect(s.dark, closeTo(1, .01));
      expect(safety.hitTestable(), findsOneWidget);
      expect(key('waiting-call').hitTestable(), findsOneWidget);
      expect(key('waiting-chat').hitTestable(), findsOneWidget);

      await s.drag(-260);
      expect(s.top, closeTo(t.getRect(safety).bottom + 8, 1.5));
      expect(safety.hitTestable(), findsOneWidget);
      await s.close();
    });

    testWidgets('one touch on the darkened Safety Kit button opens the kit; '
        'the sheet stays open', (t) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      for (final up in [false, true]) {
        if (up) await s.drag(-500, speed: 1500);
        final at = s.top;
        expect(s.dark, closeTo(1, .01));
        await t.tap(safety);
        await s.frames();
        expect(find.byType(RideSafetyKitSheet), findsOneWidget);
        expect(key('safety-sos'), findsOneWidget);
        Navigator.of(t.element(find.byType(RideSafetyKitSheet))).pop();
        await s.frames();
        expect(s.top, closeTo(at, .5));
      }
      await s.close();
    });

    testWidgets('320 wide: the closed sheet shows the whole plate in every '
        'language', (t) async {
      for (final language in ['en', 'sv', 'fr']) {
        final s = HereStand(t);
        await s.open(phone: hereSmall, language: language);
        expect(
          t.getRect(find.byType(HerePlate)).bottom,
          lessThan(568),
          reason: language,
        );
        expect(t.getRect(key('driver-on-way-card')).bottom, lessThan(568));
        expect(s.top, greaterThan(t.getRect(safety).bottom + 30));
        expect(s.dark, 0);
        await s.close();
      }
    });

    testWidgets('it follows the finger, the map goes dark with it, and a '
        'light vibration says that it opened', (t) async {
      final felt = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final s = HereStand(t);
      await s.open();
      felt.clear();
      final from = s.top;
      final finger = await t.startGesture(Offset(100, from + 40));
      await finger.moveBy(const Offset(0, -20));
      await t.pump();
      final start = s.top;
      await finger.moveBy(const Offset(0, -30));
      await t.pump();
      expect(start - s.top, closeTo(30, .5));
      await finger.moveBy(const Offset(0, -50));
      await t.pump();
      expect(s.dark, inExclusiveRange(.2, .9));
      expect(felt, isEmpty);
      await finger.up();
      await s.frames(20);
      expect(s.height, closeTo(474, 2));
      expect(felt, ['HapticFeedbackType.lightImpact']);
      await s.close();
    });

    testWidgets('dragging draws the sheet only, never the whole page again; '
        'the map makes room for the closed sheet at every stop', (t) async {
      final s = HereStand(t);
      await s.open();
      final map = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_WaitingRideMap',
      );
      double room() => (t.widget(map) as dynamic).cameraBottomPadding as double;
      final before = room();
      final drawn = <String>[];
      debugOnRebuildDirtyWidget = (e, _) =>
          drawn.add(e.widget.runtimeType.toString());
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      final finger = await t.startGesture(Offset(100, s.top + 40));
      for (var i = 0; i < 15; i++) {
        await finger.moveBy(const Offset(0, -20));
        await t.pump(const Duration(milliseconds: 16));
        expect(room(), before);
      }
      expect(drawn, isNot(contains('WaitingForDriver')));
      debugOnRebuildDirtyWidget = null;
      await finger.up();
      await s.frames(20);
      expect(room(), before);
      await s.close();
    });

    testWidgets('a touch on the dark map closes it; the light map is not '
        'covered', (t) async {
      final s = HereStand(t);
      await s.open();
      expect(key('here-dark-map'), findsNothing);
      await s.drag(-120);
      await t.tapAt(const Offset(120, 220));
      await s.frames();
      expect(s.height, closeTo(326, 2));
      expect(s.dark, 0);
      expect(key('here-dark-map'), findsNothing);
      await s.close();
    });

    testWidgets('a touch on the head opens and closes it; back only closes '
        'it', (t) async {
      final s = HereStand(t);
      await s.open();
      await t.tap(key('here-head'));
      await s.frames();
      expect(s.height, closeTo(474, 2));
      await t.binding.handlePopRoute();
      await s.frames();
      expect(s.height, closeTo(326, 2));
      await t.binding.handlePopRoute();
      await s.frames();
      expect(s.height, closeTo(326, 2));
      expect(s.sheet, findsOneWidget);
      await s.close();
    });

    testWidgets('the head stays, the cards slide under it, and a closed '
        'sheet starts at the first card again', (t) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      await s.drag(-500, speed: 1500);
      final head = t.getRect(key('here-head'));
      final card = t.getTopLeft(find.byType(HereTripCard)).dy;
      await t.drag(key('here-list'), const Offset(0, -300));
      await s.frames();
      expect(t.getRect(key('here-head')), head);
      expect(t.getTopLeft(find.byType(HereTripCard)).dy, lessThan(card - 200));
      await t.tapAt(const Offset(200, 90));
      await s.frames();
      expect(s.height, closeTo(326, 2));
      expect(
        t.getTopLeft(find.byType(HereTripCard)).dy,
        closeTo(s.top + 114, 1),
      );
      await s.close();
    });
  });

  group('opens by itself', () {
    testWidgets('once, when the driver is here, under the pop-up', (t) async {
      final s = HereStand(t);
      await s.open();
      expect(s.height, closeTo(326, 2));
      await s.arrive(payload: hereWaiting(), closePopup: false);
      expect(s.popup, findsOneWidget);
      expect(s.height, closeTo(474, 2));
      await s.closePopup();
      expect(s.height, closeTo(474, 2));
      expect(s.popup, findsNothing);
      await s.close();
    });

    testWidgets('never again once he closed it', (t) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      await t.tapAt(const Offset(120, 220));
      await s.frames();
      for (var i = 0; i < 4; i++) {
        s.feed.add(RideStatus.driverWaiting, payload: hereWaiting());
        await s.frames();
        expect(s.height, closeTo(326, 2));
        expect(s.popup, findsNothing);
      }
      // Another driver comes: told, but the sheet stays as he left it.
      s.feed.add(
        RideStatus.driverArriving,
        driver: _other,
        kind: RealtimeKind.driverCancelled,
      );
      await s.frames();
      s.feed.add(
        RideStatus.driverWaiting,
        driver: _other,
        payload: hereWaiting(),
      );
      await s.frames();
      expect(s.popup, findsOneWidget);
      // Closed; this driver has no stars yet, so the card is lower.
      expect(s.height, closeTo(318, 2));
      await s.closePopup();
      await s.close();
    });

    testWidgets('"I\'m on the way" is sent from the pop-up as before', (
      t,
    ) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting(), closePopup: false);
      expect(find.text('4821'), findsNWidgets(2));
      await t.tap(key('driver-arrived-on-way'));
      await s.frames();
      expect(s.feed.signals, [RideRealtimeSignal.riderOnTheWay]);
      expect(s.popup, findsNothing);
      await s.close();
    });
  });

  group('a message', () {
    double left(WidgetTester t, String name) => t.getTopLeft(key(name)).dx;

    testWidgets('comes from the right and pushes call and chat out; the '
        'close button lets them push it back', (t) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      final call = left(t, 'waiting-call');
      s.message('Where exactly are you?');
      await t.pump();
      await t.pump(const Duration(milliseconds: 210));
      expect(left(t, 'waiting-call'), lessThan(call - 100));
      expect(left(t, 'driver-msg-card'), greaterThan(100));
      await s.frames();
      expect(key('waiting-call'), findsNothing);
      expect(key('waiting-chat'), findsNothing);
      expect(left(t, 'driver-msg-card'), 16);
      // The sheet made room for it.
      expect(s.height, closeTo(506, 3));
      expect(find.text('Example · now'), findsOneWidget);
      expect(find.text('Where exactly are you?'), findsOneWidget);

      await t.tap(key('driver-msg-close'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 210));
      expect(left(t, 'driver-msg-card'), greaterThan(100));
      await s.frames();
      expect(key('driver-msg-card'), findsNothing);
      expect(left(t, 'waiting-call'), call);
      expect(key('waiting-chat-unread'), findsOneWidget);
      expect(s.height, closeTo(474, 3));
      await s.close();
    });

    testWidgets('the answers of the server slide in one row, the first one '
        'blue, "Write" last; an answer is sent and the buttons are back', (
      t,
    ) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      s.message('Where exactly are you?');
      await s.frames();
      final row = key('driver-msg-replies');
      final names = ['coming', 'two_min', 'where'];
      final tops = {
        for (final n in names) t.getRect(key('driver-msg-reply-$n')).top,
        t.getRect(key('driver-msg-write')).top,
      };
      expect(tops, hasLength(1));
      expect(
        left(t, 'driver-msg-write'),
        greaterThan(left(t, 'driver-msg-reply-where')),
      );
      Color ground(String name) =>
          ((t
                      .widget<Container>(
                        find
                            .descendant(
                              of: key(name),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration!
                  as ShapeDecoration)
              .color)!;
      expect(ground('driver-msg-reply-coming'), HereLook.blue);
      expect(ground('driver-msg-reply-two_min'), HereLook.paleBlue);
      expect(ground('driver-msg-write'), HereLook.paleBlue);
      final at = left(t, 'driver-msg-reply-coming');
      await t.drag(row, const Offset(-150, 0));
      await s.frames();
      expect(left(t, 'driver-msg-reply-coming'), lessThan(at - 80));
      await t.drag(row, const Offset(300, 0));
      await s.frames();
      await t.tap(key('driver-msg-reply-coming'));
      await s.frames();
      expect(s.chat.sent, ['coming']);
      expect(key('waiting-call'), findsOneWidget);
      await s.close();
    });

    testWidgets('"Write" opens the chat', (t) async {
      final s = HereStand(t);
      s.chat = HereChat(replies: false);
      await s.open();
      await s.arrive(payload: hereWaiting());
      s.message('Where exactly are you?');
      await s.frames();
      await t.tap(key('driver-msg-write'));
      await s.frames();
      expect(find.byType(DeferredScreen), findsOneWidget);
      Navigator.of(t.element(find.byType(DeferredScreen))).pop();
      await s.frames();
      await s.close();
    });

    testWidgets('a closed sheet opens for it (admin setting); with the '
        'setting off it stays closed', (t) async {
      for (final (setting, height) in [('new_message', 506), ('off', 326)]) {
        final s = HereStand(t);
        s.chat = HereChat(sheetAutoOpen: setting);
        await s.open();
        s.message('Hello', id: 'm-$setting');
        await s.frames(20);
        expect(s.height, closeTo(height, 3), reason: setting);
        await s.close();
      }
    });

    testWidgets('the next message pushes the one before out', (t) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      s.message('First', id: 'a');
      await s.frames();
      s.message('Second', id: 'b');
      await s.frames();
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
      await s.close();
    });

    testWidgets(
      'a chat that closes takes its message along; the buttons are back',
      (t) async {
        final s = HereStand(t);
        await s.open();
        await s.arrive(payload: hereWaiting());
        s.message('Where exactly are you?');
        await s.frames();
        MessagesController.closeRide('here-1');
        s.feed.add(RideStatus.driverWaiting, payload: hereWaiting());
        await s.frames();
        expect(key('driver-msg-reply-coming'), findsNothing);
        expect(key('driver-msg-card'), findsNothing);
        expect(key('waiting-chat'), findsOneWidget);
        await s.close();
      },
    );

    testWidgets('on a small phone the cards slide until all of the message '
        'is seen', (t) async {
      final s = HereStand(t);
      await s.open(phone: hereSmall, language: 'fr');
      await s.arrive(payload: hereWaiting());
      s.message('Where exactly are you?');
      await s.frames(20);
      expect(key('driver-msg-write'), findsOneWidget);
      expect(t.getRect(key('driver-msg-replies')).bottom, lessThan(568));
      await s.close();
    });

    testWidgets('on a small phone the cards slide for a message that '
        'opens the closed sheet too', (t) async {
      final s = HereStand(t);
      await s.open(phone: hereSmall, language: 'fr');
      s.message('Where exactly are you?');
      await s.frames(20);
      expect(key('driver-msg-write'), findsOneWidget);
      expect(t.getRect(key('driver-msg-replies')).bottom, lessThan(568));
      await s.close();
    });
  });

  group('waiting', () {
    for (final (language, free, paid) in [
      ('en', 'Free waiting', 'Waiting'),
      ('sv', 'Gratis väntetid', 'Väntetid'),
      ('fr', 'Attente gratuite', 'Attente'),
    ]) {
      testWidgets('only the time, never money ($language)', (t) async {
        for (final (waited, word) in [(60, free), (457, paid)]) {
          final s = HereStand(t);
          await s.open(language: language);
          await s.arrive(payload: hereWaiting(waited: waited));
          final row = find.byKey(
            WaitingFeeCounter.counterKey,
            skipOffstage: false,
          );
          final words = [
            for (final text in t.widgetList<Text>(
              find.descendant(
                of: row,
                matching: find.byType(Text, skipOffstage: false),
                skipOffstage: false,
              ),
            ))
              text.data!,
          ];
          expect(words.first, word);
          expect(words.last, matches(RegExp(r'^\d+:\d\d$')));
          expect(words, hasLength(2));
          await s.close();
        }
      });
    }

    testWidgets('the prices are still in "Waiting and cancellation"', (
      t,
    ) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      final row = find.byKey(
        const ValueKey('trip-terms-note'),
        skipOffstage: false,
      );
      t.widget<InkWell>(row).onTap!();
      await s.frames();
      expect(key('trip-terms-sheet'), findsOneWidget);
      expect(find.textContaining('kr'), findsWidgets);
      await s.close();
    });

    for (final kind in [alertPaidWaitingStarted, alertNoShowPossible]) {
      testWidgets('$kind is a small white card with the clock', (t) async {
        final s = HereStand(t);
        await s.open();
        await s.arrive(
          payload: {
            ...hereWaiting(waited: 700),
            waitingAlertsKey: [
              {'kind': kind, 'at': DateTime.now().toUtc().toIso8601String()},
            ],
          },
        );
        await s.frames(12);
        final bar = t.widget<SnackBar>(key('waiting-alert-$kind'));
        expect(bar.backgroundColor, Colors.white);
        expect(
          find.descendant(
            of: key('waiting-alert-$kind'),
            matching: find.text(waitingAlertText(L10n.current, kind)),
          ),
          findsOneWidget,
        );
        // Call and chat are free again after one touch.
        await t.tap(key('waiting-alert-$kind'));
        await s.frames();
        expect(key('waiting-alert-$kind'), findsNothing);
        expect(key('waiting-call').hitTestable(), findsOneWidget);
        await s.close();
      });

      testWidgets('$kind waits until "Your driver is here" is closed', (
        t,
      ) async {
        final s = HereStand(t);
        await s.open();
        await s.arrive(
          closePopup: false,
          payload: {
            ...hereWaiting(waited: 700),
            waitingAlertsKey: [
              {'kind': kind, 'at': DateTime.now().toUtc().toIso8601String()},
            ],
          },
        );
        expect(s.popup, findsOneWidget);
        // The rider reads the window longer than a message stands.
        await s.frames(60);
        expect(key('waiting-alert-$kind'), findsNothing);
        await s.closePopup();
        expect(key('waiting-alert-$kind'), findsOneWidget);
        await s.close();
      });

      testWidgets('$kind goes by itself, and with a swipe', (t) async {
        for (final swipe in [false, true]) {
          final s = HereStand(t);
          await s.open();
          await s.arrive(
            payload: {
              ...hereWaiting(waited: 700),
              waitingAlertsKey: [
                {'kind': kind, 'at': DateTime.now().toUtc().toIso8601String()},
              ],
            },
          );
          await s.frames(12);
          expect(key('waiting-alert-$kind'), findsOneWidget);
          if (swipe) {
            await t.drag(key('waiting-alert-$kind'), const Offset(0, 90));
          } else {
            await t.pump(const Duration(seconds: 5));
          }
          await s.frames();
          expect(key('waiting-alert-$kind'), findsNothing);
          await s.close();
        }
      });
    }
  });

  group('nothing is lost', () {
    testWidgets('the order of the cards; the three dots stand once and open '
        'Ride details with cancel', (t) async {
      final s = HereStand(t);
      await s.open(share: true, notes: const RideNotes(child: true));
      await s.arrive(payload: hereWaiting());
      double y(Finder f) => t.getTopLeft(f).dy;
      Finder any(Key k) => find.byKey(k, skipOffstage: false);
      final order = [
        y(find.byType(HereTripCard)),
        y(find.byType(HereDriverCard)),
        y(find.byType(HereContact)),
        y(any(const ValueKey('ride-sheet-card-stack'))),
        y(any(const Key('share-location-card'))),
        y(any(const ValueKey('trip-pin-card'))),
        y(any(WaitingFeeCounter.counterKey)),
        y(any(const ValueKey('trip-safety-row'))),
        y(any(const ValueKey('trip-terms-note'))),
        y(find.text(RideNotes.labelFor('Child'), skipOffstage: false)),
      ];
      expect(order, orderedEquals([...order]..sort()));
      expect(
        t.widget<Switch>(any(const Key('share-location-switch'))).value,
        isTrue,
      );
      expect(
        find.byIcon(Icons.more_horiz_rounded, skipOffstage: false),
        findsOneWidget,
      );
      await t.tap(key('waiting-more'));
      await s.frames();
      expect(find.byType(RideDetailsSheet), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ride-details-cancel'), skipOffstage: false),
        findsOneWidget,
      );
      await s.close();
    });

    testWidgets('a touch on the driver opens the profile', (t) async {
      final s = HereStand(t);
      await s.open();
      // The zone without the profile sheet: the page.
      DriverProfileSettings.current = const DriverProfileSettings(
        on: false,
        reviews: false,
      );
      addTearDown(
        () => DriverProfileSettings.current = DriverProfileSettings.defaults,
      );
      expect(Navigator.of(t.element(s.sheet)).canPop(), isFalse);
      await t.tap(key('driver-on-way-open-profile'));
      await s.frames();
      expect(find.byType(DriverProfilePage), findsOneWidget);
      Navigator.of(t.element(find.byType(DriverProfilePage))).pop();
      await s.frames();
      await s.close();
    });

    testWidgets('calls off: only the chat', (t) async {
      TripCallsOn.observe({'tripId': 'here-1', 'callsOn': false});
      addTearDown(TripCallsOn.clear);
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      expect(key('waiting-call'), findsNothing);
      expect(key('waiting-chat').hitTestable(), findsOneWidget);
      await s.close();
    });

    testWidgets('no code, no clock, no notes when the ride has none', (
      t,
    ) async {
      final s = HereStand(t);
      await s.open();
      for (final k in ['trip-pin-card', 'waiting-fee-counter']) {
        expect(find.byKey(ValueKey(k), skipOffstage: false), findsNothing);
      }
      await s.close();
    });

    // T20 (owner 27 Dec, STEP-5 picture): after pickup the same here sheet
    // stays, its trip card says where to; the old trip panel never shows.
    testWidgets('the trip begins: the same here sheet, with its trip card', (
      t,
    ) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      s.feed.add(RideStatus.tripInProgress);
      await s.frames(20);
      expect(find.byType(HereTripCard), findsOneWidget);
      expect(find.byType(RiderInTripPanel), findsNothing);
      expect(key('here-dark'), findsOneWidget);
      await s.close();
    });
  });

  group('for everybody', () {
    for (final (name, phone, text) in const [
      ('320 wide', hereSmall, 1.0),
      ('200 % text', hereIphone, 2.0),
      ('320 wide and 200 %', hereSmall, 2.0),
      ('312 % text', hereIphone, 3.12),
    ]) {
      for (final language in ['en', 'sv', 'fr']) {
        testWidgets('$name, $language: nothing overflows, a message too', (
          t,
        ) async {
          final s = HereStand(t);
          await s.open(phone: phone, text: text, language: language);
          expect(t.takeException(), isNull);
          await s.arrive(payload: hereWaiting(), closePopup: false);
          expect(t.takeException(), isNull);
          await s.closePopup();
          s.message('Where exactly are you? I stand at the corner.');
          await s.frames();
          expect(t.takeException(), isNull);
          expect(safety.hitTestable(), findsOneWidget);
          expect(s.top, greaterThanOrEqualTo(t.getRect(safety).bottom + 7));
          await s.drag(-400, speed: 1500);
          expect(t.takeException(), isNull);
          expect(s.top, greaterThanOrEqualTo(t.getRect(safety).bottom + 7));
          await s.close();
        });
      }
    }

    testWidgets('every button is at least 44 to touch', (t) async {
      final s = HereStand(t);
      await s.open();
      await s.arrive(payload: hereWaiting());
      for (final k in [
        'here-add-stop',
        'waiting-more',
        'waiting-call',
        'waiting-chat',
        'driver-on-way-open-profile',
      ]) {
        final size = t.getSize(key(k));
        expect(size.shortestSide, greaterThanOrEqualTo(44), reason: k);
      }
      s.message('Hello');
      await s.frames();
      for (final k in [
        'driver-msg-close',
        'driver-msg-reply-coming',
        'driver-msg-write',
        'driver-msg-open',
      ]) {
        final size = t.getSize(key(k));
        expect(size.shortestSide, greaterThanOrEqualTo(44), reason: k);
      }
      await s.close();
    });

    testWidgets('reduced motion: the sheet and the message are there at '
        'once', (t) async {
      final s = HereStand(t);
      await s.open(still: true);
      await t.tap(key('here-head'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 20));
      await t.pump(const Duration(milliseconds: 20));
      expect(s.height, closeTo(474, 2));
      s.message('Hello');
      await t.pump();
      await t.pump();
      expect(t.getTopLeft(key('driver-msg-card')).dx, 16);
      expect(key('waiting-call'), findsNothing);
      await s.close();
    });

    testWidgets('a screen reader: head, driver, code, waiting, message', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final s = HereStand(t);
      await s.open();
      expect(
        find.semantics.byLabel(RegExp('Arriving|minute|min|driver')),
        findsWidgets,
      );
      await s.arrive(payload: hereWaiting());
      expect(
        find.bySemanticsLabel(RegExp('Your driver is here')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Call driver'), findsOneWidget);
      expect(find.bySemanticsLabel('Add stop'), findsOneWidget);
      expect(find.bySemanticsLabel('More options'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Tell your driver this code: 4 8 2 1',
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      s.message('Where exactly are you?');
      await s.frames();
      final node = t.getSemantics(key('driver-msg-open'));
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, contains('Where exactly are you?'));
      await s.close();
      handle.dispose();
    });
  });
}

const _other = MatchedDriver(
  id: 'd2',
  firstName: 'Second',
  vehicleMake: 'Kia',
  vehicleModel: 'Niro',
  plate: 'DEF 456',
);
