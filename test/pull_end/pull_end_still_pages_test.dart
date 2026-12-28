// The pages without a list of their own (owner 2026-12-25: every page pulls):
// the message moves, the buttons stand still, and large words scroll.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/movera_scroll_behavior.dart';
import 'package:movera_rider/features/content/presentation/content_gate.dart';
import 'package:movera_rider/features/ride_selection/presentation/checking_area_view.dart';
import 'package:movera_rider/features/ride_selection/presentation/not_here_view.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/deferred_screen.dart';

import '../ride_selection/real_fonts.dart';

final _pages = <String, (Widget Function(), Finder)>{
  'NotHereView': (
    () => const NotHereView(),
    find.byKey(const ValueKey('not-here-change-pickup')),
  ),
  'CheckingAreaView': (
    () => CheckingAreaView(zones: AppScope.instance.zones),
    find.byIcon(Icons.arrow_back),
  ),
  'UpdateRequiredScreen': (
    () => UpdateRequiredScreen(onOpenStore: () {}, onCallSos: () {}),
    find.byKey(const Key('content-open-store')),
  ),
  'DeferredScreen': (
    () => DeferredScreen(
      load: () async => throw StateError('offline'),
      builder: (_) => const SizedBox(),
    ),
    find.byKey(const ValueKey('deferred-screen-back')),
  ),
};

Future<void> _open(
  WidgetTester t,
  Widget page, {
  required Size size,
  double text = 1,
  String locale = 'en',
}) async {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(top: 20, bottom: 34);
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(
    MaterialApp(
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      scrollBehavior: const MoveraScrollBehavior(),
      home: page,
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(loadRealFonts);

  for (final MapEntry(key: name, value: (page, button)) in _pages.entries) {
    testWidgets('$name: the message moves, the button stands still', (t) async {
      await _open(t, page(), size: const Size(402, 874));
      final message = find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byWidgetPredicate(
              (w) => w is Text || w is Icon || w is CircularProgressIndicator,
            ),
          )
          .first;
      final (messageAt, buttonAt) = (t.getCenter(message), t.getRect(button));
      final finger = await t.startGesture(const Offset(201, 480));
      for (var i = 0; i < 12; i++) {
        await finger.moveBy(const Offset(0, -10));
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(t.getCenter(message).dy, lessThan(messageAt.dy - 40));
      expect(t.getRect(button), buttonAt);
      await finger.up();
      for (var i = 0; i < 80; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(t.getCenter(message), messageAt);
      await t.pumpWidget(const SizedBox());
    });

    for (final locale in ['en', 'sv', 'fr']) {
      for (final text in [2.0, 3.12]) {
        testWidgets('$name: 320 x 568, $locale, words x$text', (t) async {
          await _open(
            t,
            page(),
            size: const Size(320, 568),
            text: text,
            locale: locale,
          );
          expect(t.takeException(), isNull);
          final box = t.getRect(button);
          expect(box.top, greaterThanOrEqualTo(0));
          expect(box.bottom, lessThanOrEqualTo(568));
          await t.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
