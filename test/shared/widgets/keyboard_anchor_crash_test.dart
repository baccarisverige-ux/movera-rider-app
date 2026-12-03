// Job C, rider part (owner 2026-12-02 "Yes, fix in rider too"): the driver
// crashed with "Null check operator used on a null value" in
// RenderSliverMultiBoxAdaptor.childMainAxisPosition from the same two-step
// ensureVisible as KeyboardAnchor. The crash needs a list child that was
// not laid out in the last pass (layoutOffset == null); these tests FORCE
// the list into exactly that state by hand, then let the anchor's reveal
// run.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/keyboard_anchor.dart';

Widget _page({ScrollController? controller, int rows = 30}) => MaterialApp(
  home: Scaffold(
    body: ListView(
      controller: controller,
      children: [
        const TextField(key: ValueKey('first')),
        for (var i = 0; i < rows; i++)
          SizedBox(height: 60, child: Text('row $i')),
        const TextField(key: ValueKey('last')),
        KeyboardAnchor(
          child: ElevatedButton(onPressed: () {}, child: const Text('Go')),
        ),
      ],
    ),
  ),
);

void _forgetLayout(WidgetTester tester, Finder finder) {
  RenderObject? node = tester.renderObject(finder);
  while (node != null) {
    final data = node.parentData;
    if (data is SliverMultiBoxAdaptorParentData) {
      data.layoutOffset = null;
      // As in the app, the next frame lays the list out again.
      node.parent!.markNeedsLayout();
      return;
    }
    node = node.parent;
  }
  fail('no lazy list child above $finder');
}

void _reveal(WidgetTester tester) {
  final state =
      tester.state(find.byType(KeyboardAnchor, skipOffstage: false)) as dynamic;
  state.reveal();
}

Future<void> _ready(WidgetTester tester, ScrollController controller) async {
  tester.view.viewInsets = const FakeViewPadding(bottom: 300);
  addTearDown(tester.view.resetViewInsets);
  await tester.pumpWidget(_page(controller: controller));
  controller.jumpTo(controller.position.maxScrollExtent);
  await tester.pump();
  await tester.showKeyboard(find.byKey(const ValueKey('last')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('focused field not laid out: reveal does not throw', (
    tester,
  ) async {
    final controller = ScrollController();
    await _ready(tester, controller);
    _forgetLayout(tester, find.byKey(const ValueKey('last')));
    _reveal(tester);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('button not laid out: reveal does not throw', (tester) async {
    final controller = ScrollController();
    await _ready(tester, controller);
    _forgetLayout(tester, find.byType(KeyboardAnchor, skipOffstage: false));
    _reveal(tester);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // Regression guard: passes on the old code too (not a failing-first test).
  testWidgets('guard: page removed between the two reveal frames', (
    tester,
  ) async {
    final show = ValueNotifier(true);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      ValueListenableBuilder<bool>(
        valueListenable: show,
        builder: (_, on, _) => on ? _page(rows: 3) : const SizedBox(),
      ),
    );
    await tester.showKeyboard(find.byKey(const ValueKey('first')));
    await tester.pump();
    _reveal(tester);
    show.value = false;
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // Regression guard: passes on the old code too (not a failing-first test).
  testWidgets('guard: screen popped while the keyboard animates', (
    tester,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('home')),
      ),
    );
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => _page(rows: 5)),
    );
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byKey(const ValueKey('first')));
    addTearDown(tester.view.resetViewInsets);
    nav.currentState!.pop();
    for (var inset = 50.0; inset <= 300; inset += 50) {
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard closed before the field step: field step skipped', (
    tester,
  ) async {
    // Fable 2026-12-02: the second step must check again that the keyboard
    // is still open, not only that a field has focus.
    final controller = ScrollController();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(_page(controller: controller, rows: 8));
    await tester.showKeyboard(find.byKey(const ValueKey('first')));
    await tester.pumpAndSettle();
    controller.jumpTo(0);
    await tester.pump();
    _reveal(tester); // step 1: button into view, the top field scrolls off.
    final moved = controller.offset;
    expect(moved, greaterThan(0));
    // The keyboard closes before the next frame; focus stays on the field.
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    await tester.pump();
    // The field step (old code: it scrolled back up toward the field)
    // must not move the page once the keyboard is gone.
    expect(controller.offset, moved);
    expect(tester.takeException(), isNull);
  });
}
