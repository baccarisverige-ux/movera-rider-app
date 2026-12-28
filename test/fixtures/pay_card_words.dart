import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The line [words] on the big card. Since 2026-12-26 the small card and cash
/// stand in it before their words, so its text is in pieces.
Finder payCardWords(String words) => find.byWidgetPredicate(
  (w) => w is Text && w.textSpan != null && w.semanticsLabel == words,
);

/// What one sees of that line, put together from its pieces.
String shownWords(WidgetTester tester, String words) {
  final said = StringBuffer();
  tester.widget<Text>(payCardWords(words)).textSpan!.visitChildren((span) {
    if (span is TextSpan) said.write(span.text ?? '');
    if (span is WidgetSpan) {
      said.write(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byWidget(span.child),
                matching: find.byType(Text),
              ),
            )
            .data,
      );
    }
    return true;
  });
  return said.toString();
}
