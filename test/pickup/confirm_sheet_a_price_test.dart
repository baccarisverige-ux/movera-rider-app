// Review 2026-12-12 (793-PRICE): the confirm sheet (Option A) shows no
// price while it is the one the rider chose on Choose your ride. When the
// pin's new quote differs, the new price goes on Confirm, "Confirm pickup ·
// 231 kr" (owner 2026-12-13, design A: no decimals for a whole amount; the
// price is never cut, the words give way at large text), with the sheet
// down as well as up, and a screen reader says it once. While the price is being updated
// Confirm does nothing; when the update fails the sheet says so (Try
// again) and Confirm waits for a fresh price. Booking sends the total and
// quote shown. The bag buttons are 44 pt tap targets.
//
// Screenshots (new price, sheet down and up) are opt-in (Poppins is not
// bundled):
//   POPPINS=<dir with Poppins_400Regular.ttf ...> flutter test \
//     --update-goldens test/pickup/confirm_sheet_a_price_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:movera_rider/core/location/app_geocoding.dart';
import 'package:movera_rider/features/pickup/presentation/set_pickup_page.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';

import '../ride_selection/choose_ride_v38_step0_goldens_test.dart'
    show precacheShownImages;

class _SilentGeocoder extends AppGeocoding {
  @override
  Future<String?> reverseGeocodeAddress(double latitude, double longitude) =>
      Completer<String?>().future;
}

class _MapStandIn extends CustomPainter {
  const _MapStandIn();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFECEEEF),
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    canvas
      ..drawLine(Offset(-20, h * 0.18), Offset(w + 20, h * 0.30), road)
      ..drawLine(Offset(w * 0.30, -20), Offset(w * 0.42, h), road)
      ..drawLine(Offset(-20, h * 0.46), Offset(w + 20, h * 0.40), road);
  }

  @override
  bool shouldRepaint(_MapStandIn oldDelegate) => false;
}

final String? _poppins = Platform.environment['POPPINS'];

Future<void> _fonts() async {
  final flutterRoot = File(
    Platform.resolvedExecutable,
  ).parent.parent.parent.parent.parent.parent.path;
  ByteData bytes(String path) =>
      ByteData.sublistView(File(path).readAsBytesSync());
  for (final (name, file) in [
    ('Poppins_regular', '400Regular'),
    ('Poppins_500', '500Medium'),
    ('Poppins_600', '600SemiBold'),
    ('Poppins_700', '700Bold'),
  ]) {
    await (FontLoader(
      name,
    )..addFont(Future.value(bytes('$_poppins/Poppins_$file.ttf')))).load();
  }
  await (FontLoader('MaterialIcons')..addFont(
        Future.value(
          bytes(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ),
      ))
      .load();
}

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

const _chosen = SetPickupFare(totalKr: 226, quoteId: 'q-chosen');

/// The screen as Choose your ride opens it; [booked] gets what Confirm
/// hands back.
Future<void> _open(
  WidgetTester tester, {
  required Future<SetPickupFare?> Function(LatLng pin) onRequote,
  void Function(SetPickupResult? result)? booked,
  double scale = 1,
  Size size = const Size(402, 874),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  CustomGoogleMap.debugStandIn = (_) =>
      const CustomPaint(painter: _MapStandIn(), child: SizedBox.expand());
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final result = await SetPickupPage.open(
                context,
                initialPosition: const LatLng(59.3326, 18.0649),
                initialAddress: 'Drottninggatan 1',
                destinationAddress: 'Odenplan',
                destinationPosition: const LatLng(59.3429, 18.0496),
                ride: const SetPickupRide(
                  rideId: 'movera',
                  name: 'Movera',
                  image: 'movera',
                  seats: 4,
                  etaMin: 5,
                  tripMinutes: 12,
                  pickupMinutes: 5,
                ),
                fare: _chosen,
                payment: const SetPickupPayment(
                  brand: 'cash',
                  name: 'Cash',
                  detail: '',
                ),
                brandMark: (_) => const Icon(Icons.credit_card_rounded),
                onChangePayment: () async => null,
                onRequote: onRequote,
                showChangeCategory: true,
                geocoding: _SilentGeocoder(),
              );
              booked?.call(result);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(find.byKey(const ValueKey('set-pickup-confirm')), findsOneWidget);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 9));
  debugDefaultTargetPlatformOverride = null;
  CustomGoogleMap.debugStandIn = null;
}

