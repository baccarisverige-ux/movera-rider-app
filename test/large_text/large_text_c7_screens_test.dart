import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../fixtures/fake_maps_platform.dart';
import '../responsive/responsive_harness.dart';
import '../ride_selection/pay_row_d7_harness.dart';
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';
import 'large_text_screens.dart';

/// Job C7 (b) and (e), 2026-12-22.
///
/// (b) On Confirm pickup, with the sheet up, the bags
/// choices ("No", "1–2", "3+") are whole and nothing overflows, at text
/// 1.0, 1.6, 2.0 and 3.12, on 320x568, 375x667 and 390x844, in English,
/// Swedish and French. Before, the 26 pt choices in a 32 pt track cut their
/// text from 2.0 and the row overflowed in French.
Finder _key(String value) => find.byWidgetPredicate(
  (w) => w.key is ValueKey && (w.key! as ValueKey).value == value,
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues({});
    FindingDriverController.active = null;
    AppScope.instance.ride
      ..rideId = null
      ..suppressRestore = false
      ..restoreFromBackend(RideStatus.idle);
  });
  tearDown(() => CustomGoogleMap.debugWaitForMaps = true);

  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('2-confirm-pickup: bags choices whole at text $text', (
      t,
    ) async {
      final faults = <String>[];
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final phone in phones) {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            final where = '$language ${phone.$1.width.round()}';
            final errors = await collectFlutterErrors(() async {
              await largeTextScreens['2-confirm-pickup']!(
                t,
                phone,
                text,
                language,
              );
              // The sheet up (a tap on its handle), where the bags show.
              await t.tap(_key('set-pickup-handle'), warnIfMissed: false);
              for (var frame = 0; frame < 40; frame++) {
                await t.pump(const Duration(milliseconds: 16));
              }
              for (var i = 0; i < 3; i++) {
                final choice = _key('set-pickup-bags-$i');
                final seen = await swipeUntil(
                  t,
                  () =>
                      choice.evaluate().isNotEmpty &&
                      faultsIn(t, choice).isEmpty &&
                      controlFault(t, choice) == null,
                );
                if (!seen) {
                  final why = choice.evaluate().isEmpty
                      ? 'not there'
                      : [
                          controlFault(t, choice),
                          ...faultsIn(t, choice),
                        ].whereType<Object>().join(', ');
                  faults.add('$where bags $i: $why');
                }
              }
            });
            for (final e in errors) {
              faults.add('$where: ${e.split('\n').first}');
            }
            await collectFlutterErrors(() => leaveScreen(t));
            t.takeException();
          }
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  // (e) The reader (17:50): on 320 x 568 at 3.12 with a Visa the pay row
  // hid the chosen ride's minutes. With the sheet low as it opens, the
  // chosen ride's name, its price and its minutes are whole and in view.
  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('1-choose-ride: chosen ride, price and minutes in view on 320 '
        'at text $text', (t) async {
      final faults = <String>[];
      final phone = phones.first;
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final state in const [
            PayRowState.applePay,
            PayRowState.visaBusiness,
          ]) {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            final where = '$language ${state.name}';
            final errors = await collectFlutterErrors(() async {
              await pumpPayRow(
                t,
                state,
                size: phone.$1,
                top: phone.$2,
                bottom: phone.$3,
                textScale: text,
                language: language,
              );
              for (final (what, finder) in [
                ('chosen ride', find.text('Movera')),
                ('its price', find.textContaining('259,00')),
                ('its minutes', _key('select-ride-minutes-economy')),
              ]) {
                if (finder.evaluate().isEmpty) {
                  faults.add('$where $what: not there');
                  continue;
                }
                final fault = controlFault(t, finder.first);
                if (fault != null) faults.add('$where $what: $fault');
                for (final f in faultsIn(t, finder.first)) {
                  faults.add('$where $what: $f');
                }
              }
            });
            for (final e in errors) {
              faults.add('$where: ${e.split('\n').first}');
            }
            await collectFlutterErrors(() => leaveScreen(t));
            t.takeException();
          }
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  // The sort chips (session A 18:45 named their words "Snabbast",
  // "Rekommenderad", "Le plus rapide"): each 36 pt chip holds its whole
  // word at 2.0 and 3.12, never "…" and never cut; the chip may grow.
  for (final text in const [1.0, 1.6, 2.0, 3.12]) {
    testWidgets('1-choose-ride: sort chips whole on 320 at text $text', (
      t,
    ) async {
      final faults = <String>[];
      final phone = phones.first;
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          debugDefaultTargetPlatformOverride = TargetPlatform.linux;
          final errors = await collectFlutterErrors(() async {
            await largeTextScreens['1-choose-ride']!(t, phone, text, language);
            for (final sort in const ['recommended', 'fastest']) {
              final chip = _key('select-ride-sort-$sort');
              final where = '$language $sort';
              final seen = await swipeUntil(t, () {
                if (chip.evaluate().isEmpty) return false;
                final label = find.descendant(
                  of: chip,
                  matching: find.byType(RichText),
                );
                final box = t.getRect(chip);
                final line = t.getRect(label.first);
                final paragraph = t.renderObject<RenderParagraph>(label.first);
                return !paragraph.didExceedMaxLines &&
                    line.top >= box.top - 0.5 &&
                    line.bottom <= box.bottom + 0.5 &&
                    line.height >= paragraph.textSize.height - 0.5;
              });
              if (!seen) faults.add('$where: never whole');
            }
          });
          for (final e in errors) {
            faults.add('$language: ${e.split('\n').first}');
          }
          await collectFlutterErrors(() => leaveScreen(t));
          t.takeException();
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
