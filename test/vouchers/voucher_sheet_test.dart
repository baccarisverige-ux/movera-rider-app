import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/payment_screen_page.dart';
import 'package:movera_rider/features/payments/presentation/payment_screen/wallet_payments_tab.dart';
import 'package:movera_rider/features/vouchers/application/voucher_controller.dart';
import 'package:movera_rider/features/vouchers/presentation/voucher_sheet.dart';
import 'package:movera_rider/features/wallet/presentation/wallet.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../payments/payment_screen_fakes.dart';
import '../ride_selection/real_fonts.dart';
import 'voucher_controller_test.dart' show FakeVouchers;

/// Payment screens D-V: the voucher sheet and its row on both hosts.
Widget _app(Widget home, {double scale = 1}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery.withClampedTextScaling(
    minScaleFactor: scale,
    maxScaleFactor: scale,
    child: home,
  ),
);

const _row = ValueKey('movera-add-voucher');
const _add = ValueKey('voucher-add');

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late FakeVouchers repo;
  late int credited;
  setUp(() {
    repo = FakeVouchers();
    credited = 0;
  });

  Future<bool?> openSheet(WidgetTester tester, {double scale = 1}) async {
    bool? answer;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => answer = await VoucherSheet.show(
                context,
                controller: () => VoucherController(
                  repository: repo,
                  sheetId: 's',
                  onCredited: () async => credited++,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        scale: scale,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return answer;
  }

  bool enabled(WidgetTester t) =>
      t.widget<FilledButton>(find.byKey(_add)).onPressed != null;

  testWidgets(
    'Add stays off for an impossible code; the field takes only A–Z, 0–9, "-"',
    (tester) async {
      await openSheet(tester);
      expect(find.text('Add voucher code'), findsOneWidget);
      expect(find.text('Voucher code'), findsOneWidget);
      expect(enabled(tester), isFalse);
      await tester.enterText(find.byKey(const ValueKey('voucher-field')), 'ab');
      await tester.pump();
      expect(enabled(tester), isFalse);
      await tester.enterText(
        find.byKey(const ValueKey('voucher-field')),
        'g i_!',
      );
      await tester.pump();
      // Filtered by the field: "g i_!" becomes "gi" (too short).
      expect(find.text('gi'), findsOneWidget);
      expect(enabled(tester), isFalse);
      await tester.tap(find.byKey(_add), warnIfMissed: false);
      expect(repo.calls, isEmpty, reason: 'no request for an impossible code');
    },
  );

  testWidgets(
    'success: "{amount} added to Movera credit.", the host refresh runs',
    (tester) async {
      await openSheet(tester);
      await tester.enterText(
        find.byKey(const ValueKey('voucher-field')),
        'gift-50',
      );
      await tester.pump();
      await tester.tap(find.byKey(_add));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('voucher-success')), findsOneWidget);
      expect(find.textContaining('added to Movera credit.'), findsOneWidget);
      expect(find.textContaining('25'), findsWidgets);
      expect(credited, 1);
      expect(repo.calls.single.$1, 'GIFT-50');
      expect(enabled(tester), isFalse);
    },
  );

  for (final (name, error, already, text) in [
    (
      'voucher_invalid',
      ApiError(
        code: 'invalid_request',
        message: 'm',
        statusCode: 400,
        reason: 'voucher_invalid',
      ),
      false,
      'This code is not valid. Check it and try again.',
    ),
    (
      'voucher_expired',
      ApiError(
        code: 'conflict',
        message: 'm',
        statusCode: 409,
        reason: 'voucher_expired',
      ),
      false,
      'This code has expired.',
    ),
    ('alreadyRedeemed', null, true, 'This code has already been used.'),
    (
      'no connection',
      ApiError(code: 'NETWORK', message: 'm'),
      false,
      'Could not add the code. Check your connection and try again.',
    ),
    // L-VOUCHER-WRONG-CODES: the server stops after too many wrong codes.
    // That is no connection fault, so the text says to wait.
    (
      'too many wrong codes, with a wait',
      ApiError(
        code: 'rate_limited',
        message: 'm',
        statusCode: 429,
        reason: 'any_reason',
        retryAfter: const Duration(minutes: 15),
      ),
      false,
      'Too many tries. Try again in 15 minutes.',
    ),
    (
      'too many wrong codes, stopped for a day',
      ApiError(
        code: 'rate_limited',
        message: 'm',
        statusCode: 429,
        retryAfter: const Duration(hours: 24),
      ),
      false,
      'Too many wrong codes. Try again later.',
    ),
    (
      'too many wrong codes, no wait given',
      ApiError(code: 'rate_limited', message: 'm', statusCode: 429),
      false,
      'Too many tries. Wait a moment and try again.',
    ),
  ]) {
    testWidgets('$name: its text under the field, nothing credited', (
      tester,
    ) async {
      repo.error = error;
      repo.alreadyRedeemed = already;
      await openSheet(tester);
      await tester.enterText(
        find.byKey(const ValueKey('voucher-field')),
        'GIFT-50',
      );
      await tester.pump();
      await tester.tap(find.byKey(_add));
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
      final fieldBottom = tester
          .getRect(find.byKey(const ValueKey('voucher-field')))
          .bottom;
      expect(
        tester.getRect(find.byKey(const ValueKey('voucher-error'))).top,
        greaterThanOrEqualTo(fieldBottom),
      );
      expect(credited, 0);
    });
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'keyboard at 320×568 ×1.3 (${platform.name}): field, error and Add above the keyboard',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          tester.view.viewInsets = const FakeViewPadding(bottom: 216);
          addTearDown(tester.view.reset);
          repo.error = ApiError(
            code: 'invalid_request',
            message: 'm',
            statusCode: 400,
            reason: 'voucher_invalid',
          );
          await openSheet(tester, scale: 1.3);
          await tester.enterText(
            find.byKey(const ValueKey('voucher-field')),
            'GIFT-50',
          );
          await tester.pump();
          await tester.tap(find.byKey(_add));
          await tester.pumpAndSettle();
          const visibleBottom = 568 - 216.0;
          for (final key in ['voucher-field', 'voucher-error', 'voucher-add']) {
            final r = tester.getRect(find.byKey(ValueKey(key)));
            expect(
              r.top >= 0 && r.bottom <= visibleBottom + 0.5,
              isTrue,
              reason: '$key $r',
            );
          }
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  group('the row on the hosts', () {
    testWidgets('Payment sheet / W&P body: vouchers on → row; off → none', (
      tester,
    ) async {
      for (final on in [true, false]) {
        final h = Harness(vouchersEnabled: on, balance: const Money(0));
        await tester.pumpWidget(
          _app(
            PaymentScreenPage(
              controller: h.controller,
              onAddVoucher: () async => false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(_row),
          on ? findsOneWidget : findsNothing,
          reason: 'on=$on',
        );
      }
    });

    testWidgets(
      'after a credited code the Movera credit line is read again (Payment sheet and W&P tab)',
      (tester) async {
        for (final tab in [false, true]) {
          final h = Harness(balance: const Money(0));
          Future<bool> add() async {
            h.balance = const Money(2500);
            return true;
          }

          await tester.pumpWidget(
            _app(
              tab
                  ? Scaffold(
                      body: WalletPaymentsTab(
                        controller: h.controller,
                        onAddVoucher: add,
                      ),
                    )
                  : PaymentScreenPage(
                      controller: h.controller,
                      onAddVoucher: add,
                    ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('0,00'), findsWidgets);
          await tester.tap(find.byKey(_row));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('25,00'),
            findsOneWidget,
            reason: tab ? 'W&P' : 'sheet',
          );
        }
      },
    );

    testWidgets('W&P as the app wires it (no server config here): no row', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const WalletScreen()));
      await tester.pumpAndSettle();
      final w = tester.widget<WalletPaymentsTab>(
        find.byType(WalletPaymentsTab),
      );
      expect(w.onAddVoucher, isNotNull);
      expect(find.byKey(_row), findsNothing);
    });
  });

  group('goldens', () {
    for (final (name, platform) in [
      ('iphone', TargetPlatform.iOS),
      ('android', TargetPlatform.android),
    ]) {
      for (final state in ['empty', 'error', 'success']) {
        testWidgets('golden voucher sheet $state $name', (tester) async {
          debugDefaultTargetPlatformOverride = platform;
          try {
            tester.view.physicalSize = const Size(402, 874);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            if (state == 'error') {
              repo.error = ApiError(
                code: 'invalid_request',
                message: 'm',
                statusCode: 400,
                reason: 'voucher_invalid',
              );
            }
            await openSheet(tester);
            if (state != 'empty') {
              await tester.enterText(
                find.byKey(const ValueKey('voucher-field')),
                'GIFT-50',
              );
              await tester.pump();
              await tester.tap(find.byKey(_add));
              await tester.pumpAndSettle();
            }
            // No blinking caret in the picture.
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
            await expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile('goldens/voucher_sheet_${state}_$name.png'),
            );
          } finally {
            debugDefaultTargetPlatformOverride = null;
          }
        });
      }
    }
  });
}
