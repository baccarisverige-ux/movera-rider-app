// Job C, Fable review (2026-12-02) proof, kept permanently.
// Test 1 shows why a try/catch around Scrollable.ensureVisible catches
// nothing: in Flutter 3.47 it is async and the error escapes in its
// dropped Future. Test 2: reveal() with an OUTER lazy list whose child
// lost its layoutOffset; no error may leave it.
// These tests FORCE the bad state (layoutOffset = null) by hand: it is the
// state behind the field crash, reached here without a real keyboard.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/widgets/keyboard_anchor.dart';

RenderSliverMultiBoxAdaptor forget(RenderObject start) {
  RenderObject? node = start;
  while (node != null) {
    final data = node.parentData;
    if (data is SliverMultiBoxAdaptorParentData) {
      data.layoutOffset = null;
      return node.parent! as RenderSliverMultiBoxAdaptor;
    }
    node = node.parent;
  }
  fail('no lazy list child');
}

void main() {
  testWidgets('1 a try/catch around Scrollable.ensureVisible catches nothing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ListView(children: [for (var i = 0; i < 5; i++) Text('row $i')]),
      ),
    );
    final context = tester.element(find.text('row 2'));
    final list = forget(tester.renderObject(find.text('row 2')));
    var caught = false;
    Object? escaped;
    runZonedGuarded(() {
      try {
        Scrollable.ensureVisible(context);
      } catch (_) {
        caught = true;
      }
    }, (e, _) => escaped = e);
    await null;
    list.markNeedsLayout();
    await tester.pump();
    expect(caught, isFalse);
    expect('$escaped', contains('Null check'));
  });
  testWidgets('2 reveal(): no error leaves it with an outer lazy list', (
    tester,
  ) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              SizedBox(
                height: 300,
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const TextField(),
                      KeyboardAnchor(
                        child: ElevatedButton(
                          onPressed: () {},
                          child: const Text('Go'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.showKeyboard(find.byType(TextField));
    await tester.pumpAndSettle();
    final anchor = find.byType(KeyboardAnchor, skipOffstage: false);
    final list = forget(tester.renderObject(anchor));
    (tester.state(anchor) as dynamic).reveal();
    list.markNeedsLayout();
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
