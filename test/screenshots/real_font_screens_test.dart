// Owner screenshots (TestFlight 92 round): Choose a ride at 402 x 874 with
// the real fonts (Inter / Poppins / Urbanist), at the low, middle and high
// stops; the built-in catalog (names, notes, badges), a 6 min pickup and a
// 20 min trip, the clock pinned to 12:33. Written to real_font/ with
// --update-goldens and compared otherwise.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/contracts/server_clock.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'top_bar_video_test.dart' show visibleCard;
import '../ride_selection/v38/v38_kit.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() => debugDisableShadows = true);

  lowRideSequence();
  noTimeAndProfile();
  fullAddressTopBar();

  for (final stop in const ['low', 'middle', 'full', 'business']) {
    final name = stop == 'full' ? 'high' : stop;
    testWidgets('real-font screenshot 402x874 $name', (tester) async {
      debugDisableShadows = false;
      final now = DateTime.now();
      var pinned = DateTime(now.year, now.month, now.day, 12, 33, 10);
      // Never a server clock ahead of the phone: before 12:33 local the
      // quotes (which expire 5 min after the phone's now) read as expired by
      // the server clock and the rows show no price; use yesterday's 12:33.
      if (pinned.isAfter(now)) {
        pinned = pinned.subtract(const Duration(days: 1));
      }
      ServerClock.observeDateHeader(
        HttpDate.format(pinned.toUtc()),
        receivedAt: now,
      );
      addTearDown(ServerClock.reset);
      await pumpV38(
        tester,
        // final-set-v2.png's addresses.
        pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
        destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      if (name == 'business') {
        await _switchToBusiness(tester);
      }
      await v38JumpTo(tester, stop == 'business' ? 'middle' : stop);
      await precacheShownImages(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byKey(v38Shot),
        matchesGoldenFile('real_font/choose_ride_402x874_$name.png'),
      );
      await v38Close(tester);
      debugDisableShadows = true;
    });
  }
}

/// Owner: select a ride low in the list (the 5th), close the sheet: LOW
/// shows THAT ride on the pay line; open again: it stays framed in view.
/// Also writes the screenshot sequence (5th ride → LOW → MIDDLE).
void lowRideSequence() {
  testWidgets('select_low_ride_then_close_shows_selected_on_pay_line, '
      'then_open_keeps_selected_in_view', (tester) async {
    debugDisableShadows = false;
    final now = DateTime.now();
    ServerClock.observeDateHeader(
      HttpDate.format(
        DateTime(now.year, now.month, now.day, 12, 33, 10).toUtc(),
      ),
      receivedAt: now,
    );
    addTearDown(ServerClock.reset);
    final selection = await pumpV38(
      tester,
      // As the app opens it (full addresses, the "+" for a stop).
      pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
      destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
      onAddStop: () {},
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    final handle = find.byKey(const ValueKey('select-ride-sheet-handle'));
    final pay = find.byKey(const ValueKey('select-ride-payment'));
    // Up to FULL, choose the 5th ride.
    await tester.drag(handle, const Offset(0, -400));
    await v38Frames(tester, 15);
    final ids = v38CardIds(tester);
    final fifth = ids[4];
    // Scroll it above the pay row to tap it, then the list back to its top
    // (the chosen ride below the view, as in the owner's swap video).
    final list = tester
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!
        .positions
        .last;
    list.jumpTo(220);
    await v38Frames(tester, 2);
    await tester.tap(v38ListTile(fifth));
    await v38Frames(tester, 40);
    expect(selection.selectedRideId, fifth);
    list.jumpTo(0);
    await v38Frames(tester, 10);
    await precacheShownImages(tester);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('real_font/seq_1_full_5th_chosen.png'),
    );
    // Close to LOW: the chosen 5th ride sits alone on the pay line.
    await tester.drag(handle, const Offset(0, 700));
    await v38Frames(tester, 20);
    // Owner (final): the chosen row itself, swapped onto the pay card (no
    // LOW card over the list), alone in view.
    final low = v38ListTile(fifth);
    expect(low, findsOneWidget);
    expect(v38RowsSeen(tester), [fifth]);
    // On the payment line (owner 2026-12-23, decision 197).
    expect(tester.getRect(low).bottom, closeTo(v38FrameLine(tester), 0.5));
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('real_font/seq_2_low_5th_on_pay_line.png'),
    );
    // Open to MIDDLE: the 5th ride is framed and in view.
    await tester.drag(handle, const Offset(0, -220));
    await v38Frames(tester, 20);
    // The card as the rider sees it (its row, moved by its swap).
    final card = visibleCard(tester, fifth);
    final title = tester
        .getRect(find.byKey(const ValueKey('select-ride-small-title')))
        .bottom;
    expect(card.top, greaterThanOrEqualTo(title - 0.5));
    expect(card.bottom, lessThanOrEqualTo(tester.getRect(pay).top + 0.5));
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('real_font/seq_3_middle_5th_in_view.png'),
    );
    await v38Close(tester);
    debugDisableShadows = true;
  });
}

