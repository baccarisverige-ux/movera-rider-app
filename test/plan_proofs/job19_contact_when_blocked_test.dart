import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/shared/rider_look/rider_look.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/screen_scale.dart';
import 'package:movera_rider/core/legal/rider_legal.dart';
import 'package:movera_rider/features/account_status/domain/rider_moderation.dart';
import 'package:movera_rider/features/account_status/presentation/account_status_screens.dart';
import 'package:movera_rider/features/auth/presentation/start_error.dart';
import 'package:movera_rider/features/support/application/support_contact.dart';
import 'package:movera_rider/features/support/presentation/support_contact_lines.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rider_look/find_drawing.dart';

/// Plan job 19, F2 step 1 (N1): a blocked rider and a rider whose app could
/// not start can reach Movera: the support e-mail and phone from the admin's
/// legal details stand on the screen and open the mail app and the dialer.
const _mail = 'help@example.com';
const _phone = '+46 10 000 00 00';

Widget _app({Widget? home, bool gate = false}) => MoveraScreenUtilInit(
  builder: (_, _) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: gate ? (_, child) => ModerationGate(child: child!) : null,
    home: home ?? const Scaffold(body: Text('Home')),
  ),
);

Future<void> _legal(WidgetTester tester, Map<String, String> company) async {
  const words = {'sv': 'x', 'en': 'x', 'fr': 'x'};
  const document = {'title': words, 'text': words};
  final texts = {
    'country': 'SE',
    'version': 1,
    'terms': document,
    'privacy': document,
    'company': company,
  };
  expect(LegalTexts.fromJson(texts), isNotNull, reason: 'test setup');
  SharedPreferences.setMockInitialValues({
    PrefsLegalStore.textsKey('SE'): jsonEncode(texts),
  });
  await tester.runAsync(() => AppScope.instance.legal.load());
  expect(AppScope.instance.legal.texts?.company, company, reason: 'setup');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<String> opened;

  setUp(() {
    opened = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          (call) async {
            if (call.method == 'launch') {
              opened.add((call.arguments as Map)['url'] as String);
            }
            return true;
          },
        );
    addTearDown(() => RiderModeration.current.value = RiderModeration.none);
  });

  Future<void> tapsWork(WidgetTester tester) async {
    expect(find.text(_mail), findsOneWidget);
    expect(find.text(_phone), findsOneWidget);
    await tester.tap(find.text(_mail));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_phone));
    await tester.pumpAndSettle();
    expect(opened, ['mailto:$_mail', 'tel:+46100000000']);
    expect(tester.takeException(), isNull);
  }

  const contact = {'supportEmail': _mail, 'supportPhone': _phone};

  testWidgets('control: no details published, the screen is as before', (
    tester,
  ) async {
    // First in this file: nothing is loaded yet.
    expect(AppScope.instance.legal.texts, isNull);
    await tester.pumpWidget(
      _app(
        home: StartError(onRetry: () {}, onSignedOut: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(findDrawing(RiderSticker.mail.asset), findsNothing);
    expect(findDrawing(RiderSticker.phone.asset), findsNothing);
    expect(find.text('Contact support'), findsOneWidget);
  });

  testWidgets('no legal details, an address in the build: the line shows', (
    tester,
  ) async {
    expect(AppScope.instance.legal.texts, isNull, reason: 'test setup');
    await tester.pumpWidget(
      _app(
        home: const Scaffold(
          body: SupportContactLines(fallback: SupportContact(email: _mail)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(findDrawing(RiderSticker.phone.asset), findsNothing);
    await tester.tap(find.text(_mail));
    await tester.pumpAndSettle();
    expect(opened, ['mailto:$_mail']);
  });

  for (final level in ['banned', 'paused']) {
    testWidgets('a $level rider: e-mail and phone, both open', (tester) async {
      await _legal(tester, contact);
      RiderModeration.current.value = RiderModeration.fromJson({
        'level': level,
        'reason': 'Unpaid fees',
      });
      await tester.pumpWidget(_app(gate: true));
      await tester.pumpAndSettle();
      await tapsWork(tester);
    });
  }

  testWidgets('the app could not start: e-mail and phone, both open', (
    tester,
  ) async {
    await _legal(tester, contact);
    await tester.pumpWidget(
      _app(
        home: StartError(onRetry: () {}, onSignedOut: () {}),
      ),
    );
    await tester.pumpAndSettle();
    await tapsWork(tester);
  });

  testWidgets('a small phone: nothing runs over', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await _legal(tester, contact);
    RiderModeration.current.value = RiderModeration.fromJson({
      'level': 'paused',
      'reason': 'Repeated cancellations',
      'until': '2026-12-30T10:00:00Z',
    });
    await tester.pumpWidget(_app(gate: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text(_phone));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_phone));
    expect(opened, ['tel:+46100000000']);
  });

  testWidgets('large text on a phone: nothing runs over', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _legal(tester, contact);
    RiderModeration.current.value = RiderModeration.fromJson({
      'level': 'paused',
      'reason': 'Repeated cancellations',
      'until': '2026-12-30T10:00:00Z',
    });
    await tester.pumpWidget(_app(gate: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text(_phone));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_phone));
    expect(opened, ['tel:+46100000000']);
  });
}
