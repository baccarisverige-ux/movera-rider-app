// Owner 2026-12-27 (APPROVED-wallet-switch): the white pill glides between
// Wallet and Payments and the page follows; with "reduce motion" nothing
// glides. Red before: the pill and the page jumped.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/features/wallet/presentation/wallet_tab_switch.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _pill = find.byKey(const ValueKey('wallet-tab-pill'));
final _track = find.byKey(const ValueKey('wallet-tab-track'));
Finder _tab(int i) => find.byKey(ValueKey('wallet-tab-$i'));

Future<void> _pump(
  WidgetTester t, {
  bool still = false,
  double text = 1,
}) async {
  t.view.physicalSize = const Size(402, 874);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  L10n.use('en');
  await t.pumpWidget(
    MaterialApp(
      theme: moveraTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: still,
          textScaler: TextScaler.linear(text),
        ),
        child: child!,
      ),
      home: const WalletAndPaymentsScreen(initialTab: 1),
    ),
  );
  await t.pumpAndSettle();
}

/// How strongly the page with [text] is painted.
double _seen(WidgetTester t, String text) => t
    .widgetList<Opacity>(
      find.ancestor(
        of: find.text(text, skipOffstage: false),
        matching: find.byType(Opacity),
      ),
    )
    .fold(1, (a, o) => a * o.opacity);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('the pill glides inside the track, the pages cross over', (
    t,
  ) async {
    await _pump(t);
    final track = t.getRect(_track);
    final start = t.getRect(_pill);
    await t.tap(_tab(0));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final mid = t.getRect(_pill);
    expect(mid.left, lessThan(start.left));
    expect(mid.left, greaterThan(track.left));
    expect(mid.width, greaterThan(start.width), reason: 'longer on its way');
    expect(_seen(t, 'Payment methods'), lessThan(1));
    expect(_seen(t, 'Your wallet'), inExclusiveRange(0, 1));
    for (var i = 0; i < 30; i++) {
      final r = t.getRect(_pill);
      expect(r.left, greaterThanOrEqualTo(track.left - .01));
      expect(r.right, lessThanOrEqualTo(track.right + .01));
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.pumpAndSettle();
    expect(t.getRect(_pill).left, closeTo(track.left, .01));
    expect(t.getRect(_pill).width, closeTo(track.width / 2, .01));
    expect(_seen(t, 'Your wallet'), 1);
    expect(find.text('Payment methods'), findsNothing);
  });

  testWidgets('a tap back on the way: the pill turns where it is', (t) async {
    await _pump(t);
    await t.tap(_tab(0));
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    final before = t.getRect(_pill).left;
    await t.tap(_tab(1));
    await t.pump();
    // Only its extra length may go at once.
    expect(t.getRect(_pill).left, closeTo(before, 17));
    await t.pumpAndSettle();
    expect(t.getRect(_pill).right, closeTo(t.getRect(_track).right, .01));
    expect(find.text('Payment methods'), findsOneWidget);
    expect(find.text('Your wallet'), findsNothing);
  });

  testWidgets('reduce motion: the other tab is there at once', (t) async {
    await _pump(t, still: true);
    await t.tap(_tab(0));
    await t.pump();
    expect(t.getRect(_pill).left, closeTo(t.getRect(_track).left, .01));
    expect(_seen(t, 'Your wallet'), 1);
    expect(find.text('Payment methods'), findsNothing);
  });

  testWidgets('during the glide only the chosen page takes taps and is read', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await _pump(t);
    await t.tap(_tab(0));
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    expect(find.text('Payment methods').hitTestable(), findsNothing);
    expect(find.semantics.byLabel('Payment methods'), findsNothing);
    expect(find.semantics.byLabel('Your wallet'), findsOne);
    await t.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('large text: the tabs stand one above the other, each paints '
      'itself', (t) async {
    await _pump(t, text: 1.6);
    expect(_pill, findsNothing);
    Color? fill(int i) =>
        t.widget<OutlinedButton>(_tab(i)).style!.backgroundColor!.resolve({});
    expect([fill(0), fill(1)], [Colors.transparent, Colors.white]);
    await t.tap(_tab(0));
    await t.pumpAndSettle();
    expect([fill(0), fill(1)], [Colors.white, Colors.transparent]);
    expect(t.takeException(), isNull);
  });

  test('the spring starts at 0, ends at 1 and only just swings over', () {
    expect(WalletTabMove.spring(0), 0);
    expect(WalletTabMove.spring(1), 1);
    for (var i = 0; i <= 100; i++) {
      expect(WalletTabMove.spring(i / 100), inInclusiveRange(0, 1.05));
    }
  });

  testWidgets('no wallet drawing at the top; the lighter grey only here', (
    t,
  ) async {
    await _pump(t);
    expect(
      find.byWidgetPredicate(
        (w) => w is RiderStickerIcon && w.sticker == RiderSticker.wallet,
        skipOffstage: false,
      ),
      findsNothing,
    );
    final card = t.widget<Material>(
      find
          .descendant(
            of: find.byType(RiderGreyCard).first,
            matching: find.byType(Material),
          )
          .first,
    );
    expect(card.color, const Color(0xFFF8F8FB));
    await t.pumpWidget(
      const MaterialApp(home: RiderGreyCard(child: SizedBox(height: 40))),
    );
    expect(
      t.widget<Material>(find.byType(Material).first).color,
      const Color(0xFFF1F2F7),
    );
  });
}