/// The rider drags the map: it moves, then rests ([rest] = false leaves it
/// moving).
Future<void> _movePin(
  WidgetTester tester, {
  double north = 0.004,
  bool rest = true,
}) async {
  final map = tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
  map.onCameraMoveStarted!();
  map.onCameraMove!(
    CameraPosition(target: LatLng(59.3326 + north, 18.0649), zoom: 16),
  );
  if (rest) map.onCameraIdle!();
  await tester.pump();
}

/// Taps Confirm and lets it finish (the address lookup it waits for never
/// answers here: Confirm waits [SetPickupPage.confirmWait] for it).
Future<void> _tapConfirm(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey('set-pickup-confirm')),
    warnIfMissed: false,
  );
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('set-pickup-handle')));
  await _frames(tester, 40);
}

FilledButton _confirmButton(WidgetTester tester) => tester.widget<FilledButton>(
  find.byKey(const ValueKey('set-pickup-confirm')),
);

/// On screen, not faded out and not covered (a tap there reaches it).
bool _visible(WidgetTester tester, Finder finder) {
  if (finder.evaluate().length != 1) return false;
  final faded = tester
      .widgetList<FadeTransition>(
        find.ancestor(of: finder, matching: find.byType(FadeTransition)),
      )
      .any((f) => f.opacity.value < 0.5);
  if (faded) return false;
  final rect = tester.getRect(finder);
  final screen = Offset.zero & tester.view.physicalSize;
  if (!screen.contains(rect.center)) return false;
  final hits = tester.hitTestOnBinding(rect.center);
  final box = tester.renderObject(finder);
  return hits.path.any((entry) => entry.target == box) ||
      hits.path.any(
        (entry) =>
            entry.target is RenderObject &&
            _isDescendant(entry.target as RenderObject, box),
      );
}

