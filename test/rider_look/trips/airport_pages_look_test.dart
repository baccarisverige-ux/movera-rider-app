import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';
import 'package:movera_rider/features/history/application/trip_details_model.dart';
import 'package:movera_rider/features/history/presentation/trip_receipt_screen.dart';
import 'package:movera_rider/features/top_rated/presentation/top_rated_drivers_page.dart';

import '../../airport/airport_terminal_test.dart' show airportFromFixture;
import '../../trip_details/trip_details_test.dart'
    show FakeSource, receiptJson, testRide;
import 'page_pictures.dart';

/// The receipt, the airport sheets and "Only top-rated drivers" in the rider
/// look (approved 2026-12-24, ov-airport.png).
Widget _receipt({bool rated = false}) => pushed(() {
  final model = TripDetailsModel(
    source: FakeSource(
      receipt: {
        ...receiptJson('trip_arlanda'),
        if (rated) 'myRating': {'stars': 5},
      },
      tripJson: {
        'tripId': 'trip_arlanda',
        'status': 'completed',
        'ratingStatus': rated ? 'submitted' : 'pending',
        'pickedUp': true,
      },
    ),
    tripId: 'trip_arlanda',
  )..load();
  return TripReceiptScreen(ride: testRide(), model: model);
});

/// The real map is not drawn in a test: a grey ground stands for it.
Widget _airport(String code, String at) => AirportTerminalPage(
  airport: airportFromFixture(code),
  initialPointId: at,
  onUseCurrentLocation: () {},
  mapBuilder: (_, _, _) =>
      const ColoredBox(color: Color(0xFFECEEF0), child: SizedBox.expand()),
);

Future<void> _airlines(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('airport-tab-airline')));
  await frames(tester);
}

Future<void> _lifted(WidgetTester tester) async {
  await _airlines(tester);
  await tester.drag(
    find.byKey(const ValueKey('airport-sheet-handle')),
    const Offset(0, -500),
  );
  await frames(tester);
}

Future<void> _popup(WidgetTester tester) async {
  await _lifted(tester);
  await tester.tap(
    find.byKey(const ValueKey('airport-airline-popular-air_france')),
  );
  await frames(tester);
}

void main() => lookPictures('airport_pages', {
  'receipt_scrolled': PicturePage(
    _receipt,
    act: slideUnderTop,
    height: 600,
    enOnly: true,
    blueTop: true,
  ),
  'receipt': PicturePage(_receipt, height: 1000, blueTop: true),
  'receipt_rated': PicturePage(
    () => _receipt(rated: true),
    height: 1000,
    enOnly: true,
    blueTop: true,
  ),
  'airport_terminal': PicturePage(() => _airport('CDG', 'cdg_2f')),
  'airport_arlanda': PicturePage(() => _airport('ARN', 'arn_t5'), enOnly: true),
  'airport_airlines': PicturePage(
    () => _airport('CDG', 'cdg_2f'),
    act: _lifted,
  ),
  'airport_search': PicturePage(
    () => _airport('CDG', 'cdg_2f'),
    act: (tester) async {
      await _lifted(tester);
      await tester.enterText(
        find.byKey(const ValueKey('airport-airline-search')),
        'air',
      );
      await frames(tester, 3);
    },
    enOnly: true,
  ),
  'airport_choice': PicturePage(() => _airport('CDG', 'cdg_2f'), act: _popup),
  'top_rated': PicturePage(TopRatedDriversPage.new, blueTop: true),
});
