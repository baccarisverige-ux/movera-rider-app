// L-BUTTON-HEIGHT-54 (rider; JOBS-2026-12-23 G): a button held at a fixed
// height cuts its label at the largest text. D15 repaired the three of the
// reservation pages (minHeight 54: a bigger text makes the button taller);
// this is every other button of the rider app. The guard reads lib/: no
// button stands in a SizedBox with a fixed height. The proof draws the
// shared confirm sheet at text 3.12: each label lies whole inside its
// button.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/design_system/movera_confirm_sheet.dart';

/// `SizedBox(height: N, child: <a button>)` (width may stand beside it).
final _fixed = RegExp(
  r'SizedBox\(\s*(?:key:[^,]+,\s*)?(?:width:[^,]+,\s*)?height:\s*[\d.]+\s*,'
  r'\s*(?:width:[^,]+,\s*)?child:\s*\w*Button\b',
);

void main() {
  test('no rider button stands in a SizedBox with a fixed height', () {
    final found = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      for (final m in _fixed.allMatches(text)) {
        final line = text.substring(0, m.start).split('\n').length;
        found.add('${file.path}:$line');
      }
    }
    expect(
      found,
      isEmpty,
      reason: '${found.length} buttons:\n${found.join('\n')}',
    );
  });

  testWidgets('the confirm sheet at text 3.12: each label whole inside its '
      'button', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    L10n.use('en');
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(3.12)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => confirmMoveraAction(
                  context,
                  title: 'Remove',
                  message: 'Sure?',
                  confirmLabel: 'Remove card',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    for (final (key, label) in [
      ('movera-confirm-action', 'Remove card'),
      ('movera-confirm-cancel', 'Cancel'),
    ]) {
      final paragraph = t.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(RichText),
        ),
      );
      // The height its words need, against the height it was given: a
      // button of fixed height squeezes the label and its lines are cut.
      final needs = paragraph.getMinIntrinsicHeight(paragraph.size.width);
      expect(
        paragraph.size.height,
        greaterThanOrEqualTo(needs - 0.5),
        reason: '"$label" needs $needs, has ${paragraph.size.height}',
      );
    }
  });
}