bool _isDescendant(RenderObject node, RenderObject ancestor) {
  RenderObject? current = node;
  while (current != null) {
    if (current == ancestor) return true;
    current = current.parent;
  }
  return false;
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_poppins != null) await _fonts();
  });
  setUp(() {
    L10n.use('en');
    SetPickupPage.optionA = true;
  });
  tearDown(() => L10n.use('en'));

  testWidgets('same price after the pin moves: no price on Confirm, it books '
      'the new quote', (tester) async {
    SetPickupResult? result;
    await _open(
      tester,
      onRequote: (_) async =>
          const SetPickupFare(totalKr: 226, quoteId: 'q-same'),
      booked: (r) => result = r,
    );
    expect(
      find.byKey(const ValueKey('set-pickup-confirm-price')),
      findsNothing,
    );
    await _movePin(tester);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('set-pickup-confirm-price')),
      findsNothing,
    );
    expect(_text(tester, 'set-pickup-confirm-label'), 'Confirm pickup');
    expect(find.byKey(const ValueKey('set-pickup-price-failed')), findsNothing);
    expect(find.textContaining('226'), findsNothing, reason: 'no price');
    expect(_confirmButton(tester).onPressed, isNotNull);
    await _tapConfirm(tester);
    expect(result, isNotNull);
    expect(result!.fareTotalKr, 226);
    expect(result!.fareQuoteId, 'q-same');
    await _close(tester);
  });

  const words = {
    'en': 'Confirm pickup',
    'sv': 'Bekräfta upphämtning',
    'fr': 'Confirmer la prise en charge',
  };
  for (final language in words.keys) {
    for (final (what, total, shown) in [
      ('higher', 251.0, '251 kr'),
      ('lower', 201.0, '201 kr'),
      ('with öre', 1234.5, '1 234,50 kr'),
    ]) {
      testWidgets('$what price in $language: "${words[language]} · $shown" '
          'on Confirm', (tester) async {
        L10n.use(language);
        // Wide: the test font's square glyphs need room for the full words
        // (the narrow case is below).
        await _open(
          tester,
          size: const Size(900, 874),
          onRequote: (_) async => SetPickupFare(totalKr: total, quoteId: 'q2'),
        );
        await _movePin(tester);
        await tester.pump();
        expect(_text(tester, 'set-pickup-confirm-words'), words[language]);
        expect(_text(tester, 'set-pickup-confirm-price'), ' · $shown');
        // The amount the rider chose is not shown any more (design A).
        expect(find.textContaining('226'), findsNothing);
        expect(_confirmButton(tester).onPressed, isNotNull);
        await _close(tester);
      });
    }
  }

  for (final (total, currency, shown) in [
    (8.0, 'EUR', '8 €'),
    (7.41, 'EUR', '7,41 €'),
    (5.0, 'TND', '5 DT'),
    (5.25, 'TND', '5.250 DT'),
  ]) {
    testWidgets('the button price in $currency: $shown', (tester) async {
      await _open(
        tester,
        onRequote: (_) async =>
            SetPickupFare(totalKr: total, currency: currency),
      );
      await _movePin(tester);
      await tester.pump();
      expect(_text(tester, 'set-pickup-confirm-price'), ' · $shown');
      await _close(tester);
    });
  }

  testWidgets('a discount or wallet change that alters what is paid is a new '
      'price too', (tester) async {
    await _open(
      tester,
      onRequote: (_) async =>
          const SetPickupFare(totalKr: 206, discountKr: 20, quoteId: 'q2'),
    );
    await _movePin(tester);
    await tester.pump();
    expect(_text(tester, 'set-pickup-confirm-price'), ' · 206 kr');
    await _close(tester);
  });

  testWidgets('the new price on Confirm shows with the sheet down and up', (
    tester,
  ) async {
    await _open(
      tester,
      onRequote: (_) async => const SetPickupFare(totalKr: 251),
    );
    await _movePin(tester);
    await tester.pump();
    final price = find.byKey(const ValueKey('set-pickup-confirm-price'));
    expect(_visible(tester, price), isTrue, reason: 'sheet down');
    await _openSheet(tester);
    expect(_visible(tester, price), isTrue, reason: 'sheet up');
    await _close(tester);
  });

  const short = {'en': 'Confirm', 'sv': 'Bekräfta', 'fr': 'Confirmer'};
  for (final language in short.keys) {
    testWidgets('320 wide, text x1.3, long price in $language: the shorter '
        'word, the whole price, no ellipsis', (tester) async {
      L10n.use(language);
      await _open(
        tester,
        size: const Size(320, 568),
        scale: 1.3,
        onRequote: (_) async => const SetPickupFare(totalKr: 1234.5),
      );
      await _movePin(tester);
      await tester.pump();
      expect(_text(tester, 'set-pickup-confirm-words'), short[language]);
      expect(_text(tester, 'set-pickup-confirm-price'), ' · 1 234,50 kr');
      for (final key in [
        'set-pickup-confirm-words',
        'set-pickup-confirm-price',
      ]) {
        final text = tester.widget<Text>(find.byKey(ValueKey(key)));
        expect(text.overflow, isNot(TextOverflow.ellipsis), reason: key);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(RichText),
          ),
        );
        expect(paragraph.didExceedMaxLines, isFalse, reason: key);
      }
      final button = tester.getRect(
        find.byKey(const ValueKey('set-pickup-confirm')),
      );
      final line = tester.getRect(
        find.byKey(const ValueKey('set-pickup-confirm-label')),
      );
      expect(line.left, greaterThanOrEqualTo(button.left));
      expect(line.right, lessThanOrEqualTo(button.right));
      expect(tester.takeException(), isNull);
      await _close(tester);
    });
  }

  testWidgets('a screen reader says the new price once', (tester) async {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility,
      (message) async {
        final data = (message as Map)['data'] as Map?;
        if (data?['message'] case final String text) said.add(text);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          ),
    );
    await _open(
      tester,
      onRequote: (_) async => const SetPickupFare(totalKr: 251),
    );
    await _movePin(tester);
    await tester.pump();
    // The same new price again (another small move): not said again.
    await _movePin(tester, north: 0.008);
    await tester.pump();
    final told = said.where((s) => s.contains('New price')).toList();
    expect(told, ['New price 251 kr']);
    await _close(tester);
  });

  for (final language in words.keys) {
    testWidgets('PICKUP-LOCK kept in $language: the first price again after '
        'a move, Confirm stays "${words[language]}"', (tester) async {
      L10n.use(language);
      await _open(
        tester,
        size: const Size(900, 874),
        onRequote: (_) async =>
            const SetPickupFare(totalKr: 226, quoteId: 'q-kept'),
      );
      await _movePin(tester);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('set-pickup-confirm-price')),
        findsNothing,
      );
      expect(_text(tester, 'set-pickup-confirm-label'), words[language]);
      await _close(tester);
    });
  }

  testWidgets('PICKUP-LOCK: once Confirm showed a price it keeps showing '
      'what the rider pays, also back at the first price (announced)', (
    tester,
  ) async {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility,
      (message) async {
        final data = (message as Map)['data'] as Map?;
        if (data?['message'] case final String text) said.add(text);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          ),
    );
    var answer = 251.0;
    SetPickupResult? result;
    await _open(
      tester,
      onRequote: (_) async =>
          SetPickupFare(totalKr: answer, quoteId: 'q$answer'),
      booked: (r) => result = r,
    );
    await _movePin(tester);
    await tester.pump();
    expect(_text(tester, 'set-pickup-confirm-price'), ' · 251 kr');
    answer = 226; // e.g. priceLock kept at the first price
    await _movePin(tester, north: 0.006);
    await tester.pump();
    expect(_text(tester, 'set-pickup-confirm-price'), ' · 226 kr');
    expect(said.where((s) => s.startsWith('New price')), [
      'New price 251 kr',
      'New price 226 kr',
    ]);
    await _tapConfirm(tester);
    expect(result!.fareTotalKr, 226);
    await _close(tester);
  });

  testWidgets('while the price is being updated Confirm does nothing', (
    tester,
  ) async {
    SetPickupResult? result;
    var returned = false;
    final answer = Completer<SetPickupFare?>();
    await _open(
      tester,
      onRequote: (_) => answer.future,
      booked: (r) {
        returned = true;
        result = r;
      },
    );
    await _movePin(tester);
    expect(_confirmButton(tester).onPressed, isNull);
    expect(_text(tester, 'set-pickup-confirm-label'), 'Updating price…');
    await _tapConfirm(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(returned, isFalse, reason: 'no booking at an unknown price');
    answer.complete(const SetPickupFare(totalKr: 251, quoteId: 'q2'));
    await tester.pump();
    await tester.pump();
    expect(_confirmButton(tester).onPressed, isNotNull);
    expect(
      find.byKey(const ValueKey('set-pickup-confirm-price')),
      findsOneWidget,
    );
    await _tapConfirm(tester);
    expect(returned, isTrue);
    expect(result!.fareTotalKr, 251);
    expect(result!.fareQuoteId, 'q2');
    await _close(tester);
  });

  testWidgets('Confirm tapped while the pin still moves books only a price '
      'the rider saw', (tester) async {
    SetPickupResult? result;
    var returned = false;
    await _open(
      tester,
      onRequote: (_) async => const SetPickupFare(totalKr: 251, quoteId: 'q2'),
      booked: (r) {
        returned = true;
        result = r;
      },
    );
    await _movePin(tester, rest: false);
    expect(_confirmButton(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('set-pickup-confirm')));
    await tester.pump();
    final map = tester.widget<CustomGoogleMap>(find.byType(CustomGoogleMap));
    map.onCameraIdle!();
    // Confirm waits (at most confirmWait) for the address and the price.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(returned, isFalse, reason: 'the new price was not seen yet');
    expect(
      find.byKey(const ValueKey('set-pickup-confirm-price')),
      findsOneWidget,
    );
    await _tapConfirm(tester);
    expect(returned, isTrue);
    expect(result!.fareTotalKr, 251);
    expect(result!.fareQuoteId, 'q2');
    await _close(tester);
  });

  for (final how in ['no answer', 'an error']) {
    testWidgets('the update fails ($how): the sheet says so, Confirm waits, '
        'Try again gets a price', (tester) async {
      var calls = 0;
      SetPickupResult? result;
      var returned = false;
      await _open(
        tester,
        onRequote: (_) async {
          calls++;
          if (calls == 1) {
            if (how == 'an error') throw StateError('offline');
            return null;
          }
          return const SetPickupFare(totalKr: 251, quoteId: 'q2');
        },
        booked: (r) {
          returned = true;
          result = r;
        },
      );
      await _movePin(tester);
      await tester.pump();
      final failed = find.byKey(const ValueKey('set-pickup-price-failed'));
      expect(failed, findsOneWidget);
      expect(find.text("Couldn't update the price"), findsOneWidget);
      expect(
        _visible(tester, find.text("Couldn't update the price")),
        isTrue,
        reason: 'sheet down',
      );
      expect(
        find.byKey(const ValueKey('set-pickup-confirm-price')),
        findsNothing,
      );
      expect(_confirmButton(tester).onPressed, isNull);
      await _tapConfirm(tester);
      expect(returned, isFalse, reason: 'never books at an unknown price');
      final retry = find.byKey(const ValueKey('set-pickup-price-retry'));
      expect(tester.getSize(retry).height, greaterThanOrEqualTo(44));
      await tester.tap(retry);
      await tester.pump();
      await tester.pump();
      expect(calls, 2);
      expect(failed, findsNothing);
      expect(
        find.byKey(const ValueKey('set-pickup-confirm-price')),
        findsOneWidget,
      );
      await _tapConfirm(tester);
      expect(returned, isTrue);
      expect(result!.fareTotalKr, 251);
      expect(result!.fareQuoteId, 'q2');
      await _close(tester);
    });
  }

  for (final language in ['sv', 'fr']) {
    testWidgets('the failed update in $language', (tester) async {
      L10n.use(language);
      await _open(tester, onRequote: (_) async => null);
      await _movePin(tester);
      await tester.pump();
      expect(
        find.text(
          language == 'sv'
              ? 'Kunde inte uppdatera priset'
              : 'Impossible de mettre à jour le prix',
        ),
        findsOneWidget,
      );
      await _close(tester);
    });
  }

  testWidgets('bag buttons: 44 pt tap targets; the track and pill keep their '
      'size', (tester) async {
    await _open(tester, onRequote: (_) async => null);
    await _openSheet(tester);
    for (var i = 0; i < 3; i++) {
      final size = tester.getSize(find.byKey(ValueKey('set-pickup-bags-$i')));
      expect(size.height, greaterThanOrEqualTo(44), reason: 'bags $i');
      expect(size.width, greaterThanOrEqualTo(44), reason: 'bags $i');
    }
    expect(
      tester
          .getSize(find.byKey(const ValueKey('set-pickup-bags-track')))
          .height,
      32,
    );
    // A tap at the target's top edge (outside the 26 pt pill) chooses it.
    final target = tester.getRect(
      find.byKey(const ValueKey('set-pickup-bags-2')),
    );
    await tester.tapAt(Offset(target.center.dx, target.top + 3));
    await _frames(tester, 20);
    final chosen = tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.byKey(const ValueKey('set-pickup-bags-2')),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect((chosen.decoration! as BoxDecoration).color, Colors.white);
    await _close(tester);
  });

  // ---- Screenshots (opt-in) ----
  for (final (name, up, lang, narrow) in [
    ('new_price_down', false, 'en', false),
    ('new_price_up', true, 'en', false),
    ('new_price_down_sv', false, 'sv', false),
    ('new_price_down_fr', false, 'fr', false),
    ('long_price_320_x1.3_en', false, 'en', true),
    ('long_price_320_x1.3_sv', false, 'sv', true),
    ('long_price_320_x1.3_fr', false, 'fr', true),
    ('updating_down', false, 'en', false),
    ('price_failed_down', false, 'en', false),
  ]) {
    testWidgets('confirm sheet A: $name', skip: _poppins == null, (
      tester,
    ) async {
      debugDisableShadows = false;
      L10n.use(lang);
      final never = Completer<SetPickupFare?>();
      await _open(
        tester,
        size: narrow ? const Size(320, 568) : const Size(402, 874),
        scale: narrow ? 1.3 : 1,
        onRequote: (_) async {
          if (name.startsWith('updating')) return never.future;
          if (name.startsWith('price_failed')) return null;
          return SetPickupFare(totalKr: narrow ? 1234.5 : 251);
        },
      );
      await _movePin(tester);
      await tester.pump();
      await tester.pump();
      if (up) await _openSheet(tester);
      await precacheShownImages(tester);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(SetPickupPage),
        matchesGoldenFile(
          'goldens/confirm_sheet_a_${name}_'
          '${narrow ? '320x568' : '402x874'}.png',
        ),
      );
      await _close(tester);
      debugDisableShadows = true;
    });
  }
}
