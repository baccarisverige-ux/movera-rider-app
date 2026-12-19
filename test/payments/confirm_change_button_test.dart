// Mock-up (a) v5: the Confirm change button. Phases in order, centred
// shrink, one haptic at the opening (platform channel), no sound, reduced
// motion, a double tap sends one request, an error returns to black.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/features/payments/presentation/confirm_change_button.dart';
import 'package:movera_rider/l10n/l10n.dart';

Widget _app(Widget child, {bool reduced = false}) => MediaQuery(
  data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduced),
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: Padding(padding: const EdgeInsets.all(24), child: child),
      ),
    ),
  ),
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late List<MethodCall> platform;
  setUp(() {
    platform = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platform.add(call);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  int haptics() =>
      platform.where((c) => c.method == 'HapticFeedback.vibrate').length;
  int sounds() => platform.where((c) => c.method == 'SystemSound.play').length;

  final shape = find.byKey(const ValueKey('confirm-change-shape'));
  final button = find.byKey(const ValueKey('confirm-change-button'));

  testWidgets('phases in order; centred shrink; one haptic; no sound; '
      'done after about 1.5 s', (t) async {
    final phases = <ConfirmChangePhase>[];
    var calls = 0;
    var done = 0;
    final answer = Completer<void>();
    await t.pumpWidget(
      _app(
        ConfirmChangeButton(
          enabled: true,
          onConfirm: () {
            calls++;
            return answer.future;
          },
          onPhase: phases.add,
          onDone: () => done++,
        ),
      ),
    );
    expect(find.text('Confirm change'), findsOneWidget);
    final centre = t.getCenter(shape);
    final fullWidth = t.getSize(shape).width;
    await t.tap(button);
    await t.tap(button); // double tap
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    expect(t.getSize(shape).width, lessThan(fullWidth));
    expect(t.getCenter(shape).dx, closeTo(centre.dx, 0.5));
    await t.pump(const Duration(milliseconds: 250));
    expect(t.getSize(shape).width, 52);
    expect(
      find.byKey(const ValueKey('confirm-change-spinner')),
      findsOneWidget,
    );
    answer.complete();
    await t.pump();
    // At least 1.2 s of spinner from the press.
    await t.pump(const Duration(milliseconds: 500));
    expect(
      find.byKey(const ValueKey('confirm-change-spinner')),
      findsOneWidget,
    );
    expect(haptics(), 0);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Payment method changed'), findsOneWidget);
    expect(haptics(), 1);
    await t.pump(const Duration(milliseconds: 600));
    expect(t.getSize(shape).width, fullWidth);
    final box = t.widget<AnimatedContainer>(shape).decoration! as BoxDecoration;
    expect(box.color, ConfirmChangeButton.green);
    expect(done, 0);
    await t.pump(const Duration(milliseconds: 1600));
    expect(done, 1);
    expect(calls, 1);
    expect(haptics(), 1);
    expect(sounds(), 0);
    expect(phases, [
      ConfirmChangePhase.shrinking,
      ConfirmChangePhase.waiting,
      ConfirmChangePhase.success,
    ]);
  });

  testWidgets('an error returns to black Confirm change, no haptic', (t) async {
    Object? error;
    await t.pumpWidget(
      _app(
        ConfirmChangeButton(
          enabled: true,
          onConfirm: () async => throw StateError('declined'),
          onError: (e) => error = e,
        ),
      ),
    );
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(error, isA<StateError>());
    expect(find.text('Confirm change'), findsOneWidget);
    final box = t.widget<AnimatedContainer>(shape).decoration! as BoxDecoration;
    expect(box.color, ConfirmChangeButton.black);
    expect(haptics(), 0);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('disabled: no request', (t) async {
    var calls = 0;
    await t.pumpWidget(
      _app(ConfirmChangeButton(enabled: false, onConfirm: () async => calls++)),
    );
    await t.tap(button);
    await t.pumpAndSettle();
    expect(calls, 0);
    final box = t.widget<AnimatedContainer>(shape).decoration! as BoxDecoration;
    expect(box.color, ConfirmChangeButton.disabled);
  });

  testWidgets('reduced motion: no shrink or spring, same end state', (t) async {
    var done = 0;
    await t.pumpWidget(
      _app(
        ConfirmChangeButton(
          enabled: true,
          onConfirm: () async {},
          onDone: () => done++,
        ),
        reduced: true,
      ),
    );
    final fullWidth = t.getSize(shape).width;
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 100));
    expect(t.getSize(shape).width, fullWidth);
    await t.pump(const Duration(milliseconds: 1200));
    expect(find.text('Payment method changed'), findsOneWidget);
    expect(t.getSize(shape).width, fullWidth);
    expect(haptics(), 1);
    await t.pump(const Duration(milliseconds: 1500));
    expect(done, 1);
  });
}
