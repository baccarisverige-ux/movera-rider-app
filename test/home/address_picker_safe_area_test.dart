// Owner 2026-12-04 screenshot: "Set Home address" sheet (opened from the
// route search screen and from the Home sheet's save-location / edit / add
// place) ran up under the iOS status bar while the keyboard was open.
// Every entry point goes through _showAddressPicker, which sizes its body
// with AddressPickerLayout.maxHeight.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/address_picker_layout.dart';
import 'package:movera_rider/shared/design_system/movera_sheet.dart';

const _size = Size(402, 874); // iPhone 16 Pro
const _topPad = 62.0;
const _keyboard = 336.0;

Future<void> _open(WidgetTester tester, {required double keyboard}) async {
  tester.view.physicalSize = _size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: _topPad * 3, bottom: 34 * 3);
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: const Color(0xFF88AA88),
          body: Center(
            child: ElevatedButton(
              onPressed: () => MoveraSheet.show<void>(
                context: context,
                backgroundColor: Colors.transparent,
                builder: (ctx) => Container(
                  constraints: BoxConstraints(
                    maxHeight: AddressPickerLayout.maxHeight(
                      MediaQuery.of(ctx),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(24, 11, 24, 20),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(30),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 42, height: 4, color: Colors.black12),
                      const SizedBox(height: 12),
                      const Text(
                        'Set Home address',
                        key: Key('title'),
                        style: TextStyle(fontSize: 22),
                      ),
                      const SizedBox(height: 16),
                      const TextField(),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (var i = 0; i < 12; i++)
                              ListTile(title: Text('Recent address $i')),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  for (final keyboard in [_keyboard, 0.0]) {
    testWidgets(
      'Set Home sheet stays below the status bar (keyboard $keyboard)',
      (tester) async {
        await _open(tester, keyboard: keyboard);
        final title = tester.getRect(find.byKey(const Key('title')));
        if (const bool.fromEnvironment('SHOTS')) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/set_home_kb${keyboard.toInt()}.png'),
          );
        }
        expect(
          title.top,
          greaterThanOrEqualTo(_topPad + AddressPickerLayout.topGap),
          reason: 'title at ${title.top} is under the status bar',
        );
      },
    );
  }

  test('every Set Home/Work/place entry point uses the safe-area picker', () {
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
    expect(picker, contains('AddressPickerLayout.maxHeight('));
    expect(picker, isNot(contains('size.height * 0.78')));
  });
}

// Every entry point (Home sheet: empty Home/Work tap, long-press edit,
// edit custom place, add place; route search screen: Set Home/Work) opens
// the same _showAddressPicker, and that picker sizes itself with
// AddressPickerLayout. Menu > Saved places is a full page (Navigator.push).
