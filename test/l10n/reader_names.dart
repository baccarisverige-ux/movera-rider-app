import 'dart:convert';
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// Owner 2026-12-23 (ANSWERS 19:25, 3B 2): no screen-reader name in English
/// on a Swedish or French screen. The literal scan
/// (english_only_text_test.dart) keeps English words out of lib/; this one
/// looks at what a screen reader really reads on a screen in [code]: a name
/// (label, tooltip, hint or value) that holds an English app text the
/// language says otherwise. It finds names built while the app runs, from
/// a stored English stand-in, which no scan of the files can see.
List<String> englishReaderNames(WidgetTester tester, String code) {
  final english = _englishOnly(code);
  final found = <String>{};
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    for (final name in [data.label, data.tooltip, data.hint, data.value]) {
      if (name.isEmpty) continue;
      for (final text in english) {
        if (name.contains(text)) found.add('"$name" holds "$text"');
      }
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return found.toList()..sort();
}

final _cache = <String, Set<String>>{};

/// English app texts (two words or more, no placeholder) that [code] says
/// otherwise and that appear nowhere in [code]'s own texts.
Set<String> _englishOnly(String code) => _cache.putIfAbsent(code, () {
  Map<String, dynamic> read(String lang) =>
      jsonDecode(File('lib/l10n/app_$lang.arb').readAsStringSync())
          as Map<String, dynamic>;
  final en = read('en');
  final other = read(code);
  final all = other.entries
      .where((e) => !e.key.startsWith('@') && e.value is String)
      .map((e) => e.value as String)
      .join('\n');
  return {
    for (final MapEntry(:key, :value) in en.entries)
      if (!key.startsWith('@') &&
          value is String &&
          !value.contains('{') &&
          value.trim().contains(' ') &&
          value.length >= 8 &&
          other[key] is String &&
          other[key] != value &&
          !all.contains(value))
        value,
  };
});
