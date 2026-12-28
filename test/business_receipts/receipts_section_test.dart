import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/business_receipts/domain/work_email.dart';
import 'package:movera_rider/features/business_receipts/presentation/receipts_section.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/movera_keyboard.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';

import '../ride_selection/real_fonts.dart';

/// Payment screens D-5 (owner pictures 9d–9g): the Receipts section alone
/// (it is mounted on the Payments tab and the Payment sheet in step D-2).
const _address = 'anna@company.se';
final _t0 = DateTime.utc(2026, 12, 16, 12);

class _Server implements BusinessReceiptEmailRepository {
  _Server(this.state);

  WorkEmailState? state;
  final calls = <String>[];
  Object? startAnswer;
  Object? verifyAnswer;

  @override
  Future<WorkEmailState?> load() async => state;

  @override
  Future<WorkEmailStart> start(String email) async {
    calls.add('start $email');
    final a = startAnswer;
    if (a is! WorkEmailStart) {
      if (a != null) throw a;
      return WorkEmailStart(
        challengeId: 'bre_1',
        expiresAt: _t0.add(const Duration(minutes: 10)),
        resendAt: _t0.add(const Duration(seconds: 60)),
        sent: true,
      );
    }
    return a;
  }

  @override
  Future<VerifiedWorkEmail> verify(String challengeId, String code) async {
    calls.add('verify $code');
    final a = verifyAnswer;
    if (a != null) throw a;
    return VerifiedWorkEmail(email: _address, verifiedAt: _t0);
  }
}

WorkEmailState _pendingAt(Duration resendIn) => WorkEmailState(
  pending: PendingWorkEmail(
    challengeId: 'bre_9',
    email: _address,
    expiresAt: _t0.add(const Duration(minutes: 9)),
    resendAt: _t0.add(resendIn),
  ),
);

late DateTime _now;

Future<BusinessReceiptEmailController> _pump(
  WidgetTester tester,
  _Server server, {
  Size size = const Size(402, 400),
  double textScale = 1,
  TargetPlatform? platform,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Reset inside the test that sets it (Flutter checks this at the end of
  // the test body, before tear-downs).
  if (platform != null) debugDefaultTargetPlatformOverride = platform;
  final c = BusinessReceiptEmailController(server, clock: () => _now);
  await c.load();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        backgroundColor: Colors.white,
        body: ListView(
          padding: const EdgeInsets.only(top: 24),
          children: [ReceiptsSection(controller: c)],
        ),
      ),
    ),
  );
  await tester.pump();
  return c;
}

