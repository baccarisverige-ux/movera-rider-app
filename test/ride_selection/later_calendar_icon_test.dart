// Plan job 12 (owner 2026-12-22, job-12-approved-five-places.png): the new
// "book later" calendar in its five places, with its size and place.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/shared/rider_look/rider_drawing.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/features/home/presentation/widgets/home_design.dart';
import 'package:movera_rider/features/home/presentation/widgets/places_popup.dart';
import 'package:movera_rider/features/home/presentation/widgets/where_to_card.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';
import 'package:movera_rider/shared/widgets/later_calendar_icon.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/rider_look/rider_plain_sheet.dart';

import 'choose_ride_v38_harness.dart';
import 'real_fonts.dart';

import '../rider_look/find_drawing.dart';

final _icon = find.byType(LaterCalendarIcon);

/// Saves [area] of the screen for the owner when PROMO_SHOTS is set.
Future<void> _shot(WidgetTester t, String name, Rect area) async {
  final dir = Platform.environment['PROMO_SHOTS'];
  if (dir == null) return;
  await t.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await t.pump();
  await t.runAsync(() async {
    final layer =
        (v38Shot.currentContext!.findRenderObject()! as RenderRepaintBoundary)
                // ignore: invalid_use_of_protected_member
                .layer!
            as OffsetLayer;
    final image = await layer.toImage(area, pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(402, 874);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    RepaintBoundary(
      key: v38Shot,
      child: MoveraScreenUtilInit(
        builder: (_, _) =>
            MaterialApp(debugShowCheckedModeBanner: false, home: home),
      ),
    ),
  );
  await v38Frames(t, 5);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('1 and 3: the ride screen button (22) and "Book for later" '
      '(20, its text beside it where it was)', (t) async {
    await pumpV38(t);
    final button = t.getRect(
      find.byKey(const ValueKey('select-ride-book-later')),
    );
    expect(
      t.getRect(_icon),
      Rect.fromCenter(center: button.center, width: 22, height: 22),
    );
    await _shot(t, 'icon-1-ride-screen', const Rect.fromLTRB(0, 690, 402, 874));
    await t.tap(find.byKey(const ValueKey('select-ride-book-later')));
    await v38Frames(t, 8);
    final inSheet = _icon.last;
    expect(t.widget<LaterCalendarIcon>(inSheet).size, 20);
    final bolt = t.getRect(
      find
          .ancestor(
            of: findDrawing(RiderDrawing.bolt.asset),
            matching: find.byType(RiderIconSpot),
          )
          .last,
    );
    expect(t.getRect(inSheet).left, bolt.left);
    expect(t.getRect(inSheet).width, bolt.width, reason: 'texts stay in line');
    await _shot(
      t,
      'icon-3-now-or-later',
      const Rect.fromLTRB(0, 580, 402, 874),
    );
    await v38Close(t);
  });

  testWidgets('2: Home "Later": the calendar with its word, in the '
      'middle of the box', (t) async {
    await _pump(
      t,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: WhereToCard(
            destinationAddress: null,
            onDestinationTap: () {},
            onOpenSchedule: () {},
          ),
        ),
      ),
    );
    // The new rider design (owner 2027-01-02): one red calendar with the
    // word in it, in place of the small icon and the word beside it.
    final later = find.byType(HomeCalendar);
    expect(_icon, findsNothing);
    expect(t.widget<HomeCalendar>(later).word, 'Later');
    final icon = t.getRect(later);
    final box = t.getRect(find.byType(WhereToCard));
    expect(icon.size, const Size(31, 31));
    expect(icon.center.dy, closeTo(box.center.dy, 1));
    expect(box.right - icon.right, closeTo(18, 0.01));
    await _shot(t, 'icon-2-home', const Rect.fromLTRB(0, 0, 402, 110));
  });

  testWidgets('4: the date row (20)', (t) async {
    await _pump(
      t,
      ScheduleDateTimeSelector(
        body: const SizedBox.shrink(),
        onConfirm: () {},
        now: () => DateTime(2026, 12, 22, 8),
      ),
    );
    final icon = t.getRect(_icon);
    final clock = t.getRect(find.byType(RiderSmallDrawing).first);
    expect(icon.size, const Size(20, 20));
    expect(icon.left, clock.left);
    await _shot(
      t,
      'icon-4-date',
      Rect.fromLTRB(0, icon.top - 40, 402, clock.bottom + 40),
    );
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('5: "Later" in the places pop-up: the red calendar of Home', (
    t,
  ) async {
    await _pump(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => unawaited(
              PlacesPopup.open(context, places: const [], recent: const []),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await v38Frames(t, 10);
    // New rider design (owner 2027-01-02): the search box of Home itself.
    expect(_icon, findsNothing);
    final later = find.byKey(const ValueKey('places-popup-later'));
    final calendar = find.descendant(
      of: later,
      matching: find.byType(HomeCalendar),
    );
    expect(calendar, findsOneWidget);
    final icon = t.getRect(calendar);
    expect(
      icon.center.dy,
      closeTo(t.getRect(find.byType(WhereToCard)).center.dy, 1.5),
    );
    await _shot(
      t,
      'icon-5-pop-up',
      Rect.fromLTRB(0, icon.top - 40, 402, icon.bottom + 40),
    );
  });
}
