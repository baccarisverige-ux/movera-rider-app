import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/auth/token_store.dart';
import 'package:movera_rider/core/maps/geo_point.dart';
import 'package:movera_rider/features/auth/application/auth_controller.dart';
import 'package:movera_rider/features/auth/data/auth_repository.dart';
import 'package:movera_rider/features/auth/presentation/phone_verify.dart';
import 'package:movera_rider/features/destination_search/presentation/route_picker_page.dart';
import 'package:movera_rider/shared/widgets/custom_textfield.dart';
import 'package:movera_rider/shared/widgets/early_input_capture.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Owner 2026-12-04 (Fable review): what the iOS engine actually receives in
// TextInput.setClient for each field kind: the light keyboard, autocorrect
// off (the only switch that removes the QuickType strip on iOS, Flutter
// FlutterTextInputPlugin.mm:1090-1095) and suggestions off (Android).
Map<String, dynamic> _lastClient(WidgetTester tester) {
  final calls = tester.testTextInput.log
      .where((c) => c.method == 'TextInput.setClient')
      .toList();
  expect(calls, isNotEmpty, reason: 'no field attached to the keyboard');
  final args = calls.last.arguments as List<dynamic>;
  return Map<String, dynamic>.from(args[1] as Map);
}

void _expectMoveraKeyboard(
  Map<String, dynamic> cfg, {
  bool autocorrect = true,
}) {
  expect(cfg['keyboardAppearance'], 'Brightness.light');
  expect(cfg['enableSuggestions'], isFalse);
  if (autocorrect) expect(cfg['autocorrect'], isFalse);
}

Widget _picker() => RoutePickerPage(
  pickupAddress: 'Floravägen, Södertälje',
  destinationAddress: '',
  stops: const [],
  stopsSupported: true,
  initialField: 'destination',
  capture: EarlyInputCapture(),
  here: const GeoPoint(59.33, 18.06),
  homeAddress: null,
  workAddress: null,
  recent: const [],
  onPickOnMap: ({required pickup, required address}) async => null,
  onFinish: (_) async => null,
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('Plan your ride (Where to? path): light, no autocorrect, '
      'no suggestions, done + capitals', (tester) async {
    phone(tester);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) =>
            MaterialApp(navigatorKey: nav, home: const SizedBox()),
      ),
    );
    nav.currentState!.push(
      WhereToSlideTransition(_picker(), startFraction: 0.6),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final cfg = _lastClient(tester);
    _expectMoveraKeyboard(cfg);
    expect(cfg['inputAction'], 'TextInputAction.done');
    expect(cfg['textCapitalization'], 'TextCapitalization.sentences');
  });

  testWidgets('shared form field (customTextfield)', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(body: customTextfield(hint: 'Name')),
        ),
      ),
    );
    await tester.tap(find.byType(TextFormField));
    await tester.pump();
    _expectMoveraKeyboard(_lastClient(tester));
  });

  testWidgets('chat field (customTextfield, empty text, no action given) '
      'shows the done key', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(body: customTextfield(hint: 'Message')),
        ),
      ),
    );
    await tester.tap(find.byType(TextFormField));
    await tester.pump();
    expect(_lastClient(tester)['inputAction'], 'TextInputAction.done');
  });

  testWidgets('multi-line review comment field shows the done key', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(body: customTextfield(hint: 'Comment', maxline: 4)),
        ),
      ),
    );
    await tester.tap(find.byType(TextFormField));
    await tester.pump();
    expect(_lastClient(tester)['inputAction'], 'TextInputAction.done');
  });

  testWidgets('SMS code (Pinput): light, no suggestions, autocorrect off', (
    tester,
  ) async {
    PhoneVerification.debugWeb = false;
    addTearDown(() => PhoneVerification.debugWeb = null);
    final tokens = MemoryTokenStore();
    final auth = AuthController(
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
    phone(tester);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: PhoneVerification(challenge: challenge, controller: auth),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    _expectMoveraKeyboard(_lastClient(tester));
  });
}
