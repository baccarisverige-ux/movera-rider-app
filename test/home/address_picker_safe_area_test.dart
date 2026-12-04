// Owner 2026-12-04: the "Set Home address" screen (from the route search
// screen and from the Home sheet's save location) ran up under the iOS
// status bar. Owner-approved mockup v2: a full white page, X + title row
// just below the status bar, search field, list. Every entry point goes
// through _showAddressPicker, which now pushes AddressPickerPage.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/address_picker_layout.dart';

const _size = Size(402, 874); // iPhone 16 Pro
const _topPad = 62.0;

Future<void> _pump(WidgetTester tester, {required double keyboard}) async {
  tester.view.physicalSize = _size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: _topPad * 3, bottom: 34 * 3);
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: AddressPickerPage(
        title: 'Set Home address',
        onClose: () {},
        closeTooltip: 'Close',
        children: [
          const TextField(),
          Expanded(
            child: ListView(
              children: [
                for (var i = 0; i < 12; i++)
                  ListTile(title: Text('Recent address $i')),
              ],
            ),
          ),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final keyboard in [336.0, 0.0]) {
    testWidgets('Set Home page: full screen, title below status bar '
        '(keyboard $keyboard)', (tester) async {
      await _pump(tester, keyboard: keyboard);
      final page = tester.getRect(find.byKey(const Key('address-picker-page')));
      expect(page, const Rect.fromLTWH(0, 0, 402, 874));
      final title = tester.getRect(
        find.byKey(const Key('address-picker-title')),
      );
      expect(title.top, greaterThanOrEqualTo(_topPad + 8));
      expect(title.top, lessThan(_topPad + 40));
      expect(tester.takeException(), isNull);
      if (const bool.fromEnvironment('SHOTS')) {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/set_home_kb${keyboard.toInt()}.png'),
        );
      }
    });
  }

  test('every Set Home/Work/place entry point opens the full page', () {
    final flow = File(
      'lib/features/home/presentation/home_route_flow.dart',
    ).readAsStringSync();
    final picker = File(
      'lib/features/home/presentation/home_address_pickers.dart',
    ).readAsStringSync();
    // Home sheet edit Home/Work, custom place edit, empty saved place tap,
    // route search screen onSetFavourite, add place.
    expect(RegExp(r'_showAddressPicker\(').allMatches(flow).length, 5);
    expect(flow, contains('onSetFavourite'));
    expect(picker, contains('AddressPickerPage('));
    expect(picker, contains('BottomToTopTransition('));
    expect(picker, isNot(contains('MoveraSheet.show')));
  });
}
