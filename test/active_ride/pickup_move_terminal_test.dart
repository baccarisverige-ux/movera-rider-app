import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/pickup_move_controller.dart';
import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// Q85 (contract 0.18.263 pickupWaiting.pickupMove.terminal): a pickup
/// moved to a picked airport terminal names its point, as a booking does;
/// a 400 airport_point_invalid forgets the point and asks her to choose
/// the terminal again ("Choose your terminal", the booking's words), never
/// "could not update".
void main() {
  setUp(() {
    L10n.use('en');
    AirportPlaceMemory.clear();
  });
  tearDown(AirportPlaceMemory.clear);

  const terminal = GeoPoint(59.6519, 17.9186);
  final bodies = <Map<String, dynamic>>[];

  PickupMoveController controller(http.Response Function() answer) {
    bodies.clear();
    return PickupMoveController(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
        client: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return answer();
        }),
      ),
    );
  }

  void rememberTerminal() => AirportPlaceMemory.remember(
    AirportPoint(pointId: 'apt_arn_t5', label: 'Terminal 5', at: terminal),
  );

  test(
    'moved to a picked terminal: the pickup names its airportPointId',
    () async {
      rememberTerminal();
      await controller(
        () => http.Response(jsonEncode({'id': 'trp_1', 'version': 4}), 200),
      ).move(tripId: 'trp_1', address: 'Terminal 5', to: terminal);
      expect((bodies.single['pickup'] as Map)['airportPointId'], 'apt_arn_t5');
    },
  );

  test('a plain place sends no airportPointId', () async {
    await controller(
      () => http.Response(jsonEncode({'id': 'trp_1', 'version': 4}), 200),
    ).move(
      tripId: 'trp_1',
      address: 'Sergels torg 1',
      to: const GeoPoint(59.3326, 18.0649),
    );
    expect(
      (bodies.single['pickup'] as Map).containsKey('airportPointId'),
      isFalse,
    );
  });

  test('400 airport_point_invalid: choose the terminal again, the point is '
      'forgotten', () async {
    rememberTerminal();
    final move = controller(
      () => http.Response(
        jsonEncode({
          'code': 'invalid_request',
          'reason': 'airport_point_invalid',
          'message': 'no such point',
        }),
        400,
      ),
    );
    await expectLater(
      move.move(tripId: 'trp_1', address: 'Terminal 5', to: terminal),
      throwsA(
        isA<PickupMoveException>()
            .having((e) => e.failure, 'failure', PickupMoveFailure.airportPoint)
            .having((e) => e.message, 'message', 'Choose your terminal'),
      ),
    );
    expect(
      AirportPlaceMemory.pointIdAt(terminal.latitude, terminal.longitude),
      isNull,
    );
  });
}
