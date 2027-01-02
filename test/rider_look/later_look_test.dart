import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/active_ride/application/route_change_controller.dart';
import 'package:movera_rider/features/active_ride/presentation/route_change_sheet.dart';
import 'package:movera_rider/features/calls/domain/trip_call_session.dart';
import 'package:movera_rider/features/calls/presentation/call_screen.dart';
import 'package:movera_rider/features/content/presentation/content_gate.dart';
import 'package:movera_rider/features/finding_driver/presentation/share_location_sheet.dart';
import 'package:movera_rider/features/guest_booking/presentation/guest_rider_sheets.dart';
import 'package:movera_rider/features/ride_booking/domain/route_stop.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/schedule_ride.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../calls/in_app_call_test.dart' show FakeApi, FakeEngine;
import '../ride_selection/real_fonts.dart';
import 'look_page.dart';

/// The approved look of Plan your ride, When should we pick you up, New
/// route, Who is riding, Add someone, Share your location, the call page and
/// Update Movera to continue.
const _behind = Color(0xFF8A8A8A);

Widget _low(Widget child) => Scaffold(
  backgroundColor: _behind,
  body: Align(
    alignment: Alignment.bottomCenter,
    child: Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  ),
);

/// Opens a page over a grey ground, the way the app opens it.
Future<void> _over(
  WidgetTester tester,
  LookCase c,
  void Function(BuildContext) open,
) async {
  late BuildContext page;
  await pumpLook(
    tester,
    c,
    Scaffold(
      backgroundColor: _behind,
      body: Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
    ),
  );
  open(page);
  await tester.pumpAndSettle();
}

RouteChangeQuote _quote(double newPrice) => RouteChangeQuote(
  pickupAddress: 'Storgatan 1',
  pickupPoint: const GeoPoint(59.33, 18.06),
  destinationAddress: 'Odenplan',
  destinationPoint: const GeoPoint(59.3429, 18.0496),
  stops: const [
    RouteStop(address: 'Sergels torg', latitude: 59.332, longitude: 18.064),
  ],
  oldPriceKr: 123,
  newPriceKr: newPrice,
);

Future<void> _pay(WidgetTester tester, LookCase c, double price) async {
  await pumpLook(
    tester,
    c,
    _low(RouteChangeSheet(quote: _quote(price), paymentMethod: 'Card')),
  );
  await tester.tap(find.byKey(const ValueKey('route-change-confirm')));
  await tester.pumpAndSettle();
}

Future<TripCallSession> _call(
  WidgetTester tester,
  LookCase c, {
  bool fails = false,
}) async {
  final session = TripCallSession.outgoing(
    api: FakeApi()..startError = fails ? StateError('x') : null,
    engine: FakeEngine(),
    tripId: 't1',
    side: 'rider',
  );
  if (fails) await tester.runAsync(session.start);
  await pumpLook(tester, c, TripCallScreen(name: 'Anders', session: session));
  return session;
}

Future<void> _when(WidgetTester tester, LookCase c, {int year = 2026}) =>
    pumpLook(
      tester,
      c,
      Scaffold(
        body: ScheduleDateTimeSelector(
          body: const SizedBox(),
          onConfirm: () {},
          tripMinutes: 25,
          now: () => DateTime.utc(year, 12, 24, 12),
        ),
      ),
    );

final _pages = <String, Future<void> Function(WidgetTester, LookCase)>{
  'plan': (tester, c) async {
    await pumpLook(tester, c, const ScheduleRide());
    await tester.ensureVisible(find.text(L10n.current.addAStop));
    await tester.tap(find.text(L10n.current.addAStop));
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  },
  'when': (tester, c) => _when(tester, c),
  'when_date': (tester, c) async {
    // The calendar rings the phone's own today. December 2026 is over, so
    // no phone's today falls in it again and the ring never shows here.
    await _when(tester, c, year: 2026);
    final row = find.text(L10n.current.date);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
  },
  'when_time': (tester, c) async {
    await _when(tester, c);
    final row = find.text(L10n.current.time);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
  },
  'route': (tester, c) => pumpLook(
    tester,
    c,
    _low(RouteChangeSheet(quote: _quote(163), paymentMethod: 'Cash')),
  ),
  'route_pay': (tester, c) => _pay(tester, c, 163),
  'route_less': (tester, c) => _pay(tester, c, 100),
  'who': (tester, c) => _over(tester, c, showWhoIsRidingSheet),
  'someone': (tester, c) => _over(tester, c, showAddSomeoneSheet),
  'location': (tester, c) => _over(tester, c, showShareLocationSheet),
  // Owner 2026-12-24: the once-only question, for every ride.
  'location_always': (tester, c) =>
      _over(tester, c, (page) => askShareLocation(page, always: true)),
  'call': (tester, c) => _call(tester, c),
  'call_muted': (tester, c) async {
    await _call(tester, c);
    await tester.tap(find.byKey(const ValueKey('call-mute')));
    await tester.pumpAndSettle();
  },
  'call_failed': (tester, c) => _call(tester, c, fails: true),
  'update': (tester, c) => pumpLook(
    tester,
    c,
    Scaffold(
      body: UpdateRequiredScreen(
        onOpenStore: () {},
        onCallSos: () {},
        title: L10n.current.minVersionTitle,
      ),
    ),
  ),
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final MapEntry(key: page, value: open) in _pages.entries) {
    for (final c in lookCases) {
      testWidgets('picture: $page, ${c.name}', (tester) async {
        await open(tester, c);
        //RECTS
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byKey(lookShot),
          matchesGoldenFile('goldens/later_${page}_${c.name}.png'),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }

  testWidgets('no blue at the iPhone top over a map', (tester) async {
    await _pages['route']!(tester, lookCases.first);
    expect((await topColors(tester)).toSet(), {_behind});
    await _pages['location']!(tester, lookCases.first);
    // The page behind, dimmed by the sheet.
    expect((await topColors(tester)).toSet(), {const Color(0xFF646464)});
  });

  testWidgets('the blue pages are blue up to the iPhone edge', (tester) async {
    for (final page in ['plan', 'when', 'call', 'update']) {
      await _pages[page]!(tester, lookCases.first);
      final [edge, _, below] = await topColors(tester);
      expect(edge, RiderLook.sky, reason: page);
      expect(below.b, greaterThan(below.r), reason: '$page $below');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }
  });
}
