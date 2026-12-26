// Owner 2026-12-26 ("Okay, approve it. The video"; Rules plan/pictures/
// rider-account/big-cards-moving-5.mp4): the drawings of the pay card move.
// The pay picture shows cash the first time it comes, then the phone, then
// cash again; the card itself stays "exact like today": 3 seconds a picture.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_card_film.dart';
import 'package:movera_rider/features/finding_driver/presentation/pay_in_car_note.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../fixtures/pay_card_words.dart';
import '../ride_selection/real_fonts.dart';

final _go = find.byKey(const ValueKey('pay-in-car-note-continue'));
final _pay = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is PayScenePainter,
);
final _plate = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is PlateScenePainter,
);

PayScenePainter _payOf(WidgetTester t) =>
    t.widget<CustomPaint>(_pay).painter! as PayScenePainter;
PlateScenePainter _plateOf(WidgetTester t) =>
    t.widget<CustomPaint>(_plate).painter! as PlateScenePainter;

double _bar(WidgetTester t, int i) => t
    .widget<FractionallySizedBox>(
      find.byKey(ValueKey('pay-in-car-note-bar-$i')),
    )
    .widthFactor!;

/// Small steps, as the phone draws.
Future<void> _run(WidgetTester t, int ms) async {
  for (var i = 0; i < ms; i += 20) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => L10n.use('en'));

  Future<ValueNotifier<bool>> open(
    WidgetTester tester, {
    String? method = 'cash',
    String lang = 'en',
    bool still = false,
    bool spoken = false,
    double text = 1,
    Size size = const Size(402, 874),
    bool read = true,
  }) async {
    L10n.use(lang);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final story = PayInCarNote.storyFor(method, payMinor: 25900);
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    Widget app(Widget body) => MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(lang),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(text),
          disableAnimations: still,
          accessibleNavigation: spoken,
        ),
        child: child!,
      ),
      home: Scaffold(body: body),
    );
    await tester.pumpWidget(app(const SizedBox.expand()));
    if (read) {
      await tester.runAsync(
        () =>
            PayInCarNote.prepare(tester.element(find.byType(Scaffold)), story),
      );
    }
    await tester.pumpWidget(app(PayInCarNote(open: shown, slides: story)));
    await tester.pump();
    return shown;
  }

  testWidgets('cash first, then the phone, then cash again; 3 seconds a '
      'picture and the bar as before', (tester) async {
    await open(tester);
    await _run(tester, 360);
    expect(_payOf(tester).cash, isTrue);
    for (final (round, cash) in [true, false, true, false].indexed) {
      // The pay picture stands 3 seconds; its bar fills evenly.
      expect(_bar(tester, 1), 0, reason: 'round $round');
      final from = _bar(tester, 0);
      await _run(tester, 1500);
      expect(_payOf(tester).cash, cash, reason: 'round $round');
      expect(_bar(tester, 0) - from, closeTo(.5, .02));
      expect(_payOf(tester).seconds.value, closeTo(_bar(tester, 0) * 3, .05));
      while (_bar(tester, 0) > 0) {
        await _run(tester, 20);
      }
      expect(_plateOf(tester).seconds.value, lessThan(.05));
      expect(_payOf(tester).cash, cash, reason: 'it leaves as it stood');
      await _run(tester, 1500);
      expect(_bar(tester, 1), closeTo(.5, .02));
      expect(_plateOf(tester).seconds.value, closeTo(1.5, .05));
      while (_bar(tester, 1) > 0) {
        await _run(tester, 20);
      }
      expect(_payOf(tester).seconds.value, lessThan(.05));
    }
    await tester.tap(_go);
    await _run(tester, 400);
    expect(_pay, findsNothing);
  });

  testWidgets('read too late: today\'s still picture, then cash the next time '
      'it comes', (tester) async {
    PayInCarNote.forgetDrawings();
    await open(tester, read: false);
    await _run(tester, 600);
    expect(_pay, findsNothing);
    // In real time: the card's own reading waits in the test's clock.
    PayInCarNote.forgetDrawings();
    await tester.runAsync(
      () => PayInCarNote.readDrawings(tester.element(find.byType(Scaffold))),
    );
    await _run(tester, 1000);
    expect(_pay, findsNothing, reason: 'never changed while one looks');
    await tester.tapAt(const Offset(320, 500));
    await _run(tester, 700);
    expect(_plateOf(tester).seconds.value, closeTo(.7, .05));
    await tester.tapAt(const Offset(80, 500));
    await _run(tester, 100);
    expect(_payOf(tester).cash, isTrue);
  });

  testWidgets('a tap: on to the plate, back to the pay picture, now with the '
      'phone', (tester) async {
    await open(tester);
    await _run(tester, 600);
    await tester.tapAt(const Offset(320, 500));
    await _run(tester, 700);
    expect(_plateOf(tester).seconds.value, closeTo(.7, .05));
    final left = _payOf(tester).seconds.value;
    await _run(tester, 200);
    expect(_payOf(tester).seconds.value, left, reason: 'gone: it rests');
    await tester.tapAt(const Offset(80, 500));
    await _run(tester, 100);
    expect(_payOf(tester).cash, isFalse);
    expect(_payOf(tester).seconds.value, closeTo(.1, .05));
    // Back on the first picture: the bar and the drawing begin again.
    await _run(tester, 900);
    await tester.tapAt(const Offset(80, 500));
    await _run(tester, 40);
    expect(_payOf(tester).cash, isFalse);
    expect(_payOf(tester).seconds.value, lessThan(.1));
  });

  testWidgets('a finger held down stops the drawing with the clock', (
    tester,
  ) async {
    await open(tester);
    await _run(tester, 1000);
    final finger = await tester.startGesture(const Offset(320, 500));
    await tester.pump();
    final (at, bar) = (_payOf(tester).seconds.value, _bar(tester, 0));
    await _run(tester, 5000);
    expect(_payOf(tester).seconds.value, at);
    expect(_bar(tester, 0), bar);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await finger.up(timeStamp: const Duration(seconds: 5));
    await _run(tester, 500);
    expect(_payOf(tester).seconds.value, closeTo(at + .5, .05));
    expect(_bar(tester, 0), closeTo(bar + .5 / 3, .02));
  });

  testWidgets('the app in the background: nothing runs', (tester) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await open(tester);
    await _run(tester, 1000);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    final at = _payOf(tester).seconds.value;
    await _run(tester, 4000);
    expect(_payOf(tester).seconds.value, at);
    expect(tester.binding.hasScheduledFrame, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _run(tester, 200);
    expect(_payOf(tester).seconds.value, greaterThan(at));
  });

  testWidgets('reduce motion: the still drawings of before', (tester) async {
    await open(tester, still: true);
    await _run(tester, 200);
    expect(_pay, findsNothing);
    expect(_plate, findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets("You're all set stays still, the plate moves", (tester) async {
    await open(tester, method: 'card:x');
    await _run(tester, 500);
    expect(_pay, findsNothing);
    expect(_plate, findsOneWidget);
    expect(_plateOf(tester).seconds.value, 0);
    await _run(tester, 3400);
    expect(_plateOf(tester).seconds.value, greaterThan(.1));
  });

  testWidgets('only the plate, and a screen reader: it plays once and rests', (
    tester,
  ) async {
    for (final (method, spoken) in [('?', false), ('cash', true)]) {
      await open(tester, method: method, spoken: spoken);
      await _run(tester, 5000);
      final seconds = method == '?'
          ? _plateOf(tester).seconds
          : _payOf(tester).seconds;
      expect(seconds.value, PayInCarNote.filmTime);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a frame of the drawing builds nothing and paints only itself', (
    tester,
  ) async {
    await open(tester);
    await _run(tester, 1000);
    final paint = tester.widget(_pay);
    final own = tester.renderObject(
      find.ancestor(of: _pay, matching: find.byType(RepaintBoundary)).first,
    );
    final page = tester.renderObject(find.byType(Scaffold));
    expect(own.isRepaintBoundary, isTrue);
    expect(own.depth, greaterThan(page.depth));
    await _run(tester, 100);
    expect(identical(tester.widget(_pay), paint), isTrue);
  });

  for (final (lang, line, card, cash) in const [
    (
      'en',
      'Pay the driver after the ride, with card, phone or cash.',
      'card',
      'cash',
    ),
    (
      'sv',
      'Betala föraren efter resan, med kort, mobil eller kontanter.',
      'kort',
      'kontanter',
    ),
    (
      'fr',
      'Payez le chauffeur après la course, par carte, mobile ou en espèces.',
      'carte',
      'espèces',
    ),
  ]) {
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 1.0),
      (Size(402, 874), 2.0),
      (Size(402, 874), 3.0),
    ]) {
      testWidgets('$lang $size text $text: the small card and cash stand just '
          'before their words, and are not read out', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(tester, lang: lang, text: text, size: size);
        await _run(tester, 400);
        expect(find.bySemanticsLabel(line), findsOneWidget);
        expect(shownWords(tester, line), line, reason: 'as before');
        for (final (sticker, word) in [
          (RiderSticker.card, '$card,'),
          (RiderSticker.cash, '$cash.'),
        ]) {
          final icon = tester.getRect(
            find.byKey(ValueKey('pay-in-car-note-${sticker.name}')),
          );
          final box = tester.getRect(find.text(word));
          expect(box.left - icon.right, closeTo(3 * text, .1), reason: word);
          expect(icon.center.dy, closeTo(box.center.dy, .1));
          expect(icon.height, closeTo(44 / 3 * text, .5));
        }
        expect(tester.takeException(), isNull);
        semantics.dispose();
      });
    }
  }

  test('the parts of both drawings can be read', () async {
    final films = await load(rootBundle);
    expect(films.keys, {
      RiderPicture.bigPayInTheCar,
      RiderPicture.bigCheckThePlate,
    });
  });
}