TextField _field(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.byKey(ValueKey(key)));

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    L10n.use('en');
    _now = _t0;
  });

  testWidgets('older server: nothing at all', (tester) async {
    await _pump(tester, _Server(null));
    expect(find.byKey(const ValueKey('receipts-section')), findsNothing);
    expect(find.text('Receipts'), findsNothing);
  });

  testWidgets('9d: "Receipts", "Work e-mail", the orange hint, a chevron', (
    tester,
  ) async {
    await _pump(tester, _Server(const WorkEmailState()));
    expect(find.text('Receipts'), findsOneWidget);
    expect(find.text('Work e-mail'), findsOneWidget);
    final hint = tester.widget<Text>(
      find.text('Add work e-mail to get receipts'),
    );
    expect(hint.style!.color, ReceiptsSection.hint);
    expect(find.byType(RiderChevron), findsOneWidget);
  });

  testWidgets('9e: the e-mail keyboard on the shared config, Verify and the '
      'line under it', (tester) async {
    await _pump(tester, _Server(const WorkEmailState()));
    await tester.tap(find.byKey(const ValueKey('receipts-add')));
    await tester.pump();
    final field = _field(tester, 'receipts-address');
    expect(field.keyboardType, TextInputType.emailAddress);
    expect(field.keyboardAppearance, MoveraKeyboard.appearance);
    expect(field.autocorrect, MoveraKeyboard.autocorrect);
    expect(field.enableSuggestions, MoveraKeyboard.enableSuggestions);
    expect(field.textInputAction, MoveraKeyboard.action);
    expect(find.text('Verify'), findsOneWidget);
    expect(find.text('We send a code to this e-mail.'), findsOneWidget);
  });

  testWidgets('Verify sends the address; 9f: number pad with one-time-code '
      'autofill, Resend counts down from the server and cannot be tapped '
      'early; the right 6 digits verify; 9g', (tester) async {
    final server = _Server(const WorkEmailState());
    await _pump(tester, server);
    await tester.tap(find.byKey(const ValueKey('receipts-add')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('receipts-address')),
      _address,
    );
    await tester.tap(find.byKey(const ValueKey('receipts-verify')));
    await tester.pump();
    expect(server.calls, ['start $_address']);
    final code = _field(tester, 'receipts-code');
    expect(code.keyboardType, TextInputType.number);
    expect(code.autofillHints, [AutofillHints.oneTimeCode]);
    expect(code.keyboardAppearance, MoveraKeyboard.appearance);
    expect(find.text('Resend 1:00'), findsOneWidget);
    expect(find.text('Code sent to $_address · '), findsOneWidget);
    expect(find.text('Change'), findsOneWidget);
    // Too early: nothing happens.
    _now = _t0.add(const Duration(seconds: 18));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resend 0:42'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('receipts-resend')));
    await tester.pump();
    expect(server.calls, hasLength(1));
    await tester.enterText(find.byKey(const ValueKey('receipts-code')), '481');
    await tester.pump();
    expect(find.text('4 8 1 _ _ _'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('receipts-code')),
      '481516',
    );
    await tester.pump();
    expect(server.calls.last, 'verify 481516');
    expect(find.byKey(const ValueKey('receipts-verified')), findsOneWidget);
    expect(find.text(_address), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is RiderStickerIcon && w.sticker == RiderSticker.mail,
      ),
      findsOneWidget,
    );
  });

  testWidgets('after 60 s Resend works and asks for a new code', (
    tester,
  ) async {
    final server = _Server(_pendingAt(const Duration(seconds: 60)));
    await _pump(tester, server);
    expect(find.text('Resend 1:00'), findsOneWidget);
    _now = _t0.add(const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resend'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('receipts-resend')));
    await tester.pump();
    expect(server.calls, ['start $_address']);
  });

  testWidgets('re-opened while a code is open: back on the code step with the '
      'time the server still gives', (tester) async {
    await _pump(tester, _Server(_pendingAt(const Duration(seconds: 42))));
    expect(find.byKey(const ValueKey('receipts-code-box')), findsOneWidget);
    expect(find.text('Resend 0:42'), findsOneWidget);
  });

  testWidgets('Change: back to the address (as typed); a verified address '
      'stays shown as verified', (tester) async {
    final server = _Server(
      WorkEmailState(
        verified: VerifiedWorkEmail(email: _address, verifiedAt: _t0),
      ),
    );
    await _pump(tester, server);
    await tester.tap(find.byKey(const ValueKey('receipts-verified')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('receipts-verified-kept')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('receipts-address')),
      'anna.b@company.se',
    );
    await tester.tap(find.byKey(const ValueKey('receipts-verify')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('receipts-verified-kept')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('receipts-change')));
    await tester.pump();
    expect(
      _field(tester, 'receipts-address').controller!.text,
      'anna.b@company.se',
    );
    expect(find.text(_address), findsOneWidget);
  });

  testWidgets('9g (owner: option a): the verified row is one button for '
      'screen readers, "Work e-mail, Verified, <address>, Change"', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final server = _Server(
      WorkEmailState(
        verified: VerifiedWorkEmail(email: _address, verifiedAt: _t0),
      ),
    );
    await _pump(tester, server);
    final row = find.bySemanticsLabel(
      'Work e-mail, Verified, $_address, Change',
    );
    expect(row, findsOneWidget);
    expect(
      tester.getSemantics(row),
      matchesSemantics(
        label: 'Work e-mail, Verified, $_address, Change',
        isButton: true,
        hasTapAction: true,
        textDirection: TextDirection.ltr,
      ),
    );
    // The kept row above an open field is not a button.
    await tester.tap(find.byKey(const ValueKey('receipts-verified')));
    await tester.pump();
    expect(
      find.bySemanticsLabel('Work e-mail, Verified, $_address, Change'),
      findsNothing,
    );
    handle.dispose();
  });

  testWidgets('9g: going back without verifying leaves the old address '
      'verified and shown', (tester) async {
    final server = _Server(
      WorkEmailState(
        verified: VerifiedWorkEmail(email: _address, verifiedAt: _t0),
      ),
    );
    // Back while the field is open (nothing sent).
    var c = await _pump(tester, server);
    await tester.tap(find.byKey(const ValueKey('receipts-verified')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('receipts-address')),
      'anna.b@company.se',
    );
    c.cancel();
    await tester.pump();
    expect(find.byKey(const ValueKey('receipts-verified')), findsOneWidget);
    expect(find.byKey(const ValueKey('receipts-address')), findsNothing);
    expect(find.text(_address), findsOneWidget);
    expect(server.calls, isEmpty);

    // Back while a code for the new address is open: the screen is left
    // and opened again; the old address is still the verified one.
    await tester.tap(find.byKey(const ValueKey('receipts-verified')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('receipts-address')),
      'anna.b@company.se',
    );
    await tester.tap(find.byKey(const ValueKey('receipts-verify')));
    await tester.pump();
    expect(find.byKey(const ValueKey('receipts-code-box')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c = await _pump(tester, server);
    expect(c.verified?.email, _address);
    expect(find.text(_address), findsOneWidget);
    expect(find.textContaining('Verified'), findsOneWidget);
    expect(server.calls.where((x) => x.startsWith('verify')), isEmpty);
  });

  for (final (answer, text) in <(Object, String)>[
    (
      const ApiError(
        code: 'invalid_request',
        message: '',
        statusCode: 400,
        reason: 'invalid_email',
      ),
      'Enter a valid e-mail.',
    ),
    (
      const ApiError(
        code: 'rate_limited',
        message: '',
        statusCode: 429,
        reason: 'change_too_many',
      ),
      'Too many codes asked. Try again later.',
    ),
    (
      const ApiError(
        code: 'rate_limited',
        message: '',
        statusCode: 429,
        reason: 'otp_too_many_attempts',
      ),
      'Too many wrong codes. Try again later.',
    ),
    (
      const ApiError(code: 'NETWORK', message: 'offline'),
      'No connection. Check your internet and try again.',
    ),
    (
      WorkEmailStart(
        challengeId: 'bre_1',
        expiresAt: _t0,
        resendAt: _t0,
        sent: false,
      ),
      'We could not send the e-mail right now. Try again in a moment.',
    ),
  ]) {
    testWidgets('start answer → "$text"', (tester) async {
      final server = _Server(const WorkEmailState())..startAnswer = answer;
      await _pump(tester, server);
      await tester.tap(find.byKey(const ValueKey('receipts-add')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('receipts-address')),
        _address,
      );
      await tester.tap(find.byKey(const ValueKey('receipts-verify')));
      await tester.pump();
      expect(find.text(text), findsOneWidget);
    });
  }

  for (final (answer, text) in <(Object, String)>[
    (
      const ApiError(
        code: 'invalid_request',
        message: '',
        statusCode: 400,
        reason: 'invalid_otp_code',
      ),
      'That code is not right.',
    ),
    (
      const ApiError(code: 'otp_expired', message: '', statusCode: 410),
      'The code expired. Ask for a new one.',
    ),
  ]) {
    testWidgets('verify answer → "$text" (no invented tries left)', (
      tester,
    ) async {
      final server = _Server(_pendingAt(const Duration(seconds: 10)))
        ..verifyAnswer = answer;
      await _pump(tester, server);
      await tester.enterText(
        find.byKey(const ValueKey('receipts-code')),
        '000000',
      );
      await tester.pump();
      expect(find.text(text), findsOneWidget);
      expect(find.textContaining('left'), findsNothing);
    });
  }

  for (final language in ['en', 'sv', 'fr']) {
    for (final state in ['add', 'editing', 'code', 'verified']) {
      testWidgets('320 pt, text x1.3, $language, $state: nothing overflows', (
        tester,
      ) async {
        L10n.use(language);
        final server = _Server(
          state == 'code'
              ? _pendingAt(const Duration(seconds: 42))
              : state == 'verified'
              ? WorkEmailState(
                  verified: VerifiedWorkEmail(
                    email: 'anna.lindqvist-berg@company.se',
                    verifiedAt: _t0,
                  ),
                )
              : const WorkEmailState(),
        );
        final c = await _pump(
          tester,
          server,
          size: const Size(320, 400),
          textScale: 1.3,
        );
        if (state == 'editing') {
          c.beginAdd();
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Goldens beside pictures 9d–9g (the section alone; 9a–9c on the sheet
  // come with the mount in D-2).
  for (final (name, platform) in [
    ('iphone', TargetPlatform.iOS),
    ('android', TargetPlatform.android),
  ]) {
    for (final state in [
      '9d_add',
      '9e_email',
      '9f_code',
      '9g_verified',
      // 9g option (a), owner decision pending: verified row tapped → the
      // field for a new address opens under the kept verified row.
      '9g_change_open',
    ]) {
      testWidgets('golden: receipts $state, $name', (tester) async {
        final server = _Server(
          state == '9f_code'
              ? _pendingAt(const Duration(seconds: 42))
              : state.startsWith('9g_')
              ? WorkEmailState(
                  verified: VerifiedWorkEmail(email: _address, verifiedAt: _t0),
                )
              : const WorkEmailState(),
        );
        final c = await _pump(tester, server, platform: platform);
        if (state == '9e_email') {
          c.beginAdd();
          await tester.pump();
          await tester.enterText(
            find.byKey(const ValueKey('receipts-address')),
            _address,
          );
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pump();
        }
        if (state == '9g_change_open') {
          await tester.tap(find.byKey(const ValueKey('receipts-verified')));
          await tester.pump();
          expect(
            find.byKey(const ValueKey('receipts-verified-kept')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('receipts-address')),
            findsOneWidget,
          );
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pump();
        }
        if (state == '9f_code') {
          await tester.enterText(
            find.byKey(const ValueKey('receipts-code')),
            '481',
          );
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pump();
        }
        await expectLater(
          find.byType(Scaffold),
          matchesGoldenFile('goldens/receipts_${state}_$name.png'),
        );
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
