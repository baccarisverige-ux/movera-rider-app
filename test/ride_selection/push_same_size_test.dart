// Owner 2026-12-25 (build 166): "When cathegories selected from down list and
// try to close never change size of others !! And make vibration feeling like
// the selected cathegorie push the other under sheet". Every other card keeps
// its size, and every card its distance to the next, at every height of the
// sheet. The chosen one keeps its own rule (description and badge only towards
// full; its words are never cut) and stands on the payment line, the others go
// under the sheet's top, one light tick a card. Every number is read from what is drawn.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choose_ride_v38_harness.dart';
import 'r5/r5_harness.dart';
import 'real_fonts.dart';

const _step = Duration(microseconds: 16667);
const _handle = ValueKey('select-ride-sheet-handle');
final _ticks = <String>[];

Finder _inList(Key key) => find.descendant(
  of: find.byKey(const ValueKey('select-ride-list')),
  matching: find.byKey(key, skipOffstage: false),
  skipOffstage: false,
);

Rect _card(WidgetTester t, String id) =>
    t.getRect(_inList(ValueKey('select-ride-card-$id')).first);

Rect _more(WidgetTester t) =>
    t.getRect(_inList(const ValueKey('select-ride-more-options')).first);

double _listTop(WidgetTester t) =>
    t.getRect(find.byKey(const ValueKey('select-ride-list-stack'))).top;

double _line(WidgetTester t) =>
    t.getRect(find.byKey(const ValueKey('select-ride-pay-line'))).bottom - 1;

/// The list's cars, from the top.
List<String> _cars(WidgetTester t) {
  final ids = <String>[
    for (final e
        in find
            .descendant(
              of: find.byKey(const ValueKey('select-ride-list')),
              matching: find.byWidgetPredicate(
                (w) =>
                    w.key is ValueKey &&
                    '${(w.key! as ValueKey).value}'.startsWith(
                      'select-ride-card-',
                    ),
                skipOffstage: false,
              ),
              skipOffstage: false,
            )
            .evaluate())
      '${(e.widget.key! as ValueKey).value}'.substring(17),
  ];
  return ids;
}

/// Every part's drawn height (a scale counts too) and the space to the next.
({Map<String, double> high, Map<String, double> apart}) _sizes(WidgetTester t) {
  final ids = _cars(t);
  final places = {
    for (final id in ids) id: _card(t, id),
    if (ids.length > 3) 'more options': _more(t),
  }.entries.toList()..sort((a, b) => a.value.top.compareTo(b.value.top));
  return (
    high: {for (final p in places) p.key: p.value.height},
    apart: {
      for (var i = 0; i + 1 < places.length; i++)
        '${places[i].key} to ${places[i + 1].key}':
            places[i + 1].value.top - places[i].value.bottom,
    },
  );
}

void _same(Map<String, double> now, Map<String, double> whole, String when) {
  expect(now.keys, whole.keys, reason: when);
  for (final e in whole.entries) {
    expect(now[e.key], closeTo(e.value, 0.6), reason: '${e.key}, $when');
  }
}

/// The white cards themselves: their thin grey frame as it is painted.
List<double> _grounds(WidgetTester t, List<String> others) => [
  for (final id in others)
    () {
      final box = t.renderObject(
        find
            .descendant(
              of: _inList(ValueKey('select-ride-slot-$id')).first,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is CustomPaint &&
                    '${w.painter.runtimeType}' == '_RowGround',
                skipOffstage: false,
              ),
              skipOffstage: false,
            )
            .first,
      );
      final drawn = _Drawn();
      (box as RenderCustomPaint).painter!.paint(drawn, box.size);
      return drawn.card!.height;
    }(),
];

class _Drawn implements Canvas {
  RRect? card;

