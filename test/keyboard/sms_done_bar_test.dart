import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/features/auth/presentation/phone_verify.dart';
import 'package:pinput/pinput.dart';

// Owner 2026-12-04 (Fable): the iOS number pad has no return key, so the
// SMS code screen gets a white bar with one done tick on top of the
// keyboard, and only there.
class _CountingAuth extends AuthController {
  _CountingAuth({required super.auth});
  int verifies = 0;
  @override
  Future<OtpVerifyResult> verifyOtp({
    required OtpChallenge challenge,
    required String code,
  }) {
    verifies++;
    return Completer<OtpVerifyResult>().future; // stays in flight
  }
}

const _bar = ValueKey('sms-done-bar');

Future<_CountingAuth> _pump(
  WidgetTester tester, {
  double inset = 300,
  Size size = const Size(390, 844),
}) async {
  final tokens = MemoryTokenStore();
  final auth = _CountingAuth(
    auth: AuthRepository(
      api: ApiClient(
        env: const AppEnv(
          flavor: AppFlavor.test,
          apiBaseUrl: 'https://api.test.movera.invalid',
        ),
        client: InProcessMockClient(),
        tokens: tokens,
      ),
      tokens: tokens,
    ),
  );
  final challenge = (await tester.runAsync(
    () => auth.requestOtp(phone: '+46701234567'),
  ))!;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = FakeViewPadding(bottom: inset);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        home: PhoneVerification(challenge: challenge, controller: auth),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  return auth;
}

FocusNode _focus(WidgetTester tester) =>
    tester.widget<Pinput>(find.byType(Pinput)).focusNode!;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => PhoneVerification.debugWeb = false);
  tearDown(() => PhoneVerification.debugWeb = null);
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  testWidgets('iOS, code focused, keyboard up: the bar sits on the keyboard', (
    tester,
  ) async {
    await _pump(tester);
    expect(_focus(tester).hasFocus, isTrue);
    expect(find.byKey(_bar), findsOneWidget);
    expect(tester.getRect(find.byKey(_bar)).bottom, 844 - 300);
    expect(tester.getRect(find.byKey(_bar)).width, 390);
  }, variant: ios);

  testWidgets('no keyboard inset: no bar', (tester) async {
    await _pump(tester, inset: 0);
    expect(find.byKey(_bar), findsNothing);
  }, variant: ios);

  testWidgets('Android: no bar', (tester) async {
    await _pump(tester);
    expect(find.byKey(_bar), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('web: no bar', (tester) async {
    PhoneVerification.debugWeb = true;
    await _pump(tester);
    expect(find.byKey(_bar), findsNothing);
  }, variant: ios);

  testWidgets('tick with a short code closes the keyboard, no verify', (
    tester,
  ) async {
    final auth = await _pump(tester);
    await tester.enterText(find.byType(EditableText), '12');
    await tester.pump();
    final tick = find.descendant(
      of: find.byKey(_bar),
      matching: find.byType(IconButton),
    );
    await tester.tap(tick);
    await tester.pump();
    expect(_focus(tester).hasFocus, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    expect(_focus(tester).hasFocus, isFalse);
    expect(auth.verifies, 0);
  }, variant: ios);

  testWidgets('tick with the full code: verify runs exactly once', (
    tester,
  ) async {
    final auth = await _pump(tester);
    final len = tester.widget<Pinput>(find.byType(Pinput)).length;
    await tester.enterText(find.byType(EditableText), '1' * len);
    await tester.pump();
    // The last digit already sends the code (and Pinput closes the
    // keyboard, so the bar goes); a tick, if still there, adds nothing.
    final tick = find.descendant(
      of: find.byKey(_bar),
      matching: find.byType(IconButton),
    );
    if (tick.evaluate().isNotEmpty) {
      await tester.tap(tick);
      await tester.pump();
    }
    expect(auth.verifies, 1);
  }, variant: ios);

  testWidgets('tick: at least 44x44, labelled Done', (tester) async {
    await _pump(tester);
    final tick = find.descendant(
      of: find.byKey(_bar),
      matching: find.byType(IconButton),
    );
    final size = tester.getSize(tick);
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
    expect(find.bySemanticsLabel('Done'), findsOneWidget);
  }, variant: ios);

  testWidgets('390x844: resend countdown and Verify are never under the '
      'bar (settled, and scrolled to the end)', (tester) async {
    await _pump(tester);
    await tester.pump(const Duration(seconds: 2)); // focus scroll settles
    final bar = tester.getRect(find.byKey(_bar));
    final row = find
        .ancestor(
          of: find.byIcon(Icons.schedule_rounded),
          matching: find.byType(Row),
        )
        .first;
    expect(tester.getRect(row).bottom, lessThanOrEqualTo(bar.top));
    // Scrolled all the way down, the last control clears the bar.
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    final verify = tester.getRect(find.byKey(const ValueKey('auth-verify')));
    expect(verify.bottom, lessThanOrEqualTo(bar.top));
    expect(tester.getRect(row).top, greaterThanOrEqualTo(0));
    // No layout error is swallowed at 390 width.
    expect(tester.takeException(), isNull);
  }, variant: ios);

  testWidgets('320x568: bar shown (known 4.3 px countdown overflow, out of '
      'scope, is the only error taken here)', (tester) async {
    await _pump(tester, size: const Size(320, 568));
    expect(find.byKey(_bar), findsOneWidget);
    final error = tester.takeException();
    expect(error == null || '$error'.contains('overflowed'), isTrue);
  }, variant: ios);
}
