// M30 (ORDERS-M, proof only): the server adds a fare line with code
// "adjustment" when an admin sets the fare by hand. The driver app and the
// admin have a word for it; the rider app has none. What does the rider see
// for a finished ride whose fare lines are base 450,00 + distance 139,00 +
// adjustment −20,00 = 569,00 kr?
//
// Found: the rider app shows NO fare line one by one anywhere. Ride
// completed (its trip detail's receipt lines), Ride details and the receipt
// show only the server's total, 569,00 kr. No raw code, no word, no row
// for the adjustment; nothing that has to add up beside the total.
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/trip_details_page.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/ride_complete/application/server_receipt.dart';
import 'package:movera_rider/features/ride_complete/presentation/server_receipt_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../history/rides_expand_harness.dart';

Map<String, dynamic> _money(int minor) => {
  'amountMinor': minor,
  'currency': 'SEK',
};

Map<String, dynamic> _receipt(String method) => {
  'tripId': 'trip_adj',
  'paymentMethod': method,
  'fareLines': [
    {'code': 'base', 'amount': _money(45000)},
    {'code': 'distance', 'amount': _money(13900)},
    {'code': 'adjustment', 'amount': _money(-2000)},
  ],
  'total': _money(56900),
  if (method == 'cash') 'cashPaid': _money(56900),
  'walletPaid': _money(0),
  'refunded': _money(0),
  'endedEarly': false,
  'startedAt': '2026-12-16T13:05:00Z',
  'endedAt': '2026-12-16T13:39:00Z',
  'durationSeconds': 2040,
  'categoryLabel': 'Movera Comfort',
  'driver': {'firstName': 'Ali', 'rating': 4.9},
  'pickedUp': true,
  'receiptNumber': 'SE-2026-000124',
};

class _Source implements TripDetailsSource {
  _Source(this.receipt);
  final Map<String, dynamic> receipt;

  @override
  Future<TripFacts?> trip(String tripId) async => TripFacts.tryParse({
    'tripId': tripId,
    'status': 'completed',
    'ratingStatus': 'submitted',
  });

  @override
  Future<TripReceipt?> receiptOf(String tripId) async =>
      TripReceipt.tryParse(receipt);

  @override
  Future<void> rate(String tripId, int stars) async {}

  @override
  Future<String> invoiceNumber(String tripId) async => 'MOV1-000008';

  @override
  Future<List<int>?> invoicePdf(String tripId, String lang) async => null;

  @override
  Future<TripPath?> path(String tripId) => sketchPath(tripId);

  @override
  String riderFirstName() => 'Sara';
}

final _ride = Reservation(
  reservationId: 'ondemand-trip_adj',
  createdAt: DateTime(2026, 12, 16, 13, 30),
  scheduledPickupAt: DateTime(2026, 12, 16, 14, 5),
  pickup: const ReservationPlace(
    label: 'Odenplan, 113 22 Stockholm',
    lat: 59.3430,
    lng: 18.0490,
  ),
  destination: const ReservationPlace(
    label: 'Stockholm Arlanda Airport, Terminal 5',
    lat: 59.6519,
    lng: 17.9186,
  ),
  categoryId: 'comfort',
  categoryName: 'Comfort',
  categoryImage: 'assets/images/rides/movera.webp',
  price: 589,
  paymentMethod: 'Visa •••• 4242',
  status: ReservationStatus.completed,
);

/// Every text on screen.
List<String> _texts(WidgetTester t) => [
  for (final w in t.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
  for (final w in t.widgetList<RichText>(find.byType(RichText)))
    w.text.toPlainText(),
];

/// No raw code and no word for the line: the driver's "Adjustment" /
/// "Justering" / "Ajustement", the admin's "Changed by Movera", the line's
/// own −20,00.
void _noAdjustment(WidgetTester t) {
  for (final text in _texts(t)) {
    final low = text.toLowerCase();
    expect(low.contains('adjust'), isFalse, reason: text);
    expect(low.contains('justering'), isFalse, reason: text);
    expect(low.contains('ajustement'), isFalse, reason: text);
    expect(low.contains('changed by'), isFalse, reason: text);
    expect(RegExp(r'20[,.]00').hasMatch(text), isFalse, reason: text);
  }
}

bool _shows(WidgetTester t, RegExp money) =>
    _texts(t).any((text) => money.hasMatch(text.replaceAll('\u00a0', ' ')));

final _total = RegExp(r'569[,.]00');
final _base = RegExp(r'450[,.]00');
final _distance = RegExp(r'139[,.]00');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => L10n.use('en'));
  tearDown(() => L10n.use('en'));

  test('the receipt is read with the line: the total is the server\'s, the '
      'line is no Movera promotion', () {
    for (final method in ['card', 'cash']) {
      final r = ServerReceipt.tryParse(_receipt(method))!;
      expect(r.total, const Money(56900, 'SEK'));
      expect(r.moveraCredit, isNull, reason: method);
    }
  });

  for (final method in ['card', 'cash']) {
    testWidgets('Ride completed and History ($method): the receipt lines show '
        'the total only', (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ServerReceiptLines(
              rideId: 'trip_adj',
              showTotal: true,
              loader: (_) async => ServerReceipt.tryParse(_receipt(method)),
            ),
          ),
        ),
      );
      await t.pump();
      expect(_shows(t, _total), isTrue);
      expect(_shows(t, _base), isFalse);
      expect(_shows(t, _distance), isFalse);
      _noAdjustment(t);
    });
  }

  testWidgets('Ride details and the receipt: the total only, no line', (
    t,
  ) async {
    t.view.physicalSize = const Size(402, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    L10n.use('sv');
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          initialRoute: '/trip',
          routes: {
            '/': (_) => const Scaffold(),
            '/trip': (_) =>
                TripDetailsPage(ride: _ride, source: _Source(_receipt('card'))),
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('trip-total')), findsOneWidget);
    expect(_shows(t, _total), isTrue, reason: 'details: the total');
    expect(_shows(t, _base), isFalse);
    expect(_shows(t, _distance), isFalse);
    _noAdjustment(t);

    final row = find.byKey(const ValueKey('trip-row-receipt'));
    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    expect(find.byType(TripReceiptScreen), findsOneWidget);
    expect(_shows(t, _total), isTrue, reason: 'receipt: the total');
    expect(_shows(t, _base), isFalse);
    expect(_shows(t, _distance), isFalse);
    _noAdjustment(t);
  });
}
