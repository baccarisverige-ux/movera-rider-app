// AIRPORT-TERMINAL (owner 2026-12-14): an Arlanda result, or a pickup at
// Arlanda, now asks for the terminal (the demo's airport list is read at
// /api/v1/rider/airports since the TestFlight 125 fix). Flows that pass an
// airport pick its terminal with this step, then go on as before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/airport/presentation/airport_terminal_page.dart';

/// Waits for the airport screen and confirms the terminal it offers.
Future<void> pickAirportTerminal(WidgetTester tester) async {
  final page = find.byType(AirportTerminalPage);
  for (var i = 0; i < 200 && page.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(page, findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('airport-confirm')));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(page, findsNothing);
}

/// For flows that are not about airports but may pass one (a return ride
/// picked up at Arlanda): confirms the terminal when the airport screen
/// opens within [wait], else does nothing.
Future<void> pickAirportTerminalIfAsked(
  WidgetTester tester, {
  Duration wait = const Duration(milliseconds: 800),
}) async {
  final page = find.byType(AirportTerminalPage);
  final steps = wait.inMilliseconds ~/ 100;
  for (var i = 0; i < steps && page.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (page.evaluate().isEmpty) return;
  await pickAirportTerminal(tester);
}
