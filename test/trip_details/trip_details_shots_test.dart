// P1b rider step: Swedish screenshots of the trip details page for the
// report. Opt-in: `TRIP_SHOTS=<dir> POPPINS=<dir> flutter test <this>`; without it the
// test returns at once, so CI never writes files.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/l10n/l10n.dart';

import 'trip_details_test.dart' as page;

final String? _dir = Platform.environment['TRIP_SHOTS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  Future<ByteData> bytes(String path) async =>
      ByteData.sublistView(File(path).readAsBytesSync());
  final roboto = FontLoader('Roboto');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    roboto.addFont(bytes('/usr/share/fonts/opentype/inter/Inter-$w.otf'));
  }
  await roboto.load();
  final poppins = Platform.environment['POPPINS'];
  if (poppins != null) {
    for (final (name, file) in [
      ('Poppins_regular', 'Regular'),
      ('Poppins_500', 'Medium'),
      ('Poppins_600', 'SemiBold'),
      ('Poppins_700', 'Bold'),
    ]) {
      await (FontLoader(
        name,
      )..addFont(bytes('$poppins/Poppins-$file.ttf'))).load();
    }
  }
  await (FontLoader('MaterialIcons')..addFont(
        bytes(
          '$flutterRoot/bin/cache/artifacts/material_fonts/'
          'MaterialIcons-Regular.otf',
        ),
      ))
      .load();
}

Future<void> _shot(WidgetTester t, String name) async {
  final render =
      page.shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await render.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Reservation _cancelled({Money? fee, bool reversed = false}) => Reservation(
  reservationId: 'ondemand-trip_arlanda',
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
  status: ReservationStatus.cancelled,
  cancellationReason: 'plans_changed',
  cancellationFee: fee,
  noShowReversed: reversed,
  refundedToWallet: reversed ? fee : null,
  cancelledAt: DateTime(2026, 12, 16, 14, 2),
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_dir != null) await _fonts();
  });
  setUp(() => L10n.use('sv'));
  tearDown(() => L10n.use('en'));

  testWidgets('screenshots sv (TRIP_SHOTS)', (t) async {
    if (_dir == null) return;
    debugDisableShadows = false;

    // 1. Activity: the open card with the Detaljer badge.
    await page.pumpActivity(t, page.completedSource(), tab: 1);
    await _shot(t, '1-activity-card-badge');

    final completed = page.testRide();
    // 2. Details, not rated.
    await page.pumpPage(t, completed, page.completedSource());
    await _shot(t, '2-details-not-rated');
    // 2b. Four stars chosen, not sent yet ("Skicka" on).
    final star = find.byKey(const ValueKey('trip-rate-star-4'));
    await t.ensureVisible(star);
    await t.tap(star);
    await t.pump();
    await _shot(t, '2b-details-stars-chosen');

    // 3. Details, rated.
    final rated = page.completedSource(rating: 'submitted');
    rated.receipt!['myRating'] = {'stars': 5};
    await page.pumpPage(t, completed, rated);
    await _shot(t, '3-details-rated');

    // 4. Cancelled with a fee (its receipt exists).
    await page.pumpPage(
      t,
      _cancelled(fee: const Money(5000, 'SEK')),
      page.FakeSource(
        tripJson: {
          'tripId': 'trip_arlanda',
          'status': 'cancelled_by_rider',
          'ratingStatus': 'not_requested',
          'pickedUp': false,
        },
        receipt: {
          'tripId': 'trip_arlanda',
          'total': {'amountMinor': 5000, 'currency': 'SEK'},
          'paymentMethod': 'card',
          'payment': {'brand': 'visa', 'last4': '4242'},
          'pickedUp': false,
        },
      ),
    );
    await _shot(t, '4-cancelled-fee');

    // 5. Cancelled free.
    await page.pumpPage(
      t,
      _cancelled(),
      page.FakeSource(
        tripJson: {
          'tripId': 'trip_arlanda',
          'status': 'cancelled_by_rider',
          'ratingStatus': 'not_requested',
          'pickedUp': false,
        },
      ),
    );
    await _shot(t, '5-cancelled-free');

    // 6. Fee refunded to the balance.
    await page.pumpPage(
      t,
      _cancelled(fee: const Money(5000, 'SEK'), reversed: true),
      page.FakeSource(
        tripJson: {
          'tripId': 'trip_arlanda',
          'status': 'cancelled_by_driver',
          'ratingStatus': 'not_requested',
          'pickedUp': false,
        },
        receipt: {
          'tripId': 'trip_arlanda',
          'total': {'amountMinor': 5000, 'currency': 'SEK'},
          'paymentMethod': 'card',
          'pickedUp': false,
        },
      ),
    );
    await _shot(t, '6-fee-refunded');

    // 7. Kvitto.
    await page.pumpPage(t, completed, rated);
    final row = find.byKey(const ValueKey('trip-row-receipt'));
    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    await _shot(t, '7-kvitto');

    // 8. Invoice: running (button off), then a 409 text.
    final gate = Completer<void>();
    final refused = page.completedSource()
      ..invoiceGate = gate
      ..invoiceError = const ApiError(
        code: 'invalid_transition',
        message: 'refused',
        statusCode: 409,
        reason: 'invoice_seller_vat_unknown',
      );
    await page.pumpPage(t, completed, refused);
    await t.tap(find.byKey(const ValueKey('trip-invoice-button')));
    await t.pump();
    await _shot(t, '8-invoice-running');
    gate.complete();
    await t.pumpAndSettle();
    await _shot(t, '9-invoice-409');
    debugDisableShadows = true;
  });
}
