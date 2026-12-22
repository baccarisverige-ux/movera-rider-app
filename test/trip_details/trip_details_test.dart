// P1b rider step (owner 2026-12-16, contract 0.18.226): the trip details
// page from Activity (badge + map tap), its rating box, the receipt, the
// invoice download and the cancelled variants.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/history/application/trip_details_data.dart';
import 'package:movera_rider/features/history/application/trip_path.dart';
import 'package:movera_rider/features/history/application/invoice_download.dart';
import 'package:movera_rider/features/history/application/invoice_download_io.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/history/presentation/trip_details_page.dart';
import 'package:movera_rider/features/history/presentation/trip_details_parts.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_tab_page.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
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
    if (creditNotesAfterInvoice case final notes?) {
      receipt?['creditNotes'] = notes;
    }
    return pdf;
  }

  /// Job 4: the notes a server makes on the first invoice read.
  List<Object?>? creditNotesAfterInvoice;
  Completer<void>? creditGate;
  Object? creditError;

  @override
  Future<List<int>?> creditNotePdf(
    String tripId,
    String creditNoteId,
    String lang,
  ) async {
    calls.add('credit $tripId $creditNoteId $lang');
    await creditGate?.future;
    if (creditError case final error?) throw error;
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

Future<void> pumpActivity(
  WidgetTester t,
  FakeSource source, {
  required int tab,
  List<Reservation> booked = const [],
}) async {
  t.view.physicalSize = const Size(402, 874);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final layerTab = ValueNotifier<int>(HomeTabs.home);
  final storage = MemoryReservationStorage(
    jsonEncode([for (final r in booked) r.toJson()]),
  );
  final reservations = ReservationController(
    store: LocalReservationRepository(storage: storage),
  );
  await reservations.hydrate();
  await t.pumpWidget(
    RepaintBoundary(
      key: shotKey,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Stack(
            children: [
              HomeTabLayer(
                tab: layerTab,
                onSelect: (_) {},
                pageFor: (_) => RideHistory(
                  reservations: reservations,
                  onDemandReader: () async => [
                    ...completedRides,
                    ...cancelledRides,
                  ],
                  receiptLoader: (_) async => null,
                  pathLoader: sketchPath,
                  summaryLoader: sketchSummary,
                  initialTab: tab,
                  showBackButton: false,
                  expandableCards: true,
                  detailsSource: source,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  layerTab.value = HomeTabs.activity;
  await t.pumpAndSettle();
}

FakeSource completedSource({
  String id = 'trip_arlanda',
  String rating = 'pending',
}) => FakeSource(
  tripJson: {
    'tripId': id,
    'status': 'completed',
    'ratingStatus': rating,
    'pickedUp': true,
  },
  receipt: receiptJson(id),
);

void main() {
  setUp(() {
    L10n.use('sv');
    saved.clear();
  });
  tearDown(() => L10n.use('en'));

  group('Activity: every past ride opens the details page', () {
    testWidgets('completed ride-now ride: the Detaljer badge opens it', (
      t,
    ) async {
      final source = completedSource();
      await pumpActivity(t, source, tab: 1);
      final badge = find.byKey(
        const ValueKey('ride-card-details-ondemand-trip_arlanda'),
      );
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('Detaljer')),
        findsOneWidget,
      );
      await t.tap(badge);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('trip-details-page')), findsOneWidget);
      expect(source.calls, contains('trip trip_arlanda'));
    });

    testWidgets('completed ride: a tap on the map opens it too', (t) async {
      final source = completedSource();
      await pumpActivity(t, source, tab: 1);
      await t.tap(
        find.byKey(const ValueKey('ride-card-map-ondemand-trip_arlanda')),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('trip-details-page')), findsOneWidget);
    });

    testWidgets('cancelled ride-now ride opens it', (t) async {
      final source = FakeSource(
        tripJson: {
          'tripId': 'trip_gamla',
          'status': 'cancelled_by_rider',
          'ratingStatus': 'not_requested',
          'pickedUp': false,
        },
      );
      await pumpActivity(t, source, tab: 2);
      await t.tap(
        find.byKey(const ValueKey('ride-card-details-ondemand-trip_gamla')),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('trip-details-page')), findsOneWidget);
      expect(source.calls, contains('trip trip_gamla'));
    });

    testWidgets('a booked ride (reservation) opens it with its trip id', (
      t,
    ) async {
      final booked = testRide(
        id: 'trip_booked',
        onDemand: false,
      ).copyWith(scheduledPickupAt: DateTime(2026, 12, 20, 9));
      final source = completedSource(id: 'trip_booked');
      await pumpActivity(t, source, tab: 1, booked: [booked]);
      final badge = find.byKey(const ValueKey('ride-card-details-trip_booked'));
      expect(badge, findsOneWidget);
      await t.tap(badge);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('trip-details-page')), findsOneWidget);
      expect(source.calls, contains('trip trip_booked'));
    });

    test('the trip id of both list kinds', () {
      expect(TripDetailsPage.tripIdOf(testRide()), 'trip_arlanda');
      expect(
        TripDetailsPage.tripIdOf(testRide(id: 'trip_x', onDemand: false)),
        'trip_x',
      );
    });
  });

  group('completed ride', () {
    testWidgets('shows the server facts, no invoice call before the tap', (
      t,
    ) async {
      final source = completedSource();
      await pumpPage(t, testRide(), source);
      expect(find.text('Resedetaljer'), findsOneWidget);
      expect(find.text('Resa med Ali'), findsOneWidget);
      expect(find.text('Slutförd'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-total')), findsOneWidget);
      expect(find.textContaining('4242'), findsWidgets);
      expect(find.text('Ladda ner faktura'), findsOneWidget);
      expect(find.text('Visa kvitto'), findsOneWidget);
      expect(find.text('Få hjälp med resan'), findsOneWidget);
      expect(find.text('Hittegods'), findsOneWidget);
      expect(source.calls.where((c) => c.startsWith('invoice')), isEmpty);
      expect(source.calls.where((c) => c.startsWith('pdf')), isEmpty);
    });

    testWidgets('one tap = one download: number, then the PDF, saved', (
      t,
    ) async {
      final source = completedSource()..invoiceGate = Completer<void>();
      await pumpPage(t, testRide(), source);
      final button = find.byKey(const ValueKey('trip-invoice-button'));
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pump();
      // Running: the button is off; a second tap sends nothing.
      expect(t.widget<ButtonStyleButton>(button).onPressed, isNull);
      await t.tap(button, warnIfMissed: false);
      source.invoiceGate!.complete();
      await t.pumpAndSettle();
      expect(source.calls.where((c) => c.startsWith('invoice')), [
        'invoice trip_arlanda',
      ]);
      expect(source.calls, contains('pdf trip_arlanda sv'));
      expect(saved.single.$1, 'MOV1-000007');
      expect(utf8.decode(saved.single.$2), '%PDF-1.7');
      expect(t.widget<ButtonStyleButton>(button).onPressed, isNotNull);
    });

    for (final (reason, words) in [
      ('no_invoice_for_trip', 'Den här resan har ingen faktura.'),
      (
        'invoice_seller_vat_unknown',
        'Fakturan kan inte göras ännu. Försök igen senare.',
      ),
      (
        'invoice_vat_rules_missing',
        'Fakturan kan inte göras ännu. Försök igen senare.',
      ),
      (
        'invoice_seller_details_missing',
        'Fakturan kan inte göras ännu. Försök igen senare.',
      ),
    ]) {
      testWidgets('a 409 $reason shows the contract words', (t) async {
        final source = completedSource()
          ..invoiceError = ApiError(
            code: 'invalid_transition',
            message: 'refused',
            statusCode: 409,
            reason: reason,
          );
        await pumpPage(t, testRide(), source);
        final button = find.byKey(const ValueKey('trip-invoice-button'));
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pumpAndSettle();
        expect(
          t
              .widget<Text>(find.byKey(const ValueKey('trip-invoice-message')))
              .data,
          words,
        );
        expect(saved, isEmpty);
      });
    }

    testWidgets('any other failure: a plain retry text', (t) async {
      final source = completedSource()..pdf = null;
      await pumpPage(t, testRide(), source);
      final button = find.byKey(const ValueKey('trip-invoice-button'));
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(
        t.widget<Text>(find.byKey(const ValueKey('trip-invoice-message'))).data,
        'Fakturan kunde inte hämtas. Försök igen.',
      );
      expect(saved, isEmpty);
    });

    testWidgets('no invoiceAvailable: no button', (t) async {
      final source = completedSource();
      source.receipt!['invoiceAvailable'] = false;
      await pumpPage(t, testRide(), source);
      expect(find.byKey(const ValueKey('trip-invoice-button')), findsNothing);
    });
  });

  group('rating box', () {
    for (final status in ['pending', 'skipped']) {
      testWidgets('$status: rate, re-read, then "Ditt betyg"', (t) async {
        final source = completedSource(rating: status);
        await pumpPage(t, testRide(), source);
        expect(find.text('Betygsätt din resa'), findsOneWidget);
        final star = find.byKey(const ValueKey('trip-rate-star-4'));
        await t.ensureVisible(star);
        await t.tap(star);
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('trip-rate-send')));
        await t.pumpAndSettle();
        expect(source.calls, contains('rate trip_arlanda 4'));
        // The trip is read again after the rating.
        expect(source.calls.where((c) => c == 'trip trip_arlanda').length, 2);
        expect(find.text('Betygsätt din resa'), findsNothing);
        expect(find.text('Ditt betyg'), findsOneWidget);
        expect(find.byKey(const ValueKey('trip-my-rating')), findsOneWidget);
      });
    }

    testWidgets('submitted: "Ditt betyg", cannot be changed', (t) async {
      final source = completedSource(rating: 'submitted');
      source.receipt!['myRating'] = {'stars': 5};
      await pumpPage(t, testRide(), source);
      expect(find.text('Ditt betyg'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-rate-box')), findsNothing);
      expect(find.byKey(const ValueKey('trip-rate-star-4')), findsNothing);
    });

    testWidgets('a server refusal shows its words and the box closes', (
      t,
    ) async {
      final source = completedSource(rating: 'skipped')
        ..rateError = const ApiError(
          code: 'invalid_transition',
          message: 'Du har redan betygsatt resan.',
          statusCode: 409,
          reason: 'already_rated',
        );
      await pumpPage(t, testRide(), source);
      final star = find.byKey(const ValueKey('trip-rate-star-5'));
      await t.ensureVisible(star);
      await t.tap(star);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('trip-rate-send')));
      await t.pumpAndSettle();
      expect(find.text('Du har redan betygsatt resan.'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-rate-box')), findsNothing);
    });

    testWidgets('two steps: stars send nothing; Skicka sends once', (t) async {
      final source = completedSource()..rateGate = Completer<void>();
      await pumpPage(t, testRide(), source);
      final send = find.byKey(const ValueKey('trip-rate-send'));
      await t.ensureVisible(send);
      expect(find.text('Skicka'), findsOneWidget);
      // Nothing chosen yet: the button is off.
      expect(t.widget<ButtonStyleButton>(send).onPressed, isNull);
      await t.tap(find.byKey(const ValueKey('trip-rate-star-1')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('trip-rate-star-4')));
      await t.pump();
      expect(source.calls.where((c) => c.startsWith('rate')), isEmpty);
      await t.tap(send);
      await t.pump();
      // Sending: the button and the stars are off; a second tap sends nothing.
      expect(t.widget<ButtonStyleButton>(send).onPressed, isNull);
      await t.tap(send, warnIfMissed: false);
      await t.pump();
      source.rateGate!.complete();
      await t.pumpAndSettle();
      expect(source.calls.where((c) => c.startsWith('rate')), [
        'rate trip_arlanda 4',
      ]);
      expect(find.text('Ditt betyg'), findsOneWidget);
    });

    testWidgets('not_requested: no box', (t) async {
      await pumpPage(t, testRide(), completedSource(rating: 'not_requested'));
      expect(find.byKey(const ValueKey('trip-rate-box')), findsNothing);
    });
  });

  group('cancelled', () {
    FakeSource cancelledSource({Map<String, dynamic>? receipt}) => FakeSource(
      tripJson: {
        'tripId': 'trip_arlanda',
        'status': 'cancelled_by_rider',
        'ratingStatus': 'not_requested',
        'pickedUp': false,
      },
      receipt: receipt,
    );

    testWidgets('free: no receipt, invoice, lost items or rating', (t) async {
      await pumpPage(
        t,
        testRide(status: ReservationStatus.cancelled, reason: 'plans_changed'),
        cancelledSource(),
      );
      expect(find.text('Avbokad'), findsWidgets);
      expect(find.text('Ingen avgift'), findsOneWidget);
      expect(find.text('Visa kvitto'), findsNothing);
      expect(find.byKey(const ValueKey('trip-invoice-button')), findsNothing);
      expect(find.text('Hittegods'), findsNothing);
      expect(find.byKey(const ValueKey('trip-rate-box')), findsNothing);
      expect(find.text('Få hjälp med resan'), findsOneWidget);
    });

    testWidgets('with a fee: the fee, the reason, the time, its receipt', (
      t,
    ) async {
      await pumpPage(
        t,
        testRide(
          status: ReservationStatus.cancelled,
          fee: const Money(5000, _sek),
          reason: 'plans_changed',
        ),
        cancelledSource(
          receipt: {
            'tripId': 'trip_arlanda',
            'total': _money(5000),
            'paymentMethod': 'card',
            'pickedUp': false,
            'invoiceAvailable': false,
          },
        ),
      );
      expect(find.byKey(const ValueKey('trip-cancel-fee')), findsOneWidget);
      expect(find.text('Avbokningsavgift'), findsOneWidget);
      expect(find.text('Orsak: Ändrade planer'), findsOneWidget);
      expect(find.text('Avbokad 14:02'), findsOneWidget);
      expect(find.text('Visa kvitto'), findsOneWidget);
      expect(find.byKey(const ValueKey('trip-invoice-button')), findsNothing);
      expect(find.text('Hittegods'), findsNothing);
    });

    testWidgets('a reversed fee: refunded to the balance', (t) async {
      await pumpPage(
        t,
        testRide(
          status: ReservationStatus.cancelled,
          fee: const Money(5000, _sek),
          reversed: true,
          refunded: const Money(5000, _sek),
          reason: 'rider_no_show',
        ),
        cancelledSource(
          receipt: {
            'tripId': 'trip_arlanda',
            'total': _money(5000),
            'paymentMethod': 'card',
            'pickedUp': false,
          },
        ),
      );
      expect(find.byKey(const ValueKey('trip-fee-refunded')), findsOneWidget);
      expect(find.text('Avgift återbetald till saldot'), findsOneWidget);
    });
  });

  group('cancel reason: translated label only', () {
    FakeSource free() => FakeSource(
      tripJson: {
        'tripId': 'trip_arlanda',
        'status': 'cancelled_by_rider',
        'ratingStatus': 'not_requested',
        'pickedUp': false,
      },
    );

    testWidgets('sv: a known code', (t) async {
      await pumpPage(
        t,
        testRide(status: ReservationStatus.cancelled, reason: 'plans_changed'),
        free(),
      );
      expect(find.text('Orsak: Ändrade planer'), findsOneWidget);
    });

    testWidgets('fr: a known code', (t) async {
      L10n.use('fr');
      await pumpPage(
        t,
        testRide(status: ReservationStatus.cancelled, reason: 'plans_changed'),
        free(),
      );
      final line = t.widget<Text>(
        find.byKey(const ValueKey('trip-cancel-reason')),
      );
      expect(line.data, endsWith('Changement de programme'));
    });

    for (final raw in ['Changed my mind', 'some_new_code']) {
      testWidgets('sv: "$raw" (unknown) shows no reason line', (t) async {
        await pumpPage(
          t,
          testRide(status: ReservationStatus.cancelled, reason: raw),
          free(),
        );
        expect(find.byKey(const ValueKey('trip-cancel-reason')), findsNothing);
        expect(find.textContaining('Changed'), findsNothing);
      });
    }
  });

  testWidgets('no driver name: the category is the title, not repeated', (
    t,
  ) async {
    await pumpPage(
      t,
      testRide(status: ReservationStatus.cancelled),
      FakeSource(
        tripJson: {
          'tripId': 'trip_arlanda',
          'status': 'cancelled_by_rider',
          'ratingStatus': 'not_requested',
          'pickedUp': false,
        },
      ),
    );
    expect(find.text('Komfort'), findsOneWidget);
    expect(find.textContaining('· Komfort'), findsNothing);
  });

  testWidgets('the pushed page has the back arrow', (t) async {
    await pumpPage(t, testRide(), completedSource());
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('an OLD server: the page opens with what it has, no invoice', (
    t,
  ) async {
    final source = FakeSource(
      tripJson: {
        'tripId': 'trip_arlanda',
        'status': 'completed',
        'ratingStatus': 'submitted',
      },
      receipt: {
        'tripId': 'trip_arlanda',
        'total': _money(58900),
        'paymentMethod': 'card',
      },
    );
    await pumpPage(t, testRide(), source);
    expect(find.byKey(const ValueKey('trip-details-page')), findsOneWidget);
    expect(find.byKey(const ValueKey('trip-total')), findsOneWidget);
    expect(find.byKey(const ValueKey('trip-invoice-button')), findsNothing);
    expect(find.text('Visa kvitto'), findsOneWidget);
  });

  testWidgets('no server answer at all: the page still opens', (t) async {
    await pumpPage(t, testRide(), FakeSource());
    expect(find.byKey(const ValueKey('trip-details-page')), findsOneWidget);
    expect(find.byKey(const ValueKey('trip-invoice-button')), findsNothing);
    expect(find.text('Visa kvitto'), findsNothing);
  });

  testWidgets('Visa kvitto opens the receipt', (t) async {
    await pumpPage(t, testRide(), completedSource(rating: 'submitted'));
    final row = find.byKey(const ValueKey('trip-row-receipt'));
    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    expect(find.byType(TripReceiptScreen), findsOneWidget);
    expect(find.text('Kvitto'), findsWidgets);
    expect(find.text('Tack för resan, Sara'), findsOneWidget);
    expect(find.textContaining('SE-2026-000123'), findsOneWidget);
    expect(find.textContaining('Ali'), findsWidgets);
    expect(find.text('Ladda ner faktura'), findsOneWidget);
  });

  testWidgets('Hittegods opens help on lost items; help as today', (t) async {
    await pumpPage(t, testRide(), completedSource());
    final lost = find.byKey(const ValueKey('trip-row-lost'));
    await t.ensureVisible(lost);
    await t.tap(lost);
    await t.pumpAndSettle();
    expect(
      t.widget<RideHelpScreen>(find.byType(RideHelpScreen)).initialChoice,
      'lost_item',
    );
    t.state<NavigatorState>(find.byType(Navigator).last).pop();
    await t.pumpAndSettle();
    final help = find.byKey(const ValueKey('trip-row-help'));
    await t.ensureVisible(help);
    await t.tap(help);
    await t.pumpAndSettle();
    expect(
      t.widget<RideHelpScreen>(find.byType(RideHelpScreen)).initialChoice,
      isNull,
    );
  });

  testWidgets('RideHelpScreen: initialChoice is the chosen topic', (t) async {
    String? sentCategory;
    await t.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RideHelpScreen(
            ride: testRide(),
            topics: () async => ['payment', 'lost_item', 'other'],
            initialChoice: 'lost_item',
            send:
                ({
                  tripId,
                  required category,
                  required subject,
                  required text,
                }) async {
                  sentCategory = category;
                },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final send = find.byKey(const ValueKey('ride-help-send'));
    await t.ensureVisible(send);
    await t.tap(send);
    await t.pumpAndSettle();
    expect(sentCategory, 'lost_item');
  });

  test('TripReceipt parses the 0.18.226 keys and ignores missing ones', () {
    final r = TripReceipt.tryParse(
      receiptJson('t1')..['myRating'] = {'stars': 3},
    )!;
    expect(r.invoiceAvailable, isTrue);
    expect(r.pickedUp, isTrue);
    expect(r.driverFirstName, 'Ali');
    expect(r.driverRating, 4.9);
    expect(r.cardLast4, '4242');
    expect(r.durationSeconds, 2040);
    expect(r.categoryLabel, 'Movera Comfort');
    expect(r.myStars, 3);
    expect(r.base.receiptNumber, 'SE-2026-000123');
    final old = TripReceipt.tryParse({'tripId': 't1'})!;
    expect(old.invoiceAvailable, isFalse);
    expect(old.pickedUp, isNull);
    expect(old.myStars, isNull);
    expect(TripReceipt.tryParse({}), isNull);
    final facts = TripFacts.tryParse({
      'tripId': 't1',
      'status': 'completed',
      'ratingStatus': 'skipped',
      'pickedUp': true,
    })!;
    expect(facts.ratingStatus, 'skipped');
    expect(facts.pickedUp, isTrue);
  });

  test('invoice file: <number>.pdf, older invoice files deleted', () async {
    final temp = Directory.systemTemp.createTempSync('inv');
    addTearDown(() => temp.deleteSync(recursive: true));
    expect(safeInvoiceName('MOV1-000007'), 'MOV1-000007.pdf');
    expect(safeInvoiceName('A/B 1'), 'A_B_1.pdf');
    final first = await writeInvoiceFile(temp, 'MOV1-000006.pdf', [1]);
    final second = await writeInvoiceFile(temp, 'MOV1-000007.pdf', [2, 3]);
    expect(first.existsSync(), isFalse);
    expect(second.readAsBytesSync(), [2, 3]);
    final again = await writeInvoiceFile(temp, 'MOV1-000007.pdf', [4]);
    expect(again.readAsBytesSync(), [4]);
    expect(Directory('${temp.path}/invoices').listSync().length, 1);
  });

  group('W2: wallet receipt shows the card digits', () {
    TripReceipt rec(String method, {bool card = true}) => TripReceipt.tryParse(
      receiptJson('t1')
        ..['paymentMethod'] = method
        ..['payment'] = card ? {'brand': 'visa', 'last4': '4242'} : null,
    )!;
    final ride = testRide();

    test('Apple Pay with last4', () {
      expect(
        TripText.payment(rec('apple_pay'), ride),
        'Apple Pay · Visa •••• 4242',
      );
    });
    test('Google Pay with last4', () {
      expect(
        TripText.payment(rec('google_pay'), ride),
        'Google Pay · Visa •••• 4242',
      );
    });
    test('wallet without last4: short form', () {
      expect(
        TripText.payment(rec('apple_pay', card: false), ride),
        'Apple Pay',
      );
      expect(
        TripText.payment(rec('google_pay', card: false), ride),
        'Google Pay',
      );
    });
    test('card unchanged', () {
      expect(TripText.payment(rec('card'), ride), 'Visa •••• 4242');
    });
    test('cash unchanged', () {
      expect(
        TripText.payment(rec('cash', card: false), ride),
        'Visa •••• 4242',
      );
      expect(TripText.payment(null, ride), 'Visa •••• 4242');
    });
  });
}
