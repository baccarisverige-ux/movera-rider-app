// Decision 122 (contract 0.18.252 cardPayments.renewalRefused): the booked
// ride's page says what happened to its card hold, in the contract's
// words, per cardRenewal.state; {time} = payInCarAt in the ride's zone
// time, with the day when it is not today.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/features/payments/application/card_renewal_confirm.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _id = 'rsv_card';

Future<ReservationController> _ride(Map<String, Object?>? renewal) async {
  final storage = MemoryReservationStorage();
  final first = ReservationController(
    store: LocalReservationRepository(storage: storage, nextId: () => _id),
  );
  await first.create(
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
      if (r is Map && renewal != null) r['cardRenewal'] = renewal;
    }
  }
  return ReservationController(
    store: LocalReservationRepository(
      storage: MemoryReservationStorage(jsonEncode(stored)),
      nextId: () => _id,
    ),
  );
}

Future<void> _show(
  WidgetTester t,
  ReservationController c, {
  ApiClient? api,
}) async {
  t.view.physicalSize = const Size(390, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.runAsync(() => c.hydrate(always: true));
  expect(c.byId(_id), isNotNull, reason: 'the ride is stored');
  await t.pumpWidget(
    MaterialApp(
      home: UpcomingReservationPage(
        reservationId: _id,
        controller: c,
        cardConfirm: api == null
            ? null
            : CardRenewalConfirm(api: api, session: RideSession()),
      ),
    ),
  );
  await t.pump();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });

  String when(DateTime at) {
    final wall = at.toLocal();
    return '${ReservationFormat.cardDate(wall)}, ${ReservationFormat.time(wall)}';
  }

  testWidgets('refused: title, body with the time, and the choice', (t) async {
    final at = DateTime.now().add(const Duration(days: 2, hours: -2));
    await _show(
      t,
      await _ride({
        'state': 'refused',
        'payInCarAt': at.toUtc().toIso8601String(),
      }),
    );
    final l = L10n.current;
    expect(find.byKey(const ValueKey('card-renewal-note')), findsOneWidget);
    expect(find.text(l.cardRenewalRefusedTitle), findsOneWidget);
    expect(find.text(l.cardRenewalRefusedBody(when(at))), findsOneWidget);
    expect(find.byKey(const ValueKey('card-renewal-change')), findsOneWidget);
    expect(find.text(l.declinedChange), findsOneWidget);
  });

  testWidgets('confirm_needed: the bank-check line and Confirm card', (
    t,
  ) async {
    final at = DateTime.now().add(const Duration(days: 2, hours: -2));
    await _show(
      t,
      await _ride({
        'state': 'confirm_needed',
        'payInCarAt': at.toUtc().toIso8601String(),
      }),
    );
    final l = L10n.current;
    expect(find.text(l.cardRenewalConfirmLine(when(at))), findsOneWidget);
    expect(find.byKey(const ValueKey('card-renewal-confirm')), findsOneWidget);
    expect(find.text(l.cardRenewalConfirmButton), findsOneWidget);
  });

  testWidgets('moved_to_pay_in_car: the pay-in-car title and body', (t) async {
    await _show(t, await _ride({'state': 'moved_to_pay_in_car'}));
    final l = L10n.current;
    expect(find.text(l.cardRenewalPayInCarTitle), findsOneWidget);
    expect(find.text(l.cardRenewalPayInCarBody), findsOneWidget);
    expect(find.byKey(const ValueKey('card-renewal-change')), findsNothing);
  });

  testWidgets('no cardRenewal: nothing is said', (t) async {
    await _show(t, await _ride(null));
    expect(find.byKey(const ValueKey('card-renewal-note')), findsNothing);
  });

  testWidgets('Confirm card sends the same card again (holdReconfirm)', (
    t,
  ) async {
    final at = DateTime.now().add(const Duration(days: 2, hours: -2));
    final sent = <Map<String, dynamic>>[];
    await _show(
      t,
      await _ride({
        'state': 'confirm_needed',
        'payInCarAt': at.toUtc().toIso8601String(),
      }),
      api: ApiClient(
        client: MockClient((request) async {
          sent.add({
            'method': request.method,
            'path': request.url.path,
            'body': request.body.isEmpty ? null : jsonDecode(request.body),
          });
          // The ride read first: the server's version of the trip.
          return http.Response(jsonEncode({'tripId': _id, 'version': 5}), 200);
        }),
        env: AppEnv.current,
      ),
    );
    await t.tap(find.byKey(const ValueKey('card-renewal-confirm')));
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await t.pump();
    // Read first (as changeRidePayment), then the PATCH with its version
    // (supervisor NO 06:27: without expectedVersion the server says 400).
    expect(sent.map((r) => r['method']), ['GET', 'PATCH']);
    // The path every payment switch uses (ApiClient.tripPath).
    final api = ApiClient(env: AppEnv.current);
    expect(sent.first['path'], Uri.parse(api.tripPath(_id)).path);
    expect(sent.last['path'], Uri.parse(api.tripPath(_id)).path);
    expect(sent.last['body'], {
      'expectedVersion': 5,
      'paymentMethod': 'card',
      'paymentMethodId': 'pm_visa',
    });
  });
}
