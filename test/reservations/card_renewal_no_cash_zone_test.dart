// Row L-RENEWAL-NOTE-NO-CASH-ZONE (supervisor 2026-12-23 08:33): in a zone
// without pay in the car the server never moves the ride to pay in the
// car (contract 0.18.252 renewalRefused.noPayInCar), so the app's own note
// must not say "Otherwise you pay in the car". The contract has no other
// body text: the note keeps its title and the choice of another card.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/card_renewal_note.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _id = 'rsv_zone';

RiderAppConfig _zone({required bool cash}) => RiderAppConfig.fromJson({
  'version': 2,
  'publishedAt': '2026-12-01T00:00:00Z',
  'zoneId': 'Z001',
  'currency': 'SEK',
  'timeZone': 'Europe/Stockholm',
  'paymentMethods': [if (cash) 'cash', 'card'],
  'paymentOptions': [
    if (cash) {'method': 'cash', 'status': 'available'},
    {'method': 'card', 'status': 'available'},
  ],
})!;

Future<ReservationController> _ride(Map<String, Object?> renewal) async {
  final storage = MemoryReservationStorage();
  await ReservationController(
    store: LocalReservationRepository(storage: storage, nextId: () => _id),
  ).create(
    ReservationDraft(
      scheduledPickupAt: DateTime.now().add(const Duration(days: 2)),
      pickup: const ReservationPlace(label: 'Klockarvägen 37'),
      destination: const ReservationPlace(label: 'Arlanda Express'),
      categoryId: 'economy',
      categoryName: 'Movera',
      categoryImage: 'assets/images/rides/movera.webp',
      price: 522,
      paymentMethod: 'Visa •••• 4242',
      paymentBrand: 'card:pm_visa',
    ),
  );
  final stored = jsonDecode(storage.value!);
  for (final ride in (stored is Map ? stored.values : stored) as Iterable) {
    for (final r in ride is List ? ride : [ride]) {
      if (r is Map) r['cardRenewal'] = renewal;
    }
  }
  return ReservationController(
    store: LocalReservationRepository(
      storage: MemoryReservationStorage(jsonEncode(stored)),
      nextId: () => _id,
    ),
  );
}

Future<void> _show(WidgetTester t, {bool? cash}) async {
  t.view.physicalSize = const Size(390, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final at = DateTime.now().add(const Duration(days: 2, hours: -2));
  final c = await _ride({
    'state': 'refused',
    'payInCarAt': at.toUtc().toIso8601String(),
  });
  await t.runAsync(() => c.hydrate(always: true));
  await t.pumpWidget(
    MaterialApp(
      home: UpcomingReservationPage(
        reservationId: _id,
        controller: c,
        // cash null: the zone's config cannot be read.
        pickupZoneConfig: (_, _) async =>
            cash == null ? throw StateError('offline') : _zone(cash: cash),
      ),
    ),
  );
  await t.runAsync(() => Future<void>.delayed(Duration.zero));
  await t.pump();
}

bool _saysPayInCar() =>
    find.textContaining('Otherwise you pay in the car').evaluate().isNotEmpty;

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });

  testWidgets('no pay in the car in the zone: no "you pay in the car"', (
    t,
  ) async {
    await _show(t, cash: false);
    expect(find.text(L10n.current.cardRenewalRefusedTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('card-renewal-change')), findsOneWidget);
    expect(_saysPayInCar(), isFalse);
    // L 09:12: the deadline stays (the server's notice says it too).
    expect(find.textContaining('Choose another card by'), findsOneWidget);
  });

  testWidgets('zone not known (read failed): the whole body', (t) async {
    await _show(t, cash: null);
    expect(find.text(L10n.current.cardRenewalRefusedTitle), findsOneWidget);
    expect(find.textContaining('Choose another card by'), findsOneWidget);
    expect(_saysPayInCar(), isTrue);
  });

  testWidgets('pay in the car in the zone: the whole body stays', (t) async {
    await _show(t, cash: true);
    expect(find.text(L10n.current.cardRenewalRefusedTitle), findsOneWidget);
    expect(_saysPayInCar(), isTrue);
  });

  test('the first sentence in every language, also with a dot in the date', () {
    const time = 'fre, 25 dec., 08:54';
    for (final (lang, first) in [
      ('en', 'Choose another card by $time.'),
      ('sv', 'Välj ett annat kort före $time.'),
      ('fr', 'Choisissez une autre carte avant $time.'),
    ]) {
      L10n.use(lang);
      expect(
        CardRenewalNote.firstSentence(
          L10n.current.cardRenewalRefusedBody(time),
          time,
        ),
        first,
        reason: lang,
      );
    }
    L10n.use('en');
  });
}
