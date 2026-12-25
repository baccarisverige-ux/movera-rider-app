import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_terminal_state_sheet.dart';
import 'package:movera_rider/features/booking/presentation/search_again_debt.dart';
import 'package:movera_rider/features/payments/application/ride_payment_method.dart';
import 'package:movera_rider/features/profile/domain/rider_outstanding.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';

import 'page_pictures.dart';

/// "Search again" for a rider who owes: the line above the button of the
/// ended ride's sheet (a proposal, the owner sees it first).
PicturePage _sheet({
  required bool noShow,
  required String brand,
  bool balance = false,
}) => PicturePage(
  () => SheetHost((context) {
    if (balance) {
      RiderOutstanding.current.value = const RiderOutstanding(
        byCurrency: [Money(6500, 'SEK')],
      );
    }
    final debt = SearchAgainDebt(
      method: RidePaymentMethod(label: brand)..value = brand,
      bookedBrand: brand,
      currency: 'SEK',
    );
    noShow
        ? showRideEndedSearchAgainSheet(
            context,
            status: RideStatus.noShow,
            debt: debt,
          )
        : showNoDriverFoundSheet(context, debt: debt);
  }),
  narrow: true,
);

void main() {
  setUp(
    () => SearchAgainDebt.debugRead = (_) async => const Money(18000, 'SEK'),
  );
  tearDown(() {
    SearchAgainDebt.debugRead = null;
    RiderOutstanding.reset();
  });

  lookPictures('search_again_debt', {
    'no_driver_card': _sheet(noShow: false, brand: 'card:pm_visa'),
    'no_show_card': _sheet(noShow: true, brand: 'card:pm_visa'),
    'no_driver_balance': _sheet(noShow: false, brand: 'cash', balance: true),
    'no_show_balance': _sheet(noShow: true, brand: 'cash', balance: true),
  });
}