  @override
  void drawRRect(RRect rrect, Paint paint) => card ??= rrect;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// The chosen card's description and badge: seen at all, they are seen whole.
void _wordsWhole(WidgetTester t, String id, String when) {
  for (final part in ['note', 'badge']) {
    final reveal = _inList(ValueKey('select-ride-$part-reveal-$id'));
    if (reveal.evaluate().isEmpty) continue;
    final fade = find.descendant(
      of: reveal,
      matching: find.byType(FadeTransition, skipOffstage: false),
      skipOffstage: false,
    );
    if (t.widget<FadeTransition>(fade.first).opacity.value < 0.01) continue;
    expect(
      t.getSize(reveal).height,
      closeTo(t.getSize(fade.first).height, 0.01),
      reason: '$part cut, $when',
    );
  }
}

Future<void> _open(
  WidgetTester t,
  String? choose, {
  List<String>? ids,
  Size size = const Size(402, 874),
  double textScale = 1,
  String language = 'en',
  bool reduceMotion = false,
}) async {
  await pumpV38(
    t,
    ids: ids,
    size: size,
    top: size.height < 700 ? 20 : 62,
    bottom: size.height < 700 ? 0 : 34,
    textScale: textScale,
    language: language,
    reduceMotion: reduceMotion,
    quotes: R5Quotes(fallbackEta: 6, tripSeconds: 20 * 60),
  );
  await v38JumpTo(t, 'full');
  final id = choose ?? _cars(t).last;
  if (id != v38ChosenId(t)) {
    await t.ensureVisible(v38ListTile(id));
    await v38Frames(t, 2);
    await t.tap(v38ListTile(id));
    await v38Frames(t, 60);
  }
  expect(v38ChosenId(t), id);
  _ticks.clear();
}

Future<void> _picture(WidgetTester t, String name) async {
  await t.runAsync(() async {
    for (final e in find.byType(Image, skipOffstage: false).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await v38Frames(t, 3);
  await expectLater(
    find.byKey(v38Shot),
    matchesGoldenFile('goldens/push_same_size_$name.png'),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    v38PinClock();
    _ticks.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            _ticks.add('${call.arguments}');
          }
          return null;
        });
  });
  tearDown(() {
    v38UnpinClock();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  Future<void> closeAndOpen(WidgetTester t, String when) async {
    final chosen = v38ChosenId(t);
    final others = _cars(t).where((id) => id != chosen).toList();
    final whole = _sizes(t);
    final top = whole.high.remove(chosen)!;
    final cards = _grounds(t, others);
    void check(String at) {
      final now = _sizes(t);
      final own = now.high.remove(chosen)!;
      expect(own, lessThanOrEqualTo(top + 0.6), reason: '$when, $at');
      _wordsWhole(t, chosen, '$when, $at');
      _same(now.high, whole.high, '$when, $at');
      _same(now.apart, whole.apart, '$when, $at');
      final drawn = _grounds(t, others);
      for (var i = 0; i < cards.length; i++) {
        expect(
          drawn[i],
          closeTo(cards[i], 0.01),
          reason: 'the white card of ${others[i]}, $when, $at',
        );
      }
    }

    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    for (final way in [1.0, -1.0]) {
      for (var i = 0; i < 300; i++) {
        final px = v38SheetPixels(t);
        if (way > 0 && px <= v38LowPixels(t) + 0.5) break;
        if (way < 0 && px >= v38FullPixels(t) - 0.5) break;
        await g.moveBy(Offset(0, way * 5));
        await t.pump(_step);
        check('${way > 0 ? 'closing' : 'opening'} at ${px.round()}');
      }
    }
    await g.up();
    for (final stop in ['middle', 'low', 'middle', 'full']) {
      await v38JumpTo(t, stop);
      check(stop);
    }
  }

  testWidgets('the last car chosen, under More options: no card changes its '
      'size or its distance, closing, opening, at every stop', (t) async {
    await _open(t, null);
    await closeAndOpen(t, 'last');
    await v38Close(t);
  });

  for (final chosen in ['a', 'c', 'd']) {
    testWidgets('$chosen chosen of six: the same', (t) async {
      await _open(t, chosen, ids: const ['a', 'b', 'c', 'd', 'e', 'f']);
      await closeAndOpen(t, chosen);
      await v38Close(t);
    });
  }

  testWidgets('one car only; twelve cars', (t) async {
    await _open(t, 'a', ids: const ['a']);
    await closeAndOpen(t, 'one');
    await v38Close(t);
    await _open(t, 'l', ids: 'a b c d e f g h i j k l'.split(' '));
    await closeAndOpen(t, 'twelve');
    await v38Close(t);
  });

  for (final (language, width, scale) in [
    ('sv', 320.0, 1.0),
    ('fr', 402.0, 1.0),
    ('en', 402.0, 2.0),
  ]) {
    testWidgets('$language, $width wide, text x$scale', (t) async {
      await _open(
        t,
        null,
        size: Size(width, width == 320 ? 568 : 874),
        language: language,
        textScale: scale,
      );
      await closeAndOpen(t, '$language $width x$scale');
      expect(t.takeException(), isNull);
      await v38Close(t);
    });
  }

  testWidgets('reduce motion: the cards keep their size too', (t) async {
    await _open(t, null, reduceMotion: true);
    await closeAndOpen(t, 'reduce motion');
    expect(_ticks, isEmpty);
    await v38Close(t);
  });

  testWidgets('the chosen card stays on the payment line, the others go under '
      'the sheet\'s top; the sheet follows the finger', (t) async {
    await _open(t, 'e', ids: const ['a', 'b', 'c', 'd', 'e', 'f']);
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    var onLine = false;
    var last = _card(t, 'e').bottom;
    for (var i = 0; i < 300; i++) {
      if (v38SheetPixels(t) <= v38LowPixels(t) + 0.5) break;
      final top = t.getRect(find.byKey(_handle)).top;
      await g.moveBy(const Offset(0, 3));
      await t.pump(_step);
      // A little hold at a touch (decision 149): never against the finger,
      // never far behind it.
      final way = t.getRect(find.byKey(_handle)).top - top;
      expect(way, inInclusiveRange(0, 4), reason: '$i');
      expect(
        874 - v38SheetPixels(t) - t.getRect(find.byKey(_handle)).top,
        inInclusiveRange(-0.01, 6.5),
        reason: 'the sheet is where the finger has it, $i',
      );
      final now = _card(t, 'e').bottom;
      expect((now - last).abs(), lessThan(6), reason: 'no jump, $i');
      last = now;
      if ((now - _line(t)).abs() < 1.2) onLine = true;
      if (onLine) expect(now, closeTo(_line(t), 1.2), reason: '$i');
    }
    expect(onLine, isTrue);
    await g.up();
    final before = _card(t, 'e');
    await v38Frames(t, 20);
    expect(_card(t, 'e').top, closeTo(before.top, 1), reason: 'no jump at end');
    await v38JumpTo(t, 'low');
    expect(_card(t, 'e').top, greaterThan(_listTop(t)), reason: 'whole');
    await v38Close(t);
  });

  testWidgets('a light tick as the push begins, one for each card that goes '
      'under the sheet\'s top, one when it comes back', (t) async {
    await _open(t, 'e', ids: const ['a', 'b', 'c', 'd', 'e', 'f']);
    t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!
        .jumpTo(0);
    await v38Frames(t, 3);
    _ticks.clear();
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    Future<void> way(double by, double until) async {
      for (var i = 0; i < 400; i++) {
        final left = v38SheetPixels(t) - until;
        if (left * by <= 0.5) break;
        await g.moveBy(Offset(0, by));
        await t.pump(_step);
      }
    }

    // A little over the low stop: no stop's own tick is counted.
    await way(2, v38LowPixels(t) + 6);
    // And one as it comes onto the line and begins to push.
    expect(_ticks, List.filled(1 + 4, 'HapticFeedbackType.selectionClick'));
    _ticks.clear();
    await way(-2, v38FullPixels(t) - 6);
    expect(_ticks, List.filled(4, 'HapticFeedbackType.selectionClick'));
    await g.up();
    await v38Close(t);
  });

  testWidgets('a finger that trembles where a card goes under: one tick, no '
      'rattle', (t) async {
    await _open(t, 'e', ids: const ['a', 'b', 'c', 'd', 'e', 'f']);
    t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!
        .jumpTo(0);
    await v38Frames(t, 3);
    _ticks.clear();
    final g = await t.startGesture(t.getCenter(find.byKey(_handle)));
    await g.moveBy(const Offset(0, 20));
    await t.pump(_step);
    // On the line, then where the first and the second card go under.
    for (var place = 1; place <= 3; place++) {
      for (var i = 0; i < 400 && _ticks.length < place; i++) {
        await g.moveBy(const Offset(0, 1));
        await t.pump(_step);
      }
      expect(_ticks, hasLength(place));
      for (var i = 0; i < 60; i++) {
        await g.moveBy(Offset(0, i.isEven ? -3 : 3));
        await t.pump(_step);
      }
      expect(_ticks, hasLength(place));
    }
    await g.up();
    await v38Close(t);
  });

  testWidgets('a tap on another car, and the list scrolled at full: no tick', (
    t,
  ) async {
    await _open(t, 'e', ids: const ['a', 'b', 'c', 'd', 'e', 'f']);
    final list = t
        .widget<ListView>(find.byKey(const ValueKey('select-ride-list')))
        .controller!;
    list.jumpTo(0);
    await v38Frames(t, 3);
    list.jumpTo(180);
    await v38Frames(t, 3);
    expect(_ticks, isEmpty);
    await v38JumpTo(t, 'middle');
    _ticks.clear();
    await t.tapAt(_card(t, 'd').center);
    await v38Frames(t, 20);
    expect(v38ChosenId(t), 'd');
    expect(_ticks, isEmpty);
    await v38Close(t);
  });

  testWidgets('pictures: the last car chosen, open, half way, middle, between, '
      'closed', (t) async {
    await _open(t, null);
    await _picture(t, '1_open');
    final sheet = v38Sheet(t).controller!;
    final full = v38FullPixels(t);
    final mid = v38MiddlePixels(t);
    final low = v38LowPixels(t);
    sheet.jumpTo(sheet.pixelsToSize((full + mid) / 2));
    await _picture(t, '2_half');
    await v38JumpTo(t, 'middle');
    await _picture(t, '3_middle');
    sheet.jumpTo(sheet.pixelsToSize((mid + low) / 2));
    await _picture(t, '4_between');
    await v38JumpTo(t, 'low');
    await _picture(t, '5_closed');
    await v38Close(t);
  });
}
