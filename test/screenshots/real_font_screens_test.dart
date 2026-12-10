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
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;
import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  tearDown(() => debugDisableShadows = true);

  for (final stop in const ['low', 'middle', 'full']) {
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
        quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
      );
      await v38JumpTo(tester, stop);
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
