// Pull up at the end (owner 2026-12-25, film pull-up-end-6-ressort-small):
// at the end of a vertical list the content follows the finger further up,
// a ring with a spring fills, and all of it goes back by itself.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';
import 'package:movera_rider/shared/widgets/pull_end.dart';

const _list = ValueKey('list');

Widget _rows({
  int count = 40,
  bool reverse = false,
  ScrollPhysics? physics,
  ScrollController? controller,
  bool? primary,
}) => ListView.builder(
  key: _list,
  reverse: reverse,
  physics: physics,
  controller: controller,
  primary: primary,
  itemExtent: 50,
  itemCount: count,
  itemBuilder: (_, i) => Text('row $i'),
);

late List<String> _felt;

Future<void> _pump(
  WidgetTester t,
  Widget page, {
  bool still = false,
  TargetPlatform platform = TargetPlatform.iOS,
}) async {
  t.view
    ..physicalSize = const Size(402, 874)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  _felt = [];
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        _felt.add('${call.arguments}'.split('.').last);
      }
      return null;
    },
  );
  await t.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: platform),
      scrollBehavior: const MoveraScrollBehavior(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: child!,
      ),
      home: Scaffold(body: page),
    ),
  );
}

RenderPullEnd _end(WidgetTester t, [Finder? list]) =>
    t.renderObject<RenderPullEnd>(
      find
          .descendant(
            of: list ?? find.byKey(_list),
            matching: find.byWidgetPredicate(
              (w) => '${w.runtimeType}' == '_PullEndPicture',
            ),
          )
          .first,
    );

double _pull(WidgetTester t, [Finder? list]) => _end(t, list).look.pull;

ScrollPosition _position(WidgetTester t, [Finder? list]) => t
    .state<ScrollableState>(
      find
          .descendant(
            of: list ?? find.byKey(_list),
            matching: find.byWidgetPredicate((w) => w is Scrollable),
          )
          .first,
    )
    .position;

Future<void> _toEnd(WidgetTester t) async {
  _position(t).jumpTo(_position(t).maxScrollExtent);
  await t.pump();
}

/// A finger at [at], [way] up in steps of 10. Before that it goes [_first],
/// past the slop: a list that alone wants the finger counts that too.
const _first = 19.0;

Future<TestGesture> _up(
  WidgetTester t,
  double way, {
  Offset at = const Offset(200, 600),
}) async {
  final finger = await t.startGesture(at);
  await finger.moveBy(const Offset(0, -_first));
  await _move(t, finger, -way);
  return finger;
}

Future<void> _move(WidgetTester t, TestGesture finger, double way) async {
  for (var gone = 0.0; gone < way.abs(); gone += 10) {
    await finger.moveBy(Offset(0, 10 * way.sign));
    await t.pump(const Duration(milliseconds: 8));
  }
}

