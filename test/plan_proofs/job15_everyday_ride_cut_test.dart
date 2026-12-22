import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/feature_flags/feature_flags.dart';
import 'package:movera_rider/features/ride_selection/application/ride_catalog_controller.dart';
import 'package:movera_rider/features/ride_selection/application/ride_selection_controller.dart';
import 'package:movera_rider/features/ride_selection/data/ride_catalog_cache.dart';
import 'package:movera_rider/features/ride_selection/presentation/select_ride.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ride_selection/choose_ride_v38_harness.dart';
import '../ride_selection/r5/r5_harness.dart';
import '../ride_selection/real_fonts.dart';

/// Choose a ride as [pumpV38], with the server's own line "Everyday ride".
Future<void> _pump(WidgetTester tester) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  tester.view.physicalSize = const Size(402, 874);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 62, bottom: 34);
  tester.view.viewPadding = const FakeViewPadding(top: 62, bottom: 34);
  addTearDown(tester.view.reset);
  final selection = RideSelectionController(
    catalog: RideCatalogController(
      api: ApiClient(
        client: MockClient(
          (request) async => request.url.path.endsWith('/ride-types')
              ? http.Response(
                  jsonEncode({
                    'rideTypes': [
                      for (final id in ['economy', 'comfort', 'xl'])
                        {
                          'id': id,
                          'name': id == 'economy' ? 'Movera' : id,
                          'description': 'Everyday ride',
                          'price': 259,
                        },
                    ],
                  }),
                  200,
                )
              : http.Response('{"code":"X"}', 500),
        ),
      ),
      cache: MemoryRideCatalogCache(),
    ),
    quotes: R5Quotes(fallbackEta: 1, tripSeconds: 600),
    flags: FeatureFlags(),
  );
  addTearDown(selection.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      key: v38Shot,
      child: MoveraScreenUtilInit(
        builder: (_, _) => MaterialApp(
          home: SelectRide(
            pickupAddress: 'Pickup 1',
            destinationAddress: 'Destination 2',
            pickupPosition: const LatLng(59.2390, 17.8440),
            destinationPosition: const LatLng(59.2390, 17.8540),
            selection: selection,
          ),
        ),
      ),
    ),
  );
  await v38Frames(tester, 30);
}

/// Plan job 15 (B14): the grey line under the chosen ride, above the
/// RECOMMENDED badge, at 402 x 874 and 3 px per point as on the phone.
/// The letters drawn on the screen are compared with the same letters
/// drawn with room below them. Real Inter, not the test font.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const ratio = 3.0;

  /// The last pixel row with grey ink in [area], counted from its top.
  Future<int> lastInk(ui.Image image, Rect area) async {
    final data = (await image.toByteData())!;
    var last = -1;
    final top = (area.top * ratio).round();
    final bottom = (area.bottom * ratio).round();
    for (var y = top; y < bottom; y++) {
      for (
        var x = (area.left * ratio).round();
        x < (area.right * ratio).round();
        x++
      ) {
        if (data.getUint8((y * image.width + x) * 4) < 200) {
          last = y - top;
          break;
        }
      }
    }
    return last;
  }

  testWidgets('the line above RECOMMENDED is drawn whole', (tester) async {
    await _pump(tester);
    await v38JumpTo(tester, 'full');
    final note = find.byKey(const ValueKey('select-ride-note-economy'));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: note.first, matching: find.byType(RichText)),
    );
    final rect = tester.getRect(note.first);
    final text = paragraph.text.toPlainText();
    final badge = tester.getRect(
      find.byKey(const ValueKey('select-ride-badge-economy')).first,
    );
    // From the line's top down to the badge's pill (nothing else is drawn).
    final area = Rect.fromLTRB(rect.left, rect.top, rect.right, badge.top + 5);

    final (onScreen, whole) = (await tester.runAsync(() async {
      final screen =
          await (v38Shot.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: ratio);
      final a = await lastInk(screen, area);
      // The same span on a tall white page.
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(ratio)
        ..drawColor(Colors.white, BlendMode.src);
      TextPainter(text: paragraph.text, textDirection: TextDirection.ltr)
        ..layout()
        ..paint(canvas, Offset.zero);
      final size = Size(rect.width, 40);
      final page = await recorder.endRecording().toImage(
        (size.width * ratio).ceil(),
        (size.height * ratio).ceil(),
      );
      final b = await lastInk(page, Offset.zero & size);
      return (a, b);
    }))!;
    debugPrint(
      'B14 "$text" rect=$rect badge=$badge style=${paragraph.text.style} '
      'last ink row on screen=$onScreen, whole=$whole (px at 3x)',
    );
    await v38Close(tester);
    expect(whole, greaterThan(20), reason: 'set-up: letters were drawn');
    expect(
      onScreen,
      greaterThanOrEqualTo(whole),
      reason: 'the bottom of the letters is cut (pixel rows at 3x)',
    );
  });
}
