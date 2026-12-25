// The driver sheet in the approved look (owner 2026-12-25, Rules repo,
// SPEC-DRIVER-HERE.md): every state as a picture, sv, fr and en, large text
// and a 320 point phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/core/realtime/trip_calls_on.dart';
import 'package:movera_rider/features/reservations/domain/card_renewal.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

import 'here_stand.dart';

const _withClock = {'paid_waiting', 'waiting_paused', 'notes', 'card_note'};

void main() {
  HereStand.prepare();

  void picture(String name, Future<void> Function(HereStand s) play) =>
      testWidgets(name, (t) async {
        debugDisableShadows = false;
        final s = HereStand(t);
        await play(s);
        await s.shot(
          name,
          clock: name.startsWith('end_') || _withClock.contains(name),
        );
        await s.close();
      });

  Future<void> bottom(HereStand s) async {
    await s.drag(-500, speed: 1500);
    for (var i = 0; i < 3; i++) {
      await s.t.drag(
        find.byKey(const ValueKey('here-list')),
        const Offset(0, -900),
      );
      await s.frames();
    }
  }

  Future<void> here(
    HereStand s, {
    int waited = 37,
    String language = 'en',
    double text = 1,
    (Size, double, double) phone = hereIphone,
    bool share = false,
    RideNotes notes = const RideNotes(),
    Map<String, Object?> more = const {},
  }) async {
    await s.open(
      language: language,
      text: text,
      phone: phone,
      share: share,
      notes: notes,
    );
    await s.arrive(
      payload: {
        ...hereWaiting(waited: waited),
        ...more,
      },
    );
  }

  picture('on_the_way_closed', (s) => s.open());
  picture('on_the_way_open', (s) async {
    await s.open();
    await s.t.tap(find.byKey(const ValueKey('here-head')));
    await s.frames();
  });
  picture('popup', (s) async {
    await s.open();
    await s.arrive(payload: hereWaiting(), closePopup: false);
  });
  picture('here_closed', (s) async {
    await here(s);
    await s.t.tapAt(const Offset(120, 200));
    await s.frames();
  });
  for (final (name, language, text, phone) in const [
    ('en', 'en', 1.0, hereIphone),
    ('sv', 'sv', 1.0, hereIphone),
    ('fr', 'fr', 1.0, hereIphone),
    ('large_text', 'en', 2.0, hereIphone),
    ('320', 'fr', 1.0, hereSmall),
  ]) {
    picture('closed_$name', (s) async {
      await s.open(language: language, text: text, phone: phone);
    });
    picture('open_$name', (s) async {
      await here(s, language: language, text: text, phone: phone);
    });
    picture('message_$name', (s) async {
      await here(s, language: language, text: text, phone: phone);
      s.message('Where exactly are you?');
      await s.frames();
    });
    picture('end_$name', (s) async {
      await here(s, language: language, text: text, phone: phone, share: true);
      await bottom(s);
    });
    picture('popup_$name', (s) async {
      await s.open(language: language, text: text, phone: phone);
      await s.arrive(payload: hereWaiting(), closePopup: false);
    });
  }
  picture('pulled_up', (s) async {
    await here(s);
    await s.drag(-500, speed: 1500);
  });
  picture('paid_waiting', (s) async {
    await here(s, waited: 457);
    await bottom(s);
  });
  picture('waiting_paused', (s) async {
    await here(
      s,
      more: {
        waitingAwaySinceKey: DateTime.now()
            .toUtc()
            .subtract(const Duration(seconds: 10))
            .toIso8601String(),
      },
    );
    await bottom(s);
  });
  for (final (name, kind) in [
    ('free_waiting_over', alertPaidWaitingStarted),
    ('no_show_possible', alertNoShowPossible),
  ]) {
    picture('notice_$name', (s) async {
      await here(
        s,
        waited: 700,
        more: {
          waitingAlertsKey: [
            {'kind': kind, 'at': DateTime.now().toUtc().toIso8601String()},
          ],
        },
      );
      await s.frames(12);
    });
  }
  picture('notes', (s) async {
    await here(
      s,
      notes: const RideNotes(bags: true, manyBags: true, child: true),
    );
    await bottom(s);
  });
  picture('card_note', (s) async {
    await s.open(
      renewal: CardRenewal(
        state: CardRenewal.confirmNeeded,
        payInCarAt: DateTime.now().add(const Duration(hours: 1)),
      ),
      payment: 'Visa',
    );
    await bottom(s);
  });
  picture('calls_off', (s) async {
    TripCallsOn.observe({'tripId': 'here-1', 'callsOn': false});
    addTearDown(TripCallsOn.clear);
    await here(s);
  });
  picture('no_driver_yet', (s) => s.open(driver: null));
  picture('in_trip', (s) async {
    await here(s);
    s.feed.add(RideStatus.tripInProgress);
    await s.frames(20);
  });
}
