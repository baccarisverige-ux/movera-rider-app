import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/navigator_key.dart';

import 'machine.dart';

/// The machine's own proof: each rule, given a page broken on purpose,
/// names that fault (a machine that can only see exceptions would pass
/// everything else). And a good page gives none.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<Machine> open(
    WidgetTester tester,
    Widget page, {
    String? name,
    bool twice = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final m = Machine(tester, 1)..blankWait = 5;
    await tester.pumpWidget(
      m.app(
        Scaffold(
          body: Center(
            child: TextButton(onPressed: () {}, child: const Text('home')),
          ),
        ),
      ),
    );
    for (var i = 0; i < (twice ? 2 : 1); i++) {
      moveraNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => page,
          settings: RouteSettings(name: name),
        ),
      );
    }
    await m.settle(10);
    // The machine reads the pages from its observer, not from a guess.
    expect(m.pages.stack.length, twice ? 3 : 2);
    return m;
  }

  testWidgets('an exception is named (an app file names its line)', (
    tester,
  ) async {
    final m = await open(
      tester,
      const Scaffold(
        body: Row(children: [SizedBox(width: 2000, child: Text('wide'))]),
      ),
    );
    await m.check();
    expect(m.faults.keys.single, startsWith('EXCEPTION'));
    expect(m.faults.keys.single, contains('overflowed'));
  });

  testWidgets('an empty (0x0) page is BLANK', (tester) async {
    final m = await open(tester, const SizedBox.shrink());
    await m.check();
    expect(m.faults.keys.single, startsWith('BLANK'));
  });

  testWidgets('a page that only spins for ever is STUCK BUSY', (tester) async {
    final m = await open(
      tester,
      const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
    await m.check();
    expect(m.faults.keys.single, startsWith('STUCK BUSY'));
  });

  testWidgets('nothing to tap and Back refused is NO WAY OUT', (tester) async {
    final m = await open(
      tester,
      const PopScope(
        canPop: false,
        child: Scaffold(body: Center(child: Text('trapped'))),
      ),
    );
    await m.check();
    expect(m.faults.keys.single, startsWith('NO WAY OUT'));
  });

  testWidgets('the same page twice on top is DOUBLE', (tester) async {
    final m = await open(
      tester,
      Scaffold(
        body: Center(
          child: TextButton(onPressed: () {}, child: const Text('page')),
        ),
      ),
      name: '/ride/waiting',
      twice: true,
    );
    await m.check();
    expect(m.faults.keys.single, startsWith('DOUBLE /ride/waiting'));
  });

  testWidgets('a good page gives no fault', (tester) async {
    final m = await open(
      tester,
      Scaffold(
        appBar: AppBar(title: const Text('good')),
        body: Center(
          child: TextButton(onPressed: () {}, child: const Text('go')),
        ),
      ),
    );
    await m.check();
    expect(m.faults, isEmpty);
  });

  test('a known fault is let through only where it was seen', () {
    final key = knownFaults.keys.firstWhere((k) => k.contains('.dart:'));
    expect(knownFaults[key], startsWith('T-'));
  });
}
