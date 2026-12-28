// Payment screens D-tab (owner pictures 1a-paywith-iphone.png and
// 1l-sweden-visa-selected.png, Rules mockups/payments-2026-12-15; owner "Only
// put my pic I asked"): the Wallet | Payments tab bar is a light grey track
// (#F1F1F1, 42 pt, radius 12); the SELECTED tab is WHITE with a thin BLACK
// outline (1.5 pt) and fills its half; the other one has no fill and no
// outline on the track. Both words are black, medium, 15 pt. A tap still
// switches the tab; the selected tab says so to a screen reader.
//
// Fail-before on 1d8dce2: the selected tab is a dark filled pill with white
// text, the other one white with a grey outline, no track.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/theme/app_theme.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../ride_selection/real_fonts.dart';

// Rider look 2026-12-24: new colours, round ends; sizes and places as before.
// Owner 2026-12-27: lighter; the white pill is the track's own and glides.
const _track = RiderLook.clearGround;
const _radius = 21.0;

Finder _tab(int index) => find.byKey(ValueKey('wallet-tab-$index'));

Future<void> _pump(
  WidgetTester tester, {
  int initialTab = 1,
  Size size = const Size(402, 874),
  double textScale = 1,
  String language = 'en',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  L10n.use(language);
  addTearDown(() => L10n.use('en'));
  await tester.pumpWidget(
    MaterialApp(
      // The app's own theme, so the words are in the app's font.
      theme: moveraTheme(),
      locale: Locale(language),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: WalletAndPaymentsScreen(initialTab: initialTab),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectSelected(WidgetTester tester, int selected) {
  for (final index in const [0, 1]) {
    final button = tester.widget<OutlinedButton>(_tab(index));
    final style = button.style!;
    final fill = style.backgroundColor?.resolve(<WidgetState>{});
    final side = style.side?.resolve(<WidgetState>{});
    final shape =
        style.shape?.resolve(<WidgetState>{}) as RoundedRectangleBorder?;
    expect(
      shape?.borderRadius,
      BorderRadius.circular(_radius),
      reason: 'radius',
    );
    expect(fill, Colors.transparent, reason: 'tab $index: no fill');
    expect(
      side == null || side.style == BorderStyle.none || side.width == 0,
      isTrue,
      reason: 'tab $index: no outline',
    );
    // Both words medium, 15 pt; the chosen one black, the other grey.
    final text = tester.widget<Text>(
      find.descendant(of: _tab(index), matching: find.byType(Text)),
    );
    final painted = DefaultTextStyle.of(
      tester.element(
        find.descendant(of: _tab(index), matching: find.byType(Text)),
      ),
    ).style.merge(text.style);
    expect(
      painted.color,
      index == selected ? RiderLook.ink : RiderLook.heading,
      reason: 'tab $index word',
    );
    expect(painted.fontWeight, FontWeight.w500);
    expect(painted.fontSize, 15);
    // The selected tab says so to a screen reader.
    expect(
      tester.getSemantics(_tab(index)),
      index == selected
          ? isSemantics(isSelected: true)
          : isNot(isSemantics(isSelected: true)),
      reason: 'tab $index selected semantics',
    );
  }
  // The grey track, 42 pt tall, radius 21; each tab fills its half.
  final track = find.byKey(const ValueKey('wallet-tab-track'));
  final box = tester.widget<DecoratedBox>(track).decoration as BoxDecoration;
  expect(box.color, _track);
  expect(box.borderRadius, BorderRadius.circular(_radius));
  final trackRect = tester.getRect(track);
  expect(trackRect.height, 42);
  // The drawn tab (its Material) is 42 pt; the tap target around it stays
  // at least 44 (the app's iOS tap-target rule).
  Rect drawn(int index) => tester.getRect(
    find.descendant(of: _tab(index), matching: find.byType(Material)).first,
  );
  final a = drawn(0);
  final b = drawn(1);
  expect(a.height, 42);
  expect(b.height, 42);
  expect(a.top, trackRect.top);
  expect(tester.getSize(_tab(0)).height, greaterThanOrEqualTo(44));
  expect(tester.getSize(_tab(1)).height, greaterThanOrEqualTo(44));
  expect(a.left, trackRect.left);
  // The white pill lies under the chosen tab, exactly its half.
  final pill = find.byKey(const ValueKey('wallet-tab-pill'));
  final pillLook = tester.widget<DecoratedBox>(pill).decoration;
  expect((pillLook as BoxDecoration).color, Colors.white);
  final under = tester.getRect(pill);
  expect(under.left, closeTo(drawn(selected).left, .5));
  expect(under.right, closeTo(drawn(selected).right, .5));
  expect(b.right, trackRect.right);
  expect(b.left, closeTo(a.right, 0.5), reason: 'the halves touch');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('D-tab: Payments selected (1a / 1l), then Wallet, then '
      'Payments again: a tap switches, the look follows', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);
    _expectSelected(tester, 1);
    expect(find.text('Payment methods'), findsOneWidget);
    await tester.tap(_tab(0));
    await tester.pumpAndSettle();
    _expectSelected(tester, 0);
    expect(find.text('Your wallet'), findsOneWidget);
    await tester.tap(_tab(1));
    await tester.pumpAndSettle();
    _expectSelected(tester, 1);
    handle.dispose();
  });

  testWidgets('D-tab: the track sits 19 pt from each side at 402 pt (1a)', (
    tester,
  ) async {
    await _pump(tester);
    final rect = tester.getRect(find.byKey(const ValueKey('wallet-tab-track')));
    expect(rect.left, 19);
    expect(rect.right, 402 - 19.0);
  });

  for (final lang in const ['en', 'sv', 'fr']) {
    testWidgets('D-tab 320 pt × 1.3 text ($lang): no overflow, both tabs '
        'inside the track', (tester) async {
      await _pump(
        tester,
        size: const Size(320, 640),
        textScale: 1.3,
        language: lang,
      );
      expect(tester.takeException(), isNull);
      final track = tester.getRect(
        find.byKey(const ValueKey('wallet-tab-track')),
      );
      for (final index in const [0, 1]) {
        final r = tester.getRect(
          find
              .descendant(of: _tab(index), matching: find.byType(Material))
              .first,
        );
        expect(r.left, greaterThanOrEqualTo(track.left - 0.5));
        expect(r.right, lessThanOrEqualTo(track.right + 0.5));
      }
      expect(track.right, lessThanOrEqualTo(320));
    });
  }

  group('real fonts', () {
    setUpAll(loadRealFonts);
    for (final (name, tab) in const [('payments', 1), ('wallet', 0)]) {
      testWidgets('D-tab golden: the tab bar with $name selected', (
        tester,
      ) async {
        await _pump(tester, initialTab: tab);
        await expectLater(
          find.byKey(const ValueKey('wallet-tab-track')),
          matchesGoldenFile('goldens/dtab_bar_${name}_selected.png'),
        );
      });
    }
  });
}
