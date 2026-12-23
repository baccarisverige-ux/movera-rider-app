// Decision 122, supervisor NO (leading 06:27): the booked ride's page is
// filled from the server's list (GET /rider/trips, TripProjectionPage),
// and "Confirm card" (holdReconfirm) must read the ride first and send its
// expectedVersion; a refusal is shown to the rider with the switch's own
// words. Every call goes through the app's real repository and switch.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/payments/application/card_renewal_confirm.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/api_reservation_repository.dart';
import 'package:movera_rider/features/reservations/presentation/upcoming_reservation.dart';
import 'package:movera_rider/features/ride_booking/application/ride_session.dart';
import 'package:movera_rider/l10n/l10n.dart';

const _env = AppEnv(
  flavor: AppFlavor.staging,
  apiBaseUrl: 'https://api.example.test',
);

final _pickup = DateTime.now().toUtc().add(const Duration(days: 2));
final _payInCarAt = _pickup.subtract(const Duration(hours: 2));

/// A TripProjection as the server lists it (contract 0.18.252).
Map<String, Object?> _trip({required int version, String? state}) => {
  'tripId': 'trp_1',
  'kind': 'scheduled',
  'status': 'searching',
  'version': version,
  'categoryId': 'economy',
  'scheduledAt': _pickup.toIso8601String(),
  'createdAt': '2026-12-20T05:00:00Z',
  'pickup': {'address': 'Sergels torg', 'lat': 59.3326, 'lng': 18.0649},
  'dropoff': {'address': 'Medborgarplatsen', 'lat': 59.3143, 'lng': 18.0735},
  'stops': <Object>[],
  'fare': {'amountMinor': 24200, 'currency': 'SEK'},
  'paymentMethod': 'card',
  'paymentMethodId': 'pm_visa',
  if (state != null)
    'cardRenewal': {
      'state': state,
      'payInCarAt': _payInCarAt.toIso8601String(),
    },
};

class _Server {
  _Server({this.read = 200, this.patch = 200, this.patchBody});

  final int read;
  final int patch;
  final Map<String, Object?>? patchBody;
  final calls = <http.Request>[];

  late final api = ApiClient(
    env: _env,
    client: MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      final (int code, Object body) = switch (request.method) {
        'GET' when path == '/api/v1/rider/trips' => (
          200,
          {
            'items': [_trip(version: 4, state: 'confirm_needed')],
            'nextCursor': null,
          },
        ),
        'GET' => (read, _trip(version: 5, state: 'confirm_needed')),
        'PATCH' => (patch, patchBody ?? _trip(version: 6)),
        _ => (404, {'code': 'not_found'}),
      };
      return http.Response(
        jsonEncode(body),
        code,
        headers: {'content-type': 'application/json'},
      );
    }),
  );

  List<String> get done => [for (final c in calls) '${c.method} ${c.url.path}'];

  Map<String, dynamic>? get patchSent {
    final p = calls.where((c) => c.method == 'PATCH');
    return p.isEmpty ? null : jsonDecode(p.last.body) as Map<String, dynamic>;
  }
}

Future<void> _open(WidgetTester t, _Server server) async {
  t.view.physicalSize = const Size(390, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final c = ReservationController(
    store: ApiReservationRepository(api: server.api),
    environment: _env,
  );
  await t.runAsync(() => c.hydrate(always: true));
  expect(c.byId('trp_1'), isNotNull, reason: 'the ride is in the list');
  await t.pumpWidget(
    MaterialApp(
      home: UpcomingReservationPage(
        reservationId: 'trp_1',
        controller: c,
        cardConfirm: CardRenewalConfirm(
          api: server.api,
          session: RideSession(),
        ),
      ),
    ),
  );
  await t.pump();
}

Future<void> _tapConfirm(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('card-renewal-confirm')));
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('en');
  });

  testWidgets('the server list fills the note (confirm_needed)', (t) async {
    final server = _Server();
    await _open(t, server);
    expect(find.byKey(const ValueKey('card-renewal-note')), findsOneWidget);
    expect(find.text(L10n.current.cardRenewalConfirmButton), findsOneWidget);
  });

  testWidgets('Confirm card reads the ride, then PATCH with its version', (
    t,
  ) async {
    final server = _Server();
    await _open(t, server);
    server.calls.clear();
    await _tapConfirm(t);
    final trip = Uri.parse(server.api.tripPath('trp_1')).path;
    expect(server.done.take(2), ['GET $trip', 'PATCH $trip']);
    expect(server.patchSent, {
      'expectedVersion': 5,
      'paymentMethod': 'card',
      'paymentMethodId': 'pm_visa',
    });
  });

  testWidgets('a refused confirm is shown with the switch words', (t) async {
    final server = _Server(
      patch: 402,
      patchBody: {'code': 'payment_declined', 'message': 'declined'},
    );
    await _open(t, server);
    await _tapConfirm(t);
    expect(find.text(L10n.current.paymentSwitchDeclined), findsOneWidget);
  });

  testWidgets('the ride cannot be read: no PATCH, the rider is told', (
    t,
  ) async {
    final server = _Server(read: 503);
    await _open(t, server);
    server.calls.clear();
    await _tapConfirm(t);
    expect(server.calls.where((c) => c.method == 'PATCH'), isEmpty);
    expect(find.text(L10n.current.tryAgain), findsOneWidget);
  });
}
