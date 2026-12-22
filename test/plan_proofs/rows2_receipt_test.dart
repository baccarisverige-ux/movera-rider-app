// P1b rider step (owner 2026-12-16, contract 0.18.226): the trip details
// page from Activity (badge + map tap), its rating box, the receipt, the
// invoice download and the cancelled variants.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/presentation/trip_details_page.dart';
import 'package:movera_rider/features/history/presentation/trip_details_parts.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../history/rides_expand_harness.dart';

const _sek = 'SEK';

Map<String, dynamic> _money(int minor) => {
  'amountMinor': minor,
  'currency': _sek,
};

/// A 0.18.226 server's receipt of a paid ride.
Map<String, dynamic> receiptJson(String tripId) => {
  'tripId': tripId,
  'total': _money(58900),
  'paymentMethod': 'card',
  'startedAt': '2026-12-16T13:05:00Z',
  'endedAt': '2026-12-16T13:39:00Z',
  'durationSeconds': 2040,
  'categoryLabel': 'Movera Comfort',
  'driver': {'firstName': 'Ali', 'rating': 4.9},
  'payment': {'brand': 'visa', 'last4': '4242'},
  'pickedUp': true,
  'invoiceAvailable': true,
  'receiptNumber': 'SE-2026-000123',
};

class FakeSource implements TripDetailsSource {
  FakeSource({this.tripJson, this.receipt});

  Map<String, dynamic>? tripJson;
  Map<String, dynamic>? receipt;
  final calls = <String>[];
  Object? rateError;
  Object? invoiceError;
  Completer<void>? invoiceGate;
  List<int>? pdf = utf8.encode('%PDF-1.7');

  @override
  Future<TripFacts?> trip(String tripId) async {
    calls.add('trip $tripId');
    final json = tripJson;
    return json == null ? null : TripFacts.tryParse(json);
  }

  @override
  Future<TripReceipt?> receiptOf(String tripId) async {
    calls.add('receipt $tripId');
    final json = receipt;
    return json == null ? null : TripReceipt.tryParse(json);
  }

  Completer<void>? rateGate;

  @override
  Future<void> rate(String tripId, int stars) async {
    calls.add('rate $tripId $stars');
    await rateGate?.future;
    if (rateError case final error?) throw error;
    tripJson?['ratingStatus'] = 'submitted';
    receipt?['myRating'] = {'stars': stars};
  }

  @override
  Future<String> invoiceNumber(String tripId) async {
    calls.add('invoice $tripId');
    await invoiceGate?.future;
    if (invoiceError case final error?) throw error;
    return 'MOV1-000007';
  }

  @override
  Future<List<int>?> invoicePdf(String tripId, String lang) async {
    calls.add('pdf $tripId $lang');
    return pdf;
  }

  @override
  Future<TripPath?> path(String tripId) => sketchPath(tripId);

  @override
  String riderFirstName() => 'Sara';
}

Reservation testRide({
  String id = 'trip_arlanda',
  ReservationStatus status = ReservationStatus.completed,
  Money? fee,
  bool reversed = false,
  Money? refunded,
  String? reason,
  bool onDemand = true,
}) => Reservation(
  reservationId: onDemand ? 'ondemand-$id' : id,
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
  status: status,
  cancellationReason: reason,
  cancellationFee: fee,
  noShowReversed: reversed,
  refundedToWallet: refunded,
  cancelledAt: status == ReservationStatus.cancelled
      ? DateTime(2026, 12, 16, 14, 2)
      : null,
);

/// Around every pumped screen (the screenshots read it).
final shotKey = GlobalKey();

final saved = <(String, List<int>)>[];

Future<void> _saver(String number, List<int> bytes) async {
  saved.add((number, bytes));
}

