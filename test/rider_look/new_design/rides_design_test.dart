// NEW RIDER DESIGN (owner 2027-01-02), sections 2 and 9: Rides (Aktivitet),
// measured on his picture 14.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/history/presentation/ride_card_look.dart';
import 'package:movera_rider/features/history/presentation/ride_history.dart';
import 'package:movera_rider/features/history/presentation/rides_tabs.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_bar_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/features/reservations/application/reservation_controller.dart';
import 'package:movera_rider/features/reservations/data/local_reservation_repository.dart';
import 'package:movera_rider/features/reservations/domain/reservation.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look_pages/rider_calm_top.dart';

import '../../history/rides_expand_harness.dart';
import '../../ride_selection/real_fonts.dart';
import '../pages/page_look.dart';
import 'design_phone.dart';

final _rides = [
  for (final (id, category, name, from, to, at, price) in [
    (
      'trip_arlanda',
      'comfort',
      'Comfort',
      'Odenplan, Stockholm',
      'Arlanda, Terminal 5',
      DateTime(2026, 12, 8, 6, 40),
      589.0,
    ),
    (
      'trip_solna',
      'economy',
      'Movera',
      'Medborgarplatsen, Stockholm',
      'Solna centrum, Solna',
      DateTime(2026, 12, 5, 18, 12),
      219.0,
    ),
  ])
    pastRide(
      id: id,
      category: category,
      name: name,
      route: const [GeoPoint(59.3, 18), GeoPoint(59.4, 18.1)],
      from: from,
      to: to,
      at: at,
      price: price,
    ),
];

int _home = 0;

LookPage _page({List<Reservation>? rides}) => LookPage(
  'rides',
  () => RiderTabScope(
    goHome: () => _home++,
    child: RiderTabBarPage(
      child: RideHistory(
        reservations: ReservationController(
          store: LocalReservationRepository(
            storage: MemoryReservationStorage(),
          ),
        ),
        onDemandReader: () async => rides ?? _rides,
        receiptLoader: (_) async => null,
        pathLoader: sketchPath,
        summaryLoader: sketchSummary,
        initialTab: 1,
        showBackButton: false,
        expandableCards: true,
      ),
    ),
  ),
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  testWidgets('Rides as the picture: top, tabs, cards', (t) async {
    await pumpDesign(t, _page());
    for (final image in find.byType(Image).evaluate().toList()) {
      await t.runAsync(
        () => precacheImage((image.widget as Image).image, image),
      );
    }
    await t.pumpAndSettle();
    await designPicture(t, '14-aktivitet');
    expect(
      t.widget<RiderCalmTopPage>(find.byType(RiderCalmTopPage)).title,
      L10n.current.rides,
    );
    final info = t.getCenter(find.byKey(const ValueKey('rides-info-badge')));
    expect(info.dx, closeTo(341, 1));
    expect(info.dy, closeTo(90, 1));
    // The track is painted 4 inside its tap area: 136 to 176.
    expect(
      t.getRect(find.byType(RidesTabs)),
      const Rect.fromLTRB(20, 132, 382, 180),
    );
    final cards = find.byType(RideSilverCard);
    final first = t.getRect(cards.first);
    expect(first.left, 20);
    expect(first.right, 382);
    expect(first.top, 194);
    // 16 between the cards (it is under each of them).
    final second = t.getRect(cards.at(1));
    expect(second.top, closeTo(first.bottom, .01));
    expect(second.height, closeTo(184 + 16, 1));
    final name = t.getRect(find.text('Movera'));
    expect(name.left, closeTo(104, .5));
    expect(name.top - second.top, closeTo(19, .5));
    final from = t.getRect(find.text('Medborgarplatsen, Stockholm'));
    expect(from.left, 64);
    expect(from.top - second.top, closeTo(80, 1));
    final to = t.getRect(find.text('Solna centrum, Solna'));
    expect(to.top - from.top, closeTo(28, .5));
  });

  testWidgets('the arrow and the X of the tab go Home', (t) async {
    await pumpDesign(t, _page());
    _home = 0;
    await t.tap(find.byTooltip(L10n.current.back));
    expect(_home, 1);
    await t.tap(find.byKey(RiderCalmTopPage.closeKey));
    expect(_home, 2);
  });

  testWidgets('the line comes when scrolled; another list starts at its top '
      'without it', (t) async {
    await pumpDesign(t, _page(rides: [..._rides, ...completedRides]));
    double line() =>
        t.widget<Opacity>(find.byKey(RiderCalmTopPage.lineKey)).opacity;
    expect(line(), 0);
    await t.drag(find.byType(RideSilverCard).first, const Offset(0, -200));
    await t.pumpAndSettle();
    expect(line(), 1);
    await t.tap(find.text(L10n.current.resCancelled));
    await t.pumpAndSettle();
    expect(line(), 0);
    await t.tap(find.text(L10n.current.resCompleted));
    await t.pumpAndSettle();
    expect(line(), 0);
    expect(t.getRect(find.byType(RideSilverCard).first).top, 194);
  });
}
