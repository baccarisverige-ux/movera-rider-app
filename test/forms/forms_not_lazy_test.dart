// Job C, rider part (owner 2026-12-02 "Yes, fix in rider too"): forms with
// text fields must not hold them in a LAZY list. A lazy list recycles
// off-screen fields (typed text lost) and leaves children without a layout,
// which crashed the driver app's keyboard reveal.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/application/saved_cards_controller.dart';
import 'package:movera_rider/features/payments/data/saved_cards_store.dart';
import 'package:movera_rider/features/payments/presentation/add_card_page.dart';
import 'package:movera_rider/features/profile/presentation/contact_change.dart';
import 'package:movera_rider/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// True when [element] sits in a lazy sliver list (ListView, SliverList).
bool inLazyList(Element element) {
  var lazy = false;
  element.visitAncestorElements((a) {
    if (a.renderObject is RenderSliverMultiBoxAdaptor) {
      lazy = true;
      return false;
    }
    return true;
  });
  return lazy;
}

/// Small phone (iPhone SE) with the keyboard up; no field in a lazy list;
/// typed text survives scrolling down and back.
Future<void> expectFormSafe(WidgetTester tester, String name) async {
  final fields = find.byType(EditableText, skipOffstage: false);
  expect(fields, findsWidgets, reason: name);
  for (final e in fields.evaluate()) {
    expect(inLazyList(e), isFalse, reason: '$name: lazy list');
  }
  final first = fields.first;
  await tester.ensureVisible(first);
  await tester.showKeyboard(first);
  tester.testTextInput.enterText('4242');
  await tester.pump();
  final scroll = find.byType(Scrollable).first;
  await tester.drag(scroll, const Offset(0, -3000));
  await tester.pumpAndSettle();
  await tester.drag(scroll, const Offset(0, 3000));
  await tester.pumpAndSettle();
  final kept = tester.widget<EditableText>(
    find.byType(EditableText, skipOffstage: false).first,
  );
  expect(kept.controller.text, isNotEmpty, reason: name);
  expect(tester.takeException(), isNull);
}

void smallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = const FakeViewPadding(bottom: 216);
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('add card form is not lazy', (tester) async {
    smallPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: AddCardPage(
          cards: SavedCardsController(store: MemorySavedCardsStore()),
          now: DateTime(2026, 12, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectFormSafe(tester, 'add card');
  });

  testWidgets('contact change form is not lazy', (tester) async {
    smallPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ContactChangePage(
          kind: ContactKind.email,
          post: (path, body) async => <String, dynamic>{},
          onSaved: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectFormSafe(tester, 'contact change');
  });
}
