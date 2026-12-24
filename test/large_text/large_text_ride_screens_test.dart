// L-RIDER-LARGE-TEXT-20 (row 999): the ride screens and Set pickup at text
// size 2.0 and 3.12 on the smallest phones. Nothing may run over its edge:
// no "overflowed" from Flutter on any screen, in any language.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/features/pickup/presentation/confirm_pickup_spot.dart';
import 'package:movera_rider/features/scheduled_rides/presentation/select_date_time.dart';

import 'large_text_screens.dart';

typedef _Screen =
    Future<void> Function(WidgetTester t, Phone p, double text, String l);

final Map<String, _Screen> _screens = {
  'book-later-time': (t, p, text, l) => pumpLargeTextScreen(
    t,
    ScheduleDateTimeSelector(
      body: const SizedBox.shrink(),
      now: () => DateTime(2026, 12, 24, 10, 5),
      onConfirm: () {},
    ),
    p,
    text,
    l,
  ),
  'set-pickup-spot': (t, p, text, l) => pumpLargeTextScreen(
    t,
    const ConfirmPickupSpot(
      initialPosition: LatLng(59.3293, 18.0686),
      initialAddress: 'Sergels torg 1, 111 57 Stockholm',
    ),
    p,
    text,
    l,
  ),
};

/// Every "overflowed" Flutter reports while [body] runs.
Future<List<String>> _overflows(
  WidgetTester t,
  Future<void> Function() body,
) async {
  final seen = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    final s = d.toString();
    if (s.contains('overflowed')) {
      if (const bool.fromEnvironment('WHERE')) {
        // ignore: avoid_print
        print('WHERE $s');
      }
      seen.add(d.exceptionAsString().split('\n').first);
    } else {
      old?.call(d);
    }
  };
  try {
    await body();
    await largeTextFrames(t);
  } finally {
    FlutterError.onError = old;
  }
  return seen;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final entry in _screens.entries) {
    for (final phone in phones.take(2)) {
      for (final text in const [2.0, 3.12]) {
        for (final l in const ['en', 'sv', 'fr']) {
          testWidgets(
            '${entry.key} ${phone.$1.width.round()} text $text $l: nothing runs over',
            (t) async {
              final seen = await _overflows(
                t,
                () => entry.value(t, phone, text, l),
              );
              expect(seen, isEmpty);
            },
          );
        }
      }
    }
  }
}