Future<void> pumpPage(
  WidgetTester t,
  Reservation ride,
  FakeSource source,
) async {
  t.view.physicalSize = const Size(402, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  // A fresh page each time (the screenshots pump several in one test).
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(
    RepaintBoundary(
      key: shotKey,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          debugShowCheckedModeBanner: false,
          // Pushed over a first page, as in the app (back arrow shown).
          initialRoute: '/trip',
          routes: {
            '/': (_) => const Scaffold(),
            '/trip': (_) => TripDetailsPage(
              ride: ride,
              source: source,
              saveInvoice: _saver,
            ),
          },
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

/// Money, tests only (worker 5, 2026-12-22), row 12: the receipt page and the
/// ride's page in Activity against the server's receipt (`finish.receipt`).
void main() {
  setUp(() => L10n.use('en'));

  List<String> texts() => [
    for (final e in find.byType(Text).evaluate())
      ?((e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText()),
  ];

  FakeSource source(Map<String, dynamic> more) => FakeSource(
    tripJson: {
      'tripId': 'trip_arlanda',
      'status': 'completed',
      'ratingStatus': 'skipped',
      'pickedUp': true,
    },
    receipt: {...receiptJson('trip_arlanda'), ...more},
  );

  /// The texts of the ride's page and of its receipt.
  Future<(List<String>, List<String>)> pages(
    WidgetTester tester,
    Map<String, dynamic> more,
  ) async {
    await pumpPage(tester, testRide(), source(more));
    final page = texts();
    await tester.tap(find.byKey(const ValueKey('trip-row-receipt')));
    await tester.pumpAndSettle();
    expect(find.byType(TripReceiptScreen), findsOneWidget);
    return (page, texts());
  }

  bool has(List<String> all, String what) => all.any((t) => t.contains(what));

  testWidgets('control: a card ride: 589 kr on both pages, by Visa', (
    tester,
  ) async {
    final (page, receipt) = await pages(tester, const {});
    debugPrint('ROW 12 page: $page');
    debugPrint('ROW 12 receipt: $receipt');
    for (final all in [page, receipt]) {
      expect(has(all, TripText.money(const Money(58900, _sek))), isTrue);
      expect(has(all, 'Visa •••• 4242'), isTrue);
    }
  });

  testWidgets('50 kr given back: the receipt says it', (tester) async {
    final (page, receipt) = await pages(tester, {
      'refunded': _money(5000),
      'refunds': [
        {
          'refundId': 'rf_1',
          'amount': _money(5000),
          'at': '2026-12-17T09:00:00Z',
        },
      ],
    });
    debugPrint('ROW 12 refund, page says it: ${has(page, 'Refunded')}');
    expect(has(receipt, L10n.current.receiptRefunded), isTrue);
  });

  testWidgets('60 kr of it paid with Movera credit: the receipt does not say '
      'all of it went on the card', (tester) async {
    final (_, receipt) = await pages(tester, {'walletPaid': _money(6000)});
    expect(has(receipt, TripText.money(const Money(6000, _sek))), isTrue);
  });

  testWidgets('an old unpaid fee paid with this ride: the receipt says it', (
    tester,
  ) async {
    final (_, receipt) = await pages(tester, {'debtIncluded': _money(3500)});
    expect(has(receipt, L10n.current.receiptDebtIncluded), isTrue);
  });

  // Server train S1 (f8ec6442): a ride booked with a discount and moved to a
  // card pays the fare less the discount; the receipt keeps the full fare as
  // its total and the discount line (moveraCredit.ts creditEndSet).
  testWidgets('moved to a card with a discount (S1): the receipt shows what '
      'the card paid', (tester) async {
    final (_, receipt) = await pages(tester, {
      'total': _money(21700),
      'cashPaid': _money(0),
      'walletPaid': _money(0),
      // Without this field the full price is shown (decided 2026-12-22).
      'cardPart': _money(19730),
      'fareLines': [
        {'code': 'distance', 'amount': _money(21700)},
        {'code': 'discount', 'amount': _money(-1970), 'paidBy': 'movera'},
      ],
    });
    expect(has(receipt, TripText.money(const Money(19730, _sek))), isTrue);
  });
}
