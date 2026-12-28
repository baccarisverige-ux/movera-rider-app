import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/profile/presentation/contact_change.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Change phone number takes a number as sign-in does: written with spaces
/// and a leading 0 it goes out in its international form.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<List<Map<String, dynamic>>> send(
    WidgetTester tester,
    String typed, {
    String current = '+46700000000',
    ApiError? refused,
  }) async {
    final sent = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ContactChangePage(
          kind: ContactKind.phone,
          currentPhone: current,
          post: (path, body) async {
            sent.add(body);
            if (refused != null) throw refused;
            return {'sessionId': 'ses_1'};
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('contact-value')), typed);
    await tester.tap(find.byKey(const ValueKey('contact-submit')));
    await tester.pumpAndSettle();
    return sent;
  }

  for (final typed in ['070 123 45 67', '(070) 123-45 67', '0046701234567']) {
    testWidgets('a Swedish account: "$typed"', (tester) async {
      final sent = await send(tester, typed);
      expect(sent.single, {'phone': '+46701234567'});
      // The code is checked for the same number.
      await tester.enterText(
        find.byKey(const ValueKey('contact-code')),
        '1234',
      );
      await tester.tap(find.byKey(const ValueKey('contact-submit')));
      await tester.pump();
      expect(sent.last['phone'], '+46701234567');
      await tester.pumpAndSettle();
    });
  }

  testWidgets('the leading 0 is the account country\'s', (tester) async {
    final sent = await send(tester, '06 12 34 56 78', current: '+33600000000');
    expect(sent.single, {'phone': '+33612345678'});
  });

  testWidgets('no account number known: the sign-in page\'s country', (
    tester,
  ) async {
    final sent = await send(tester, '070 123 45 67', current: '');
    expect(sent.single, {'phone': '+46701234567'});
  });

  testWidgets('not a mobile number: said at once, nothing sent', (
    tester,
  ) async {
    final sent = await send(tester, '070 12');
    expect(sent, isEmpty);
    expect(find.text('Enter a valid mobile number.'), findsOneWidget);
  });

  testWidgets('the server says invalid_phone: the same words', (tester) async {
    await send(
      tester,
      '070 123 45 67',
      refused: const ApiError(
        code: 'invalid_request',
        message: 'x',
        reason: 'invalid_phone',
        statusCode: 400,
      ),
    );
    expect(find.text('Enter a valid mobile number.'), findsOneWidget);
  });
}
