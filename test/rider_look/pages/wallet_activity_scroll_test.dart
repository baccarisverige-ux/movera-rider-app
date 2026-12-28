// Owner 2026-12-25 ("Wallet activité could scroll it independant", "Make
// movement smoothly and build"): on Wallet & Payments only the rows under
// "Wallet activity" scroll; where fewer than three fit, the whole page does.
import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoScrollbar;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/config/demo_features.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_bar_page.dart';
import 'package:movera_rider/features/home/presentation/widgets/rider_tab_scope.dart';
import 'package:movera_rider/features/wallet/domain/wallet_history.dart';
import 'package:movera_rider/features/wallet/domain/wallet_ledger.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_activity_scroll.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_history_section.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../../ride_selection/real_fonts.dart';
import 'page_look.dart';

/// The server's pages: [size] entries each, [pages] of them.
class _Pages implements WalletHistorySource {
  _Pages({this.size = 12, this.pages = 2});

  final int size;
  final int pages;
  final asked = <String?>[];
  bool fail = false;
  Completer<void>? gate;

  @override
  Future<WalletHistoryPage> load({String? cursor}) async {
    asked.add(cursor);
    await gate?.future;
    if (fail) throw StateError('no server');
    final page = cursor == null ? 0 : int.parse(cursor);
    return WalletHistoryPage(
      items: [
        for (var i = page * size; i < (page + 1) * size; i++)
          WalletHistoryEntry(
            id: 'e$i',
            kind: i.isEven ? 'refund' : 'fee',
            amount: Money(i.isEven ? 4000 : -6500),
            at: DateTime(2026, 12, 20).subtract(Duration(hours: 7 * i)),
          ),
      ],
      nextCursor: page + 1 < pages ? '${page + 1}' : null,
    );
  }
}

Future<void> _ledger(int count) async {
  FlutterSecureStorage.setMockInitialValues({});
  DemoFeatures.debugOverride = false;
  final ledger = AppScope.instance.wallet..clear();
  addTearDown(() {
    DemoFeatures.debugOverride = null;
    ledger.clear();
  });
  for (var i = count - 1; i >= 0; i--) {
    ledger.add(
      WalletEntry(
        id: 'e$i',
        kind: i.isEven ? WalletEntryKind.debtPaid : WalletEntryKind.fee,
        amountMinor: i.isEven ? 6500 : -6500,
        at: DateTime(2026, 12, 14, 9, 51).subtract(Duration(hours: 11 * i)),
      ),
    );
  }
}

/// The page as the bottom bar's tab, with [count] rows.
LookPage _tab([int count = 24]) => LookPage(
  'wallet_activity',
  () => RiderTabScope(
    goHome: () {},
    child: Theme(
      data: ThemeData(
        platform: TargetPlatform.iOS,
        scaffoldBackgroundColor: Colors.white,
      ),
      child: const RiderTabBarPage(child: WalletAndPaymentsScreen()),
    ),
  ),
  before: () => _ledger(count),
);

/// The Wallet tab alone, from [source].
LookPage _from(_Pages source) => LookPage(
  'wallet_activity',
  () => Scaffold(
    body: SafeArea(child: WalletHome(embedded: true, history: source)),
  ),
  before: () => _ledger(0),
);

final _list = find.byKey(const ValueKey('wallet-activity-list'));
final _more = find.byKey(const ValueKey('wallet-history-more'));
Finder _row(int i) => find.byKey(ValueKey('wallet-history-e$i'));
ScrollPosition _scrollIn(WidgetTester t, Finder box) => t
    .state<ScrollableState>(
      find.descendant(of: box, matching: find.byType(Scrollable)).first,
    )
    .position;
ScrollPosition _rows(WidgetTester t) => _scrollIn(t, _list);
ScrollPosition _page(WidgetTester t) =>
    _scrollIn(t, find.byKey(const ValueKey('wallet-tab-e')));