/// Owner: a row with no time (no driver / busy) shows the circle, then
/// "min" (no "Busy" word); the Personal card is light grey, Business light
/// blue, switched by the person | briefcase switch (one shared value).
void noTimeAndProfile() {
  testWidgets('no-time row and Personal / Business screenshots', (
    tester,
  ) async {
    debugDisableShadows = false;
    await pumpV38(tester, quotes: R5Quotes());
    final row = find.byKey(const ValueKey('select-ride-tile-economy')).first;
    expect(
      find.descendant(
        of: row,
        matching: find.byKey(
          const ValueKey('select-ride-no-time-spinner-economy'),
        ),
      ),
      findsOneWidget,
    );
    expect(find.descendant(of: row, matching: find.text('Busy')), findsNothing);
    await precacheShownImages(tester);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('real_font/no_time_rows_personal.png'),
    );
    await _switchToBusiness(tester);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('real_font/business_selected.png'),
    );
    // Wallet & Payments shows the same choice (one shared value).
    await v38Close(tester);
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Inter'),
        home: const RepaintBoundary(
          key: ValueKey('wallet-shot'),
          child: WalletScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('wallet-shot')),
      matchesGoldenFile('real_font/wallet_business_selected.png'),
    );
    await v38Close(tester);
    debugDisableShadows = true;
  });
}

/// Owner: the top bar shows street + number + city, only the postcode
/// (and the map service's country) removed.
void fullAddressTopBar() {
  testWidgets('top bar: full address without postcode', (tester) async {
    debugDisableShadows = false;
    final now = DateTime.now();
    ServerClock.observeDateHeader(
      HttpDate.format(
        DateTime(now.year, now.month, now.day, 12, 33, 10).toUtc(),
      ),
      receivedAt: now,
    );
    addTearDown(ServerClock.reset);
    await pumpV38(
      tester,
      pickupAddress: 'Genetaleden 9, 151 32 Södertälje, Sweden',
      destinationAddress: 'Södra Förstadsgatan 12, 211 43 Malmö, Sweden',
      quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
    );
    final pickup = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('select-ride-top-bar-pickup-address')),
        matching: find.byType(Text),
      ),
    );
    expect(pickup.data, 'Genetaleden 9, Södertälje');
    final dropoff = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('select-ride-top-bar-dropoff-address')),
        matching: find.byType(Text),
      ),
    );
    expect(dropoff.data, 'Södra Förstadsgatan 12, Malmö');
    await precacheShownImages(tester);
    await expectLater(
      find.byKey(v38Shot),
      matchesGoldenFile('real_font/top_bar_full_address.png'),
    );
    await v38Close(tester);
    debugDisableShadows = true;
  });
}

/// Payment screens D-7 (deliberate update; was a tap on the row's Business
/// switch): the rider switches to Business on the Payment page — the pay
/// row (owner 2026-12-25: no longer its chip) opens it, "Paying as … Switch", close —
/// and the chip on Choose a ride reads the new profile.
Future<void> _switchToBusiness(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('select-ride-pay-name')));
  await v38Frames(tester, 10);
  await tester.tap(find.byKey(const ValueKey('paying-as-switch')));
  await v38Frames(tester, 6);
  await tester.tap(find.byKey(const ValueKey('payment-screen-close')));
  await v38Frames(tester, 10);
  expect(
    find.byKey(const ValueKey('ride-profile-chip-business')),
    findsOneWidget,
  );
}
