import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_details_sheet.dart';
import 'package:movera_rider/features/history/presentation/trip_details_page.dart';
import 'package:movera_rider/features/reservations/domain/reservation_status.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_notes.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';
import 'package:movera_rider/features/support/presentation/ride_help_screen.dart';
import 'package:movera_rider/features/vouchers/application/voucher_controller.dart';
import 'package:movera_rider/features/vouchers/presentation/voucher_sheet.dart';

import '../../trip_details/trip_details_test.dart'
    show FakeSource, receiptJson, testRide;
import '../../vouchers/voucher_controller_test.dart' show FakeVouchers;
import '../../responsive/responsive_harness.dart';
import 'page_pictures.dart';
import '../../support/picture_clock.dart';

/// The trip pages in the rider look (approved 2026-12-24, ov-trip.png).
Map<String, dynamic> _facts(
  String status, {
  bool pickedUp = true,
  String? rating,
}) => {
  'tripId': 'trip_arlanda',
  'status': status,
  'ratingStatus': ?rating,
  'pickedUp': pickedUp,
};

Widget _completed() => pushed(
  () => TripDetailsPage(
    ride: testRide(),
    source: FakeSource(
      receipt: receiptJson('trip_arlanda'),
      tripJson: _facts('completed', rating: 'pending'),
    ),
  ),
);

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await frames(tester, 6);
}

Widget _help() => RideHelpScreen(
  ride: testRide(),
  topics: () async => ['payment', 'ride_dispute', 'lost_item', 'other'],
  // As the server answers: his message and the automatic one.
  send: ({tripId, required category, required subject, required text}) async =>
      SupportTicketView(
        id: 'tkt_1',
        subject: subject,
        category: category,
        status: 'open',
        updatedAt: DateTime(2026, 12, 25),
        tripId: tripId,
        messages: [
          for (final (from, words) in [
            ('rider', text),
            (
              'support',
              'We have received your message. An agent will help you soon.',
            ),
          ])
            SupportTicketMessage(
              from: from,
              text: words,
              at: DateTime(2026, 12, 25, 20, 41),
              auto: from == 'support' ? 'person_wrote' : null,
            ),
        ],
      ),
);

/// Touches "Price or payment" and waits [tenths] of a second.
Future<void> _choose(WidgetTester tester, {int tenths = 40}) async {
  await _tap(tester, 'ride-help-choice-payment');
  await frames(tester, tenths);
}

Widget _rideDetails({bool full = false}) => SheetHost(
  (context) => RideDetailsSheet.open(
    context,
    pickupAddress: 'Storgatan 1',
    destinationAddress: 'Arlanda Express',
    stops: full
        ? const [
            RouteStop(address: 'Hötorget 1', latitude: 59.33, longitude: 18.06),
          ]
        : const [],
    rideType: 'Movera',
    price: 108,
    paymentMethod: 'cash',
    notes: full ? const RideNotes(pet: true) : RideNotes.empty,
    onCancelTrip: (_) {},
    onMovePickup: full ? (_) {} : null,
    onEditDestination: (_) {},
    onAddStop: (_) {},
    onChangePayment: (_) {},
    onFasterPickup: (_) {},
  ),
);

Widget _voucher({Object? error}) => SheetHost(
  (context) => VoucherSheet.show(
    context,
    controller: () => VoucherController(
      repository: FakeVouchers()..error = error,
      sheetId: 's',
      onCredited: () async {},
    ),
  ),
);

Future<void> _typeCode(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('voucher-field')),
    'GIFT-50',
  );
  await frames(tester, 3);
}

Future<void> _addCode(WidgetTester tester) async {
  await _typeCode(tester);
  await _tap(tester, 'voucher-add');
}

