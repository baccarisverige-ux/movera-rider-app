// L-SEARCH-LARGE-CUTS (JOBS-2026-12-23 G; session C's M4 scan): the
// searching screen at large text. The saved-places card's title, the
// meeting place line and the Safety Kit button's name are whole (no "…"),
// and the headline is not cut by the sheet's edge, in English, Swedish and
// French, at text 1.6, 2.0 and 3.12, on the three phones. The sheet is
// swiped up step by step so each text is looked at where it can be read.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import '../ride_selection/real_fonts.dart';
import 'large_text_audit.dart';
import 'large_text_screens.dart';

/// The texts of the job: the headline, the saved-places card title, the
/// meeting place line and the Safety Kit button, in the three languages.
final _watched = RegExp(
  r'^(Finding your driver|Letar efter din förare|Nous recherchons'
  r'|Save your places|Spara dina platser|Enregistrez vos adresses'
  r'|Meet at |Mötesplats|Rendez-vous'
  r'|Safety Kit$|Säkerhetskit$|Outils de sécurité$)',
);

/// The watched texts on the screen now, and those of them that are cut.
(Set<String>, Map<String, String>) _look(WidgetTester t) {
  final view = t.view;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final shown = <String>{};
  for (final e in find.byType(RichText).evaluate()) {
    final box = e.renderObject;
    if (box is! RenderParagraph || !box.hasSize) continue;
    final text = box.text.toPlainText(includePlaceholders: false).trim();
    if (!_watched.hasMatch(text)) continue;
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    if (rect.overlaps(screen)) shown.add(text);
  }
  final cut = <String, String>{
    for (final f in textFaults(t))
      if (_watched.hasMatch(f.text) && f.kind != 'split') f.text: f.kind,
  };
  return (shown, cut);
}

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

  for (final text in const [1.6, 2.0, 3.12]) {
    testWidgets('4-searching: the watched texts are whole at text $text', (
      t,
    ) async {
      final faults = <String>[];
      try {
        for (final language in const ['en', 'sv', 'fr']) {
          for (final phone in phones) {
            debugDefaultTargetPlatformOverride = TargetPlatform.linux;
            final where = '$language ${phone.$1.width.round()}';
            // "…" is wrong wherever the sheet stands; a text cut by an edge
            // must be whole at least once while the sheet goes up.
            final seen = <String>{};
            final whole = <String>{};
            final dots = <String>{};
            void look() {
              final (shown, cut) = _look(t);
              seen.addAll(shown);
              for (final s in shown) {
                if (!cut.containsKey(s)) whole.add(s);
              }
              cut.forEach((s, kind) {
                if (kind == 'dots') dots.add(s);
              });
            }

            await collectFlutterErrors(() async {
              await largeTextScreens['4-searching']!(t, phone, text, language);
              await swipeUntil(t, () {
                look();
                return false;
              });
            });
            await collectFlutterErrors(() => leaveScreen(t));
            t.takeException();
            for (final s in dots) {
              faults.add('$where: dots "$s"');
            }
            for (final s in seen.difference(whole).difference(dots)) {
              faults.add('$where: never whole "$s"');
            }
          }
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}
