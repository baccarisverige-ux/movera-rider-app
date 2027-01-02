import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/home/presentation/widgets/liquid_glass_nav.dart';
import 'package:movera_rider/features/home/presentation/widgets/native_glass_tab_bar.dart';

/// APPLEBAR step 3 (safety pieces on the first bar, no size or position
/// change): today's bar while the system bar is made and after a failure;
/// error rules; the hidden bar takes no taps and is not read out; switch.
void main() {
  setUp(NativeGlassTabBar.debugResetFailure);
  tearDown(() {
    for (var id = 0; id < 200; id++) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            MethodChannel('movera/glass_tab_bar_$id'),
            null,
          );
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, null);
    NativeGlassTabBar.debugSupported = null;
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugResetFailure();
    debugDefaultTargetPlatformOverride = null;
  });

  const today = SizedBox(key: ValueKey('today-bar'), height: 52);
  final view = find.byType(UiKitView);
  final todayBar = find.byKey(const ValueKey('today-bar'));

  Widget bar(int sel) => MaterialApp(
    home: Align(
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: 340,
        height: 62,
        child: AdaptiveGlassTabBar(
          native: (_) => NativeGlassTabBar(
            selectedIndex: sel,
            fallback: today,
            entries: [
              for (final l in ['Home', 'Payment'])
                LiquidGlassNavEntry(
                  iconAsset: 'assets/icons/solar_home.svg',
                  label: l,
                  onTap: () {},
                ),
            ],
          ),
          fallback: today,
        ),
      ),
    ),
  );

  /// A fake native measure: an 83 pt bar pinned to the bottom of the slot,
  /// its glass from y 772 (window 874).
  const measure = <String, Object?>{
    'windowHeight': 874.0,
    'barX': 0.0,
    'barY': 760.0,
    'barW': 340.0,
    'barH': 83.0,
    'glassX': 4.0,
    'glassY': 772.0,
    'glassW': 332.0,
    'glassH': 62.0,
    'viewX': 0.0,
    'viewY': 781.0,
    'viewW': 340.0,
    'viewH': 62.0,
    'glassFound': 1.0,
  };

  void answerMeasure(WidgetTester t) {
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (call) async => call.method == 'measure' ? measure : null,
      );
    }
  }

  void views(WidgetTester t, Future<Object?> Function() create) {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    NativeGlassTabBar.enabled = true;
    NativeGlassTabBar.debugSupported = true;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) => call.method == 'create' ? create() : Future.value(),
    );
    answerMeasure(t);
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(NativeGlassTabBar.hardTimeout);
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> icons(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
  }

  testWidgets('created: the view fills the slot as on 4be92469, today\'s '
      'bar gone', (t) async {
    views(t, () async => null);
    await t.pumpWidget(bar(0));
    await icons(t);
    expect(view, findsOneWidget);
    expect(todayBar, findsNothing);
    expect(t.getSize(view), const Size(340, 62));
    // APPLEBAR 1.1: the one bar top = window height - glass top.
    expect(NativeGlassTabBar.barTop.value, 874.0 - 772.0);
    await end(t);
    expect(NativeGlassTabBar.barTop.value, isNull);
  });

  testWidgets('created but no measure answer -> today\'s bar; the hidden '
      'view stays past the soft 2 s, dropped for the session only after the '
      'hard timeout (Fable A)', (t) async {
    views(t, () async => null);
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (_) async => null,
      );
    }
    await t.pumpWidget(bar(0));
    await icons(t);
    expect(todayBar, findsOneWidget);
    await t.pump(NativeGlassTabBar.createTimeout);
    await t.pump();
    expect(view, findsOneWidget);
    expect(todayBar, findsOneWidget);
    expect(NativeGlassTabBar.inUse, isTrue);
    await t.pump(NativeGlassTabBar.hardTimeout);
    await t.pump();
    expect(view, findsNothing);
    expect(todayBar, findsOneWidget);
    expect(NativeGlassTabBar.barTop.value, isNull);
    expect(NativeGlassTabBar.inUse, isFalse);
    await end(t);
  });

  testWidgets('slow cold start: the first measure after the soft timeout '
      'still brings the system bar in (Fable A)', (t) async {
    views(t, () async => null);
    final first = Completer<Object?>();
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (call) => call.method == 'measure' ? first.future : Future.value(),
      );
    }
    await t.pumpWidget(bar(0));
    await icons(t);
    await t.pump(NativeGlassTabBar.createTimeout);
    await t.pump(const Duration(seconds: 3));
    expect(todayBar, findsOneWidget);
    first.complete(measure);
    await t.pump();
    await t.pump();
    expect(view, findsOneWidget);
    expect(todayBar, findsNothing);
    expect(NativeGlassTabBar.barTop.value, 874.0 - 772.0);
    await end(t);
  });

  testWidgets('fix 4: the slot uses 83 pt only before the first measure; '
      'then the reported bar frame height', (t) async {
    views(t, () async => null);
    final tall = Map<String, Object?>.of(measure)..['barH'] = 95.0;
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (call) async => call.method == 'measure' ? tall : null,
      );
    }
    expect(NativeGlassTabBar.barFrameHeight, NativeGlassTabBar.uiTabBarHeight);
    await t.pumpWidget(bar(0));
    await icons(t);
    expect(NativeGlassTabBar.barFrameHeight, 95.0);
    await end(t);
    expect(NativeGlassTabBar.barFrameHeight, NativeGlassTabBar.uiTabBarHeight);
  });

  test('measure reader: glass top from the bottom; bad answers -> null', () {
    expect(NativeGlassTabBar.barTopFrom(measure), 102.0);
    expect(NativeGlassTabBar.barTopFrom(null), isNull);
    expect(NativeGlassTabBar.barTopFrom({'windowHeight': 874.0}), isNull);
    expect(
      NativeGlassTabBar.barTopFrom({'windowHeight': 874.0, 'glassY': 900.0}),
      isNull,
    );
  });

  testWidgets('while being made: today\'s bar shows; the hidden view takes '
      'no taps and is not read out', (t) async {
    views(t, () => Completer<Object?>().future);
    await t.pumpWidget(bar(0));
    expect(todayBar, findsOneWidget); // icons still drawing: no hole
    await icons(t);
    expect(view, findsOneWidget);
    expect(todayBar, findsOneWidget);
    T up<T extends Widget>() =>
        t.widget<T>(find.ancestor(of: view, matching: find.byType(T)).first);
    expect(up<IgnorePointer>().ignoring, isTrue);
    expect(up<ExcludeSemantics>().excluding, isTrue);
    expect(up<Opacity>().opacity, NativeGlassTabBar.hiddenOpacity);
    await end(t);
  });

  testWidgets('never created -> today\'s bar; after the hard timeout '
      'for the session', (t) async {
    views(t, () => Completer<Object?>().future);
    await t.pumpWidget(bar(0));
    await icons(t);
    await t.pump(NativeGlassTabBar.createTimeout);
    expect(todayBar, findsOneWidget);
    expect(NativeGlassTabBar.inUse, isTrue);
    await t.pump(NativeGlassTabBar.hardTimeout);
    await t.pump();
    expect(view, findsNothing);
    expect(todayBar, findsOneWidget);
    expect(NativeGlassTabBar.inUse, isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(bar(1));
    await icons(t);
    expect(view, findsNothing);
    await end(t);
  });

  testWidgets('created late (after the soft timer) -> the system bar comes '
      'in once measured (Fable A: a slow cold start keeps the bar)', (t) async {
    final answer = Completer<Object?>();
    views(t, () => answer.future);
    await t.pumpWidget(bar(0));
    await icons(t);
    await t.pump(NativeGlassTabBar.createTimeout);
    answer.complete(null);
    await t.pump();
    await t.pump();
    expect(view, findsOneWidget);
    expect(todayBar, findsNothing);
    await end(t);
  });

  testWidgets('channel throws while shown -> today\'s bar', (t) async {
    views(t, () async => null);
    await t.pumpWidget(bar(0));
    await icons(t);
    expect(NativeGlassTabBar.barTop.value, isNotNull);
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (_) async => throw PlatformException(code: 'gone'),
      );
    }
    await t.pumpWidget(bar(1));
    await t.pump();
    await t.pump();
    expect(todayBar, findsOneWidget);
    expect(view, findsNothing);
    // The failure gives the bar top back to today's bar.
    expect(NativeGlassTabBar.barTop.value, isNull);
    await end(t);
  });

  testWidgets('an error after dispose (log out) does not count: built '
      'again -> still the system bar', (t) async {
    views(t, () async => null);
    for (var i = 0; i < 200; i++) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel('movera/glass_tab_bar_$i'),
        (call) async {
          if (call.method == 'measure') return measure;
          await Future<void>.delayed(const Duration(milliseconds: 100));
          throw MissingPluginException('view gone');
        },
      );
    }
    await t.pumpWidget(bar(0));
    await icons(t);
    await t.pumpWidget(bar(1)); // "select" in flight
    await t.pumpWidget(const SizedBox()); // disposed
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpWidget(bar(0));
    await icons(t);
    expect(view, findsOneWidget);
    expect(todayBar, findsNothing);
    expect(NativeGlassTabBar.inUse, isTrue);
    await end(t);
  });

  testWidgets('switch off -> today\'s bar', (t) async {
    views(t, () async => null);
    NativeGlassTabBar.enabled = false;
    await t.pumpWidget(bar(0));
    await icons(t);
    expect(view, findsNothing);
    expect(todayBar, findsOneWidget);
    expect(NativeGlassTabBar.inUse, isFalse);
    await end(t);
  });
}
