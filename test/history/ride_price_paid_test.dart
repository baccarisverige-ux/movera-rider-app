import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/features/history/data/ride_history_repositories.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/presentation/reservation_format.dart';
import 'package:movera_rider/features/support/application/support_controller.dart';

import '../trip_details/trip_details_test.dart' as page;

/// Owner 2026-12-25: a ride of 150 kr with 30 kr of Movera credit reads
/// 120 kr in Rides, on the ride's own page and on the receipt.
Map<String, dynamic> _kr(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

final _discount = [
  {'code': 'discount', 'paidBy': 'movera', 'amount': _kr(-3000)},
];

Future<Reservation> _ride(Map<String, dynamic> more) async =>
    (await ApiRideHistoryRepository(
      api: ApiClient(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'items': [
                {
                  'tripId': 'trip_arlanda',
                  'status': 'completed',
                  'version': 3,
                  'categoryId': 'movera',
                  'pickup': {'lat': 59.33, 'lng': 18.06, 'address': 'Odenplan'},
                  'dropoff': {'lat': 59.32, 'lng': 18.07, 'address': 'Slussen'},
                  'fare': _kr(15000),
                  'paymentMethod': 'cash',
                  'createdAt': '2026-12-24T17:00:00Z',
                  'updatedAt': '2026-12-24T18:00:00Z',
                  'endedAt': '2026-12-24T18:00:00Z',
                  ...more,
                },
              ],
            }),
            200,
          ),
        ),
      ),
    ).loadOnDemand()).single;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final cases = <String, (Map<String, dynamic>, String)>{
    'no credit': ({}, '150,00 kr'),
    'credit, paid in the car': (
      {'moveraCredit': _kr(3000), 'fareLines': _discount},
      '120,00 kr',
    ),
    'credit, paid by card': (
      {'paymentMethod': 'card', 'cardPart': _kr(12000), 'fareLines': _discount},
      '120,00 kr',
    ),
    'ended early with credit': (
      {
        'status': 'cancelled_by_rider',
        'finish': {'endedEarly': true, 'total': _kr(9000)},
        'fare': _kr(9000),
        'moveraCredit': _kr(3000),
        'fareLines': _discount,
      },
      '60,00 kr',
    ),
    'cancelled with a fee': (
      {
        'status': 'cancelled_by_rider',
        'cancellation': {'at': '2026-12-24T18:00:00Z', 'fee': _kr(4500)},
      },
      '45,00 kr',
    ),
  };
  for (final MapEntry(key: name, value: (wire, paid)) in cases.entries) {
    test('$name: Rides says $paid', () async {
      final ride = await _ride(wire);
      expect(ReservationFormat.price(ride), paid);
      // Kept on the phone and read again: the same.
      expect(
        ReservationFormat.price(Reservation.tryParse(ride.toJson())!),
        paid,
      );
    });
  }

  test('Support lists the ride with the same sum', () async {
    final ride = await _ride({
      'moveraCredit': _kr(3000),
      'fareLines': _discount,
    });
    expect(SupportController.rideFor(ride).price, 120);
  });

  testWidgets("the ride's own page: ride, credit, and the total he paid", (
    tester,
  ) async {
    await page.pumpPage(
      tester,
      page.testRide(),
      page.completedSource()
        ..receipt = {
          ...page.receiptJson('trip_arlanda'),
          'paymentMethod': 'cash',
          'total': _kr(15000),
          'cashPaid': _kr(12000),
          'walletPaid': _kr(0),
          'fareLines': _discount,
        },
    );
    List<String?> row(String key) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        .toList();
    expect(row('trip-ride').last, '150,00 kr');
    expect(row('trip-promotion').last, '−30,00 kr');
    expect(row('trip-total').last, '120,00 kr');
    double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
    expect(top('trip-ride'), lessThan(top('trip-promotion')));
    expect(top('trip-promotion'), lessThan(top('trip-total')));
  });
}