void main() {
  pictureClock();
  testWidgets('the voucher field keeps its name for a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpMoveraScreen(tester, _voucher());
    await frames(tester);
    String said() {
      final field = tester.getSemantics(find.byType(EditableText));
      return '${field.label}${field.hint}';
    }

    expect(said(), 'Voucher code');
    await _typeCode(tester);
    expect(said(), 'Voucher code');
    handle.dispose();
  });

  lookPictures('trip_pages', {
    'trip_completed': PicturePage(_completed, height: 1000, blueTop: true),
    'trip_star_chosen': PicturePage(
      _completed,
      act: (t) => _tap(t, 'trip-rate-star-4'),
      height: 1000,
      enOnly: true,
      blueTop: true,
    ),
    'trip_rated': PicturePage(
      () => pushed(
        () => TripDetailsPage(
          ride: testRide(),
          source: FakeSource(
            receipt: {
              ...receiptJson('trip_arlanda'),
              'myRating': {'stars': 4},
            },
            tripJson: _facts('completed', rating: 'submitted'),
          ),
        ),
      ),
      height: 1000,
      enOnly: true,
      blueTop: true,
    ),
    'trip_cancelled': PicturePage(
      () => pushed(
        () => TripDetailsPage(
          ride: testRide(
            status: ReservationStatus.cancelled,
            reason: 'plans_changed',
          ),
          source: FakeSource(tripJson: _facts('cancelled', pickedUp: false)),
        ),
      ),
      blueTop: true,
    ),
    'trip_no_show': PicturePage(
      () => pushed(
        () => TripDetailsPage(
          ride: testRide(
            status: ReservationStatus.cancelled,
            reason: 'rider_no_show',
            fee: const Money(7500, 'SEK'),
          ),
          source: FakeSource(
            tripJson: _facts('cancelled_no_show', pickedUp: false),
          ),
        ),
      ),
      enOnly: true,
      blueTop: true,
    ),
    'trip_ended_early': PicturePage(
      () => pushed(
        () => TripDetailsPage(
          ride: testRide().copyWith(endedEarly: true),
          source: FakeSource(
            receipt: receiptJson('trip_arlanda'),
            tripJson: _facts('ended_early', rating: 'pending'),
          ),
        ),
      ),
      height: 1000,
      enOnly: true,
      blueTop: true,
    ),
    'trip_scrolled': PicturePage(
      _completed,
      act: slideUnderTop,
      height: 600,
      enOnly: true,
      blueTop: true,
    ),
    'help_scrolled': PicturePage(
      _help,
      // Higher than the page only after his choice.
      act: (t) async {
        await _choose(t);
        await slideUnderTop(t);
      },
      height: 600,
      enOnly: true,
      blueTop: true,
    ),
    'help': PicturePage(_help, height: 1000, blueTop: true),
    'help_chosen': PicturePage(
      _help,
      act: _choose,
      enOnly: true,
      blueTop: true,
    ),
    'help_moving': PicturePage(
      _help,
      act: (t) async {
        await t.tap(find.byKey(const ValueKey('ride-help-choice-payment')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 200));
        // The harness waits .4 s more: the three dots.
        await frames(t, 8);
      },
      enOnly: true,
      blueTop: true,
    ),
    'help_keyboard': PicturePage(
      _help,
      act: (t) async {
        await _choose(t);
        await t.enterText(
          find.byKey(const ValueKey('ride-help-message')),
          'The price is wrong',
        );
        t.view.viewInsets = FakeViewPadding(
          bottom: 336 * t.view.devicePixelRatio,
        );
        addTearDown(t.view.resetViewInsets);
        await frames(t, 6);
      },
      blueTop: true,
    ),
    'help_sent': PicturePage(
      _help,
      act: (t) async {
        await _choose(t);
        await t.enterText(
          find.byKey(const ValueKey('ride-help-message')),
          'The price is wrong',
        );
        await t.pump();
        await _tap(t, 'ride-help-send');
        await frames(t, 30);
      },
      height: 1000,
      enOnly: true,
      blueTop: true,
    ),
    'ride_details': PicturePage(_rideDetails),
    'ride_details_full': PicturePage(
      () => _rideDetails(full: true),
      enOnly: true,
    ),
    'voucher': PicturePage(_voucher),
    'voucher_typed': PicturePage(_voucher, act: _typeCode, enOnly: true),
    'voucher_wrong': PicturePage(
      () => _voucher(
        error: ApiError(
          code: 'invalid_request',
          message: 'm',
          statusCode: 400,
          reason: 'voucher_invalid',
        ),
      ),
      act: _addCode,
      enOnly: true,
    ),
    'voucher_added': PicturePage(_voucher, act: _addCode, enOnly: true),
  });
}
