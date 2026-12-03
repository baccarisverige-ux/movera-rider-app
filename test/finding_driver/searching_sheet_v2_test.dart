import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/config/rider_app_config.dart';
import 'package:movera_rider/core/config/searching_sheet_settings.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/movera_park_game.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_card_stack.dart';
import 'package:movera_rider/features/finding_driver/presentation/searching/searching_sheet_parts.dart';
import 'package:movera_rider/l10n/l10n.dart';

/// v0.18.192 (owner 2026-11-30 "Ok so now build", contract.json#searchingSheet):
/// the searching sheet v2 parts. Failed first (no settings, no widgets).
Widget _app(Widget child) => MaterialApp(
  locale: const Locale('sv'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: SingleChildScrollView(
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  ),
);

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    L10n.use('sv');
  });
  tearDownAll(() => L10n.use('en'));

  group('settings', () {
    test('defaults: 10 s one round, game on, owner order safety first', () {
      const s = SearchingSheetSettings();
      expect(s.autoAdvanceSeconds, 10);
      expect(s.gameOn, isTrue);
      expect(s.shown.map((c) => c.id), ['safety', 'payment', 'places', 'game']);
      expect(s.cards.first.titleIn('sv'), 'Din trygghet');
    });

    test('read from the rider document: order, off cards, game off', () {
      final s = SearchingSheetSettings.fromWire({
        'autoAdvanceSeconds': 0,
        'gameOn': false,
        'popupImage': 'https://cdn.test/a.jpg',
        'cards': [
          {
            'id': 'places',
            'title': {'sv': 'Hem'},
          },
          {'id': 'payment', 'on': false},
          {'id': 'bad'},
        ],
      });
      expect(s.autoAdvanceSeconds, 0);
      expect(s.popupImage, 'https://cdn.test/a.jpg');
      expect(s.shown.map((c) => c.id), ['places', 'safety']);
      expect(s.shown.first.titleIn('sv'), 'Hem');
      expect(s.shown.first.titleIn('en'), 'Save your places');
      expect(
        SearchingSheetSettings.fromWire({'popupImage': 'http://x'}).popupImage,
        isNull,
      );
    });

    test('RiderAppConfig carries searchingSheet', () {
      final cfg = RiderAppConfig.fromJson({
        'version': 1,
        'zoneId': 'Z001',
        'currency': 'SEK',
        'searchingSheet': {'autoAdvanceSeconds': 7},
      });
      if (cfg != null) expect(cfg.searchingSheet.autoAdvanceSeconds, 7);
    });
  });

  testWidgets(
    'raise row: closed by default, opens chips, Höj raises the picked step',
    (tester) async {
      int? raised;
      await tester.pumpWidget(
        _app(
          RaiseBidRow(
            priceText: '259 kr',
            steps: const [20, 40, 60],
            stepLabel: (s) => '+$s kr',
            onRaise: (s) => raised = s,
          ),
        ),
      );
      expect(
        find.textContaining(
          'Lägg till pengar för snabbare upphämtning',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('raise-bid-step-40')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('raise-bid-toggle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('raise-bid-step-40')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('raise-bid-confirm')));
      await tester.pumpAndSettle();
      expect(raised, 40);
      expect(find.byKey(const ValueKey('raise-bid-step-40')), findsNothing);
    },
  );

  testWidgets('address card: + Stopp and ••• call their flows', (tester) async {
    var stop = 0, menu = 0;
    await tester.pumpWidget(
      _app(
        SearchAddressCard(
          category: 'Movera',
          meetAt: 'Möt vid Klockarvägen 35',
          payLine: 'Betala i bilen · 259 kr',
          onAddStop: () => stop++,
          onMenu: () => menu++,
        ),
      ),
    );
    expect(find.text('+ Stopp'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('search-add-stop-chip')));
    await tester.tap(find.byKey(const ValueKey('search-more-menu')));
    expect((stop, menu), (1, 1));
  });

  testWidgets('progress line is green', (tester) async {
    await tester.pumpWidget(_app(const SearchProgressLine(value: 0.5)));
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.color, const Color(0xFF16A34A));
  });

  testWidgets(
    'stack: one round of auto-advance then stops on the first; swipe and buttons work',
    (tester) async {
      final actions = <String>[];
      final key = GlobalKey<SearchingCardStackState>();
      await tester.pumpWidget(
        _app(
          SearchingCardStack(
            key: key,
            cards: const SearchingSheetSettings().shown,
            lang: 'sv',
            onAction: actions.add,
          ),
        ),
      );
      expect(key.currentState!.index, 0);
      for (var i = 1; i <= 3; i++) {
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(key.currentState!.index, i);
      }
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(key.currentState!.index, 0, reason: 'back on the first card');
      expect(key.currentState!.autoRunning, isFalse, reason: 'one round only');
      await tester.pump(const Duration(seconds: 30));
      expect(key.currentState!.index, 0);
      await tester.drag(
        find.byKey(const ValueKey('searching-card-stack')),
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
      expect(key.currentState!.index, 1);
      await tester.tap(
        find.byKey(const ValueKey('searching-card-button-payment')),
      );
      expect(actions, ['payment']);
    },
  );

  testWidgets('stack: a touch stops the auto-advance', (tester) async {
    final key = GlobalKey<SearchingCardStackState>();
    await tester.pumpWidget(
      _app(
        SearchingCardStack(
          key: key,
          cards: const SearchingSheetSettings().shown,
          lang: 'sv',
          onAction: (_) {},
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('searching-card-stack')));
    await tester.pump(const Duration(seconds: 25));
    await tester.pumpAndSettle();
    expect(key.currentState!.index, 0);
    expect(key.currentState!.autoRunning, isFalse);
  });

  testWidgets(
    'Movera Park: 3-2-1, the car drives, a tap scores, closes when a driver accepts',
    (tester) async {
      var closed = 0;
      final key = GlobalKey<MoveraParkGameState>();
      Widget game(bool active) => _app(
        SizedBox(
          height: 420,
          child: MoveraParkGame(
            key: key,
            random: math.Random(1),
            active: active,
            onClose: () => closed++,
          ),
        ),
      );
      await tester.pumpWidget(game(true));
      expect(find.text('3'), findsOneWidget);
      expect(key.currentState!.phase, ParkPhase.countdown);
      await tester.pump(const Duration(milliseconds: 3200));
      await tester.pump(const Duration(milliseconds: 16));
      expect(key.currentState!.phase, ParkPhase.driving);
      key.currentState!.freezeDriving(key.currentState!.spot);
      await tester.tap(find.byKey(const ValueKey('park-tap-area')));
      await tester.pump();
      expect(key.currentState!.lastPoints, 100);
      expect(find.text('Perfekt!'), findsOneWidget);
      expect(find.text('Poäng 100'), findsOneWidget);
      await tester.pumpWidget(game(false));
      await tester.pump();
      expect(closed, 1);
    },
  );
}