Finder get _heading => find.text(L10n.current.walletHistoryTitle);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });

  for (final language in ['en', 'sv', 'fr']) {
    testWidgets('$language: only the rows move, all above stays', (t) async {
      await pumpLook(t, _tab(), language: language);
      final still = [
        _heading,
        find.text(L10n.current.walletTabTitle),
        find.text(L10n.current.moveraBalance.toUpperCase()),
        find.byKey(const ValueKey('wallet-tab-track')),
      ].where((f) => f.evaluate().isNotEmpty).toList();
      expect(still.length, greaterThanOrEqualTo(3));
      final before = [for (final f in still) t.getRect(f)];
      final row = t.getTopLeft(_row(1)).dy;
      expect(_page(t).maxScrollExtent, 0);

      await t.drag(_list, const Offset(0, -70), touchSlopY: 0);
      await t.pump();
      expect(t.getTopLeft(_row(1)).dy, lessThan(row - 40));
      expect([for (final f in still) t.getRect(f)], before);

      // A finger on the part above moves nothing.
      await t.pumpAndSettle();
      final at = _rows(t).pixels;
      await t.drag(still[1], const Offset(0, -200));
      await t.pumpAndSettle();
      expect(_rows(t).pixels, at);
      expect([for (final f in still) t.getRect(f)], before);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a fling goes on by itself; both ends give and come back', (
    t,
  ) async {
    await pumpLook(t, _tab(40));
    expect(_rows(t).physics, isA<BouncingScrollPhysics>());
    await t.fling(_list, const Offset(0, -120), 1500);
    final left = _rows(t).pixels;
    await t.pump(const Duration(milliseconds: 16));
    await t.pump(const Duration(milliseconds: 300));
    expect(_rows(t).pixels, greaterThan(left + 100));
    await t.pumpAndSettle();

    for (final end in [_rows(t).minScrollExtent, _rows(t).maxScrollExtent]) {
      _rows(t).jumpTo(end);
      await t.pump();
      final down = end == 0;
      final finger = await t.startGesture(t.getCenter(_list));
      await finger.moveBy(Offset(0, down ? 30 : -30));
      await finger.moveBy(Offset(0, down ? 80 : -80));
      await t.pump();
      final over = _rows(t).pixels;
      expect(down ? over < end : over > end, isTrue, reason: '$end: $over');
      await finger.up();
      await t.pumpAndSettle();
      expect(_rows(t).pixels, closeTo(_rows(t).pixels.clamp(0, 9999), .5));
      expect(_rows(t).outOfRange, isFalse);
    }
  });

  testWidgets('the soft edge under the heading grows with the first points', (
    t,
  ) async {
    await pumpLook(t, _tab());
    double shown() {
      final box = t.widget<DecoratedBox>(
        find.byKey(const ValueKey('wallet-activity-edge')),
      );
      final sky = (box.decoration as BoxDecoration).gradient! as LinearGradient;
      return sky.colors.first.a;
    }

    expect(shown(), 0);
    for (final (at, want) in [
      (4.0, .25),
      (8.0, .5),
      (16.0, 1.0),
      (90.0, 1.0),
    ]) {
      _rows(t).jumpTo(at);
      await t.pump();
      expect(shown(), closeTo(want, .01), reason: '$at');
    }
    expect(find.byType(CupertinoScrollbar), findsOneWidget);
  });

  testWidgets('the last row comes to rest above the bottom bar', (t) async {
    await pumpLook(t, _tab());
    _rows(t).jumpTo(_rows(t).maxScrollExtent);
    await t.pumpAndSettle();
    _rows(t).jumpTo(_rows(t).maxScrollExtent);
    await t.pump();
    final end = t.getTopLeft(
      find.byKey(const ValueKey('rider-tab-page-content-end')),
    );
    expect(t.getRect(_row(23)).bottom, lessThanOrEqualTo(end.dy - 20));
  });

  testWidgets('more rows come at the end; the place does not jump', (t) async {
    final source = _Pages();
    await pumpLook(t, _from(source));
    await t.dragUntilVisible(_more, _list, const Offset(0, -80));
    await t.pumpAndSettle();
    final at = _rows(t).pixels;
    final last = t.getRect(_row(11));
    source.gate = Completer();
    await t.tap(_more);
    await t.pump();
    expect(t.getRect(_row(11)), last);
    source.gate!.complete();
    await t.pump();
    await t.pump();
    expect(source.asked, [null, '1']);
    expect(_rows(t).pixels, at);
    expect(t.getRect(_row(11)), last);
    expect(_row(12), findsOneWidget);
    await t.pumpAndSettle();
    _rows(t).jumpTo(_rows(t).maxScrollExtent);
    await t.pumpAndSettle();
    expect(_more, findsNothing);
  });

  testWidgets('more rows cannot be read: said at the end, Retry reads them', (
    t,
  ) async {
    final source = _Pages();
    await pumpLook(t, _from(source));
    await t.dragUntilVisible(_more, _list, const Offset(0, -80));
    await t.pumpAndSettle();
    source.fail = true;
    await t.tap(_more);
    await t.pumpAndSettle();
    source.fail = false;
    await t.dragUntilVisible(
      find.text(L10n.current.retry),
      _list,
      const Offset(0, -40),
    );
    await t.pumpAndSettle();
    expect(find.text(L10n.current.walletHistoryLoadFailed), findsOneWidget);
    await t.tap(find.text(L10n.current.retry));
    await t.pumpAndSettle();
    expect(source.asked, [null, '1', '1']);
    expect(_row(12), findsOneWidget);
  });

  for (final (name, width, height, text) in const [
    ('320 wide', 320.0, 568.0, 1.0),
    ('large text', 402.0, 874.0, 2.0),
    ('320 wide, the largest text', 320.0, 568.0, 3.12),
  ]) {
    testWidgets('$name: too little room, the whole page scrolls as one and '
        'all of it is reached', (t) async {
      await pumpLook(
        t,
        _tab(),
        language: 'fr',
        width: width,
        height: height,
        text: text,
      );
      expect(_page(t).maxScrollExtent, greaterThan(0));
      expect(_rows(t).maxScrollExtent, 0);
      final title = t.getTopLeft(find.text(L10n.current.walletTabTitle)).dy;
      // The middle of what shows between the tabs and the bottom bar.
      final shows = t
          .getRect(find.byKey(const ValueKey('wallet-tab-e')))
          .intersect(Offset.zero & Size(width, height));
      await t.dragFrom(shows.center, const Offset(0, -90));
      await t.pump();
      expect(
        t.getTopLeft(find.text(L10n.current.walletTabTitle)).dy,
        lessThan(title),
      );
      await t.pumpAndSettle();
      _page(t).jumpTo(_page(t).maxScrollExtent);
      await t.pump();
      final end = t.getTopLeft(
        find.byKey(const ValueKey('rider-tab-page-content-end')),
      );
      expect(t.getRect(_row(23)).bottom, lessThanOrEqualTo(end.dy - 20));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the room goes and comes back (the keyboard): one scroll, then '
      'the rows alone again', (t) async {
    await pumpLook(t, _tab());
    expect(_page(t).maxScrollExtent, 0);
    t.view.physicalSize = const Size(402, 560);
    await t.pump();
    expect(_page(t).maxScrollExtent, greaterThan(0));
    t.view.physicalSize = const Size(402, 874);
    await t.pump();
    expect(_page(t).maxScrollExtent, 0);
    expect(_rows(t).maxScrollExtent, greaterThan(0));
    expect(t.takeException(), isNull);
  });

  testWidgets('smooth: the rows are built one by one, and a move neither '
      'builds nor draws anything above the list', (t) async {
    var built = 0;
    var drawn = 0;
    final source = _Pages(size: 400, pages: 1);
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WalletActivityScroll(
            top: Builder(
              builder: (_) {
                built++;
                return CustomPaint(
                  painter: _Count(() => drawn++),
                  size: const Size(400, 200),
                );
              },
            ),
            rows: WalletHistorySection(source: source, ownScroll: true),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    int rows() => find
        .byWidgetPredicate(
          (w) => '${w.key}'.contains('wallet-history-e'),
          skipOffstage: false,
        )
        .evaluate()
        .length;
    expect(rows(), lessThan(30));
    final (b, d) = (built, drawn);
    await t.fling(_list, const Offset(0, -300), 4000);
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(rows(), lessThan(30));
    }
    expect(_rows(t).pixels, greaterThan(800));
    expect((built, drawn), (b, d));
    await t.pumpAndSettle();
  });

  for (final (name, at) in [('start', 0.0), ('middle', .45), ('end', 1.0)]) {
    testWidgets('picture: $name', (t) async {
      await pumpLook(t, _tab(16));
      // To the end first: the rows' real height is known then.
      _rows(t).jumpTo(_rows(t).maxScrollExtent);
      await t.pumpAndSettle();
      _rows(t).jumpTo(_rows(t).maxScrollExtent * at);
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      // At rest the thin bar is gone.
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/wallet_activity_$name.png'),
      );
    });
  }
}

class _Count extends CustomPainter {
  _Count(this.onPaint);
  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_Count old) => false;
}