void main() {
  test('the film\'s numbers', () {
    // Film points are 402 / 480 of a phone's; full at 140 of them.
    expect(PullEndNumbers.full, closeTo(117.25, .01));
    expect(PullEndNumbers.pull(0), 0);
    expect(PullEndNumbers.pull(PullEndNumbers.finger(90)), closeTo(90, .001));
    expect(PullEndNumbers.pull(5000), lessThan(144.1));
    expect(PullEndNumbers.fill(34 * PullEndNumbers.film), 0);
    expect(PullEndNumbers.fill(PullEndNumbers.full), 1);
    expect(PullEndNumbers.opacity(18 * PullEndNumbers.film), 0);
    expect(PullEndNumbers.opacity(44 * PullEndNumbers.film), 1);
    // The ring is 35 points at the maximum: 73 film points at .56.
    expect(73 * .56 * PullEndNumbers.film, closeTo(35, 1));
  });

  testWidgets('at the end the content follows with growing resistance; the '
      'position stays at the end', (t) async {
    await _pump(t, _rows());
    await _toEnd(t);
    final end = _position(t).pixels;
    final last = t.getTopLeft(find.text('row 39')).dy;
    final finger = await _up(t, 50);
    final first = _pull(t);
    expect(first, closeTo(PullEndNumbers.pull(50 + _first), .01));
    expect(t.getTopLeft(find.text('row 39')).dy, closeTo(last - first, .01));
    await _move(t, finger, -50);
    final second = _pull(t) - first;
    expect(second, greaterThan(0));
    expect(second, lessThan(first - 5));
    expect(_position(t).pixels, end);
    expect(_position(t).maxScrollExtent, end);
    await finger.up();
    await t.pumpAndSettle();
    expect(_pull(t), 0);
    expect(t.getTopLeft(find.text('row 39')).dy, last);
  });

  testWidgets('three light vibrations while it fills, a firm one at the '
      'maximum; it goes back by itself with the finger still down', (t) async {
    await _pump(t, _rows());
    await _toEnd(t);
    final finger = await _up(t, 240);
    expect(_felt, List.filled(3, 'lightImpact'));
    await _move(t, finger, -20);
    expect(_felt, [...List.filled(3, 'lightImpact'), 'mediumImpact']);
    expect(_end(t).look.since, greaterThanOrEqualTo(-1));
    // It rests a moment, then goes back; the finger pulls on in vain.
    await t.pump(const Duration(milliseconds: 100));
    expect(_pull(t), greaterThanOrEqualTo(PullEndNumbers.full));
    expect(_end(t).look.since, greaterThan(0));
    await _move(t, finger, -100);
    await t.pump(const Duration(milliseconds: 300));
    expect(_pull(t), lessThan(30));
    await t.pumpAndSettle();
    expect(_pull(t), 0);
    expect(_felt, hasLength(4));
    await finger.up();
    await t.pumpAndSettle();
    expect(_pull(t), 0);
    // A new touch pulls again.
    final again = await _up(t, 60);
    expect(_pull(t), greaterThan(30));
    await again.up();
    await t.pumpAndSettle();
  });

  testWidgets('let go earlier: back without the firm vibration and the arcs', (
    t,
  ) async {
    await _pump(t, _rows());
    await _toEnd(t);
    final finger = await _up(t, 120);
    final from = _pull(t);
    await finger.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(_pull(t), closeTo(PullEndNumbers.back(from, .1), 1));
    expect(_end(t).look.since, -1);
    await t.pumpAndSettle();
    expect(_felt, isNot(contains('mediumImpact')));
    expect(_pull(t), 0);
  });

  testWidgets('the way back swings a little past the end; the top row does '
      'not move for it', (t) async {
    await _pump(t, _rows());
    await _toEnd(t);
    final last = t.getTopLeft(find.text('row 39')).dy;
    final finger = await _up(t, 200);
    await finger.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 340));
    expect(_pull(t), inExclusiveRange(-9, -3));
    expect(t.getTopLeft(find.text('row 39')).dy, greaterThan(last + 2));
    final end = _end(t);
    expect(
      MatrixUtils.transformPoint(end.child!.getTransformTo(end), Offset.zero),
      Offset.zero,
    );
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('row 39')).dy, last);
  });

  testWidgets('the finger comes back down: first the pull is undone, then '
      'the list scrolls, each as far as the finger', (t) async {
    await _pump(t, _rows());
    await _toEnd(t);
    final end = _position(t).pixels;
    final finger = await _up(t, 100);
    await _move(t, finger, 60);
    expect(_pull(t), closeTo(PullEndNumbers.pull(40 + _first), .01));
    expect(_position(t).pixels, end);
    await _move(t, finger, 60);
    expect(_pull(t), 0);
    expect(_position(t).pixels, closeTo(end - 20 + _first, .01));
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('a chat: its end is the newest message at the bottom', (t) async {
    await _pump(t, _rows(reverse: true));
    expect(_position(t).pixels, 0);
    var finger = await _up(t, 60);
    expect(_pull(t), greaterThan(30));
    expect(_position(t).pixels, 0);
    await finger.up();
    await t.pumpAndSettle();
    // Its top end, the oldest message, is as before.
    await _toEnd(t);
    finger = await t.startGesture(const Offset(200, 200));
    await _move(t, finger, 200);
    expect(_pull(t), 0);
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('the top end is as before', (t) async {
    await _pump(t, _rows());
    final finger = await t.startGesture(const Offset(200, 200));
    await _move(t, finger, 300);
    expect(_pull(t), 0);
    expect(_position(t).pixels, 0);
    expect(t.getTopLeft(find.text('row 0')).dy, 0);
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('Android: its own stretch at the top stays, at the end there '
      'is only the pull', (t) async {
    await _pump(t, _rows(), platform: TargetPlatform.android);
    await _toEnd(t);
    final finger = await _up(t, 60);
    final plain = t.getTopLeft(find.text('row 30')).dy;
    expect(_pull(t), greaterThan(30));
    // A stretch would move the rows by different ways.
    expect(t.getTopLeft(find.text('row 39')).dy - plain, closeTo(9 * 50, .01));
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('a page that does not fill the screen; a tap still taps', (
    t,
  ) async {
    var taps = 0;
    await _pump(
      t,
      ListView(
        key: _list,
        children: [
          TextButton(onPressed: () => taps++, child: const Text('button')),
          const SizedBox(height: 400),
        ],
      ),
    );
    expect(_position(t).maxScrollExtent, 0);
    await t.tap(find.text('button'));
    expect(taps, 1);
    final finger = await _up(t, 60, at: t.getCenter(find.text('button')));
    expect(_pull(t), greaterThan(30));
    await _move(t, finger, 200);
    expect(_pull(t), 0);
    await finger.up();
    await t.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('a short list inside a page: the page has the pull and its '
      'scrolling', (t) async {
    await _pump(
      t,
      ListView(
        key: const ValueKey('page'),
        children: [
          SizedBox(height: 500, child: _rows(count: 3, primary: false)),
          const SizedBox(height: 800),
        ],
      ),
    );
    final page = find.byKey(const ValueKey('page'));
    final finger = await _up(t, 100, at: const Offset(200, 300));
    expect(_position(t, page).pixels, greaterThan(90));
    expect(_pull(t), 0);
    await _move(t, finger, -300);
    await finger.up();
    await t.pumpAndSettle();
    _position(t, page).jumpTo(_position(t, page).maxScrollExtent);
    await t.pump();
    final more = await _up(t, 60, at: const Offset(200, 700));
    expect(_pull(t, page), greaterThan(30));
    await more.up();
    await t.pumpAndSettle();
  });

  testWidgets('left out: sideways lists, wheels, pagers, lists that never '
      'scroll, very low lists', (t) async {
    Future<void> none(Widget list, Offset way) async {
      await _pump(
        t,
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(key: _list, height: 300, child: list),
        ),
      );
      final position = _position(t);
      position.jumpTo(position.maxScrollExtent);
      await t.pump();
      final finger = await t.startGesture(const Offset(200, 100));
      for (var i = 0; i < 20; i++) {
        await finger.moveBy(way);
        await t.pump(const Duration(milliseconds: 8));
      }
      for (final end in t.allRenderObjects.whereType<RenderPullEnd>()) {
        expect(end.look.pull, 0);
      }
      expect(_felt.where((f) => f.endsWith('Impact')), isEmpty);
      await finger.up();
      await t.pumpAndSettle();
    }

    const up = Offset(0, -10);
    await none(
      ListView(
        scrollDirection: Axis.horizontal,
        children: List.filled(9, const SizedBox(width: 99)),
      ),
      const Offset(-10, 0),
    );
    await none(
      ListWheelScrollView(
        itemExtent: 40,
        physics: const FixedExtentScrollPhysics(),
        controller: FixedExtentScrollController(),
        children: List.filled(9, const Text('hour')),
      ),
      up,
    );
    await none(
      CupertinoPicker(
        itemExtent: 40,
        onSelectedItemChanged: (_) {},
        children: List.filled(9, const Text('hour')),
      ),
      up,
    );
    await none(
      PageView(
        scrollDirection: Axis.vertical,
        children: const [Text('a'), Text('b')],
      ),
      up,
    );
    await none(
      _rows(count: 3, physics: const NeverScrollableScrollPhysics()),
      up,
    );
    await none(
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(height: 120, child: _rows(primary: false)),
      ),
      up,
    );
    await none(
      TextField(
        maxLines: 12,
        controller: TextEditingController(text: 'one\n' * 30),
      ),
      up,
    );
  });

  testWidgets('a sheet opens first; its list pulls only when it is fully '
      'open', (t) async {
    await _pump(
      t,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => MoveraSheet.show<void>(
            context: context,
            builder: (_) => SizedBox(height: 500, child: _rows(primary: true)),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await _toEnd(t);
    final place = t.getRect(find.byKey(_list));
    final finger = await _up(t, 100, at: const Offset(200, 700));
    expect(_pull(t), closeTo(PullEndNumbers.pull(100), 1));
    expect(t.getRect(find.byKey(_list)), place);
    await finger.up();
    await t.pumpAndSettle();
    expect(_pull(t), 0);
    expect(find.byKey(_list), findsOneWidget);
  });

  testWidgets('a short list in a sheet: the pull up works, a pull down still '
      'closes the sheet', (t) async {
    await _pump(
      t,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => MoveraSheet.show<void>(
            context: context,
            builder: (_) =>
                SizedBox(height: 500, child: _rows(count: 3, primary: true)),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final finger = await _up(t, 80, at: const Offset(200, 700));
    expect(_pull(t), greaterThan(40));
    await finger.up();
    await t.pumpAndSettle();
    await t.fling(find.byKey(_list), const Offset(0, 300), 2000);
    await t.pumpAndSettle();
    expect(find.byKey(_list), findsNothing);
  });

  testWidgets('reduced motion: nothing moves and nothing is drawn, the '
      'vibrations stay', (t) async {
    await _pump(t, _rows(), still: true);
    await _toEnd(t);
    final last = t.getTopLeft(find.text('row 39'));
    final finger = await _up(t, 270);
    expect(_pull(t), 0);
    expect(t.getTopLeft(find.text('row 39')), last);
    expect(_felt, [...List.filled(3, 'lightImpact'), 'mediumImpact']);
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('a button and a bar around the list never move', (t) async {
    await _pump(
      t,
      Column(
        children: [
          const Text('head'),
          Expanded(child: _rows()),
          const SizedBox(height: 80, child: Text('pay')),
        ],
      ),
    );
    await _toEnd(t);
    final places = [t.getRect(find.text('head')), t.getRect(find.text('pay'))];
    final finger = await _up(t, 200);
    expect(_pull(t), greaterThan(90));
    expect([t.getRect(find.text('head')), t.getRect(find.text('pay'))], places);
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('a screen reader hears nothing of it', (t) async {
    final handle = t.ensureSemantics();
    String tree() => t
        .getSemantics(find.byKey(_list))
        .toStringDeep()
        .replaceAll(RegExp(r'Rect.*'), '');
    await _pump(t, _rows(count: 3));
    final before = tree();
    final finger = await _up(t, 100);
    expect(_pull(t), greaterThan(40));
    await t.pump();
    expect(tree(), before);
    expect(before, isNot(contains('scrollUp')));
    await finger.up();
    await t.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('the page goes away in the middle of a pull, or on the way '
      'back: no fault', (t) async {
    for (final count in [3, 40]) {
      for (final released in [false, true]) {
        await _pump(t, _rows(count: count));
        await _toEnd(t);
        final finger = await _up(t, 120);
        expect(_pull(t), greaterThan(40));
        if (released) {
          await finger.up();
          await t.pump(const Duration(milliseconds: 60));
        }
        await t.pumpWidget(const SizedBox());
        if (!released) await finger.up();
        await t.pump(const Duration(seconds: 1));
        expect(t.takeException(), isNull);
        expect(t.binding.transientCallbackCount, 0);
        expect(PullEnd.contentDrag, isFalse);
      }
    }
  });

  testWidgets('no work while nobody pulls: no ticker, no layer, no rebuild', (
    t,
  ) async {
    var built = 0;
    await _pump(
      t,
      Builder(
        builder: (_) {
          built++;
          return _rows();
        },
      ),
    );
    expect(t.binding.transientCallbackCount, 0);
    await t.drag(find.byKey(_list), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(t.binding.transientCallbackCount, 0);
    expect(_end(t).look.pull, 0);
    expect(built, 1);
  });

  testWidgets('a sheet with its own drag opens first, then its list pulls', (
    t,
  ) async {
    var open = false;
    var dragged = 0.0;
    await _pump(
      t,
      GestureDetector(
        onVerticalDragUpdate: (d) => dragged += d.delta.dy,
        child: PullEndFloor(
          fullyOpen: () => open,
          child: _rows(count: 3, primary: false),
        ),
      ),
    );
    var finger = await _up(t, 80);
    expect(_pull(t), 0);
    expect(dragged, lessThan(-60));
    await finger.up();
    await t.pumpAndSettle();
    open = true;
    dragged = 0;
    finger = await _up(t, 80);
    expect(_pull(t), greaterThan(40));
    expect(dragged, 0);
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('the ring stands above a floating bar and above the keyboard, '
      'also when the list goes on under the screen\'s edge', (t) async {
    // The ring's own place, as it is painted.
    Future<double> ring(Widget list) async {
      await _pump(t, list);
      await _toEnd(t);
      final finger = await _up(t, 230, at: const Offset(200, 400));
      final end = _end(t);
      final heard = _Heard();
      end.paintRing(heard, Offset.zero);
      final at = end.localToGlobal(heard.at!).dy;
      expect(at + PullEndNumbers.height(end.look.pull), lessThan(875));
      final low = at + PullEndNumbers.height(end.look.pull);
      await finger.up();
      await t.pumpAndSettle();
      return low;
    }

    expect(await ring(_rows()), closeTo(874, .01));
    expect(
      await ring(PullEndFloor(height: 90, child: _rows())),
      closeTo(784, .01),
    );
    expect(
      await ring(
        Stack(
          children: [
            Positioned(left: 0, right: 0, top: 0, height: 940, child: _rows()),
          ],
        ),
      ),
      closeTo(874, .01),
    );
    // A list that ends over the bar anyway keeps its own end.
    expect(
      await ring(
        PullEndFloor(
          height: 90,
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(height: 600, child: _rows()),
          ),
        ),
      ),
      closeTo(600, .01),
    );
  });
}

/// Hears only where the ring is put.
class _Heard implements Canvas {
  Offset? at;

  @override
  void translate(double dx, double dy) => at ??= Offset(dx, dy);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
