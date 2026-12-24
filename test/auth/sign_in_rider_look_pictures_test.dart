import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:movera_rider/features/auth/domain/otp_challenge.dart';
import 'package:movera_rider/features/auth/presentation/add_phone.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/features/auth/presentation/phone_verify.dart';
import 'package:movera_rider/features/auth/presentation/rider_name.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/features/auth/presentation/start_error.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../responsive/responsive_harness.dart';
import '../ride_selection/real_fonts.dart';
import '../rider_look/look_harness.dart';
import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// The sign-in pages in the rider look (approved 2026-12-24): one picture
/// per page in English, Swedish, French, with large text and 320 wide.
/// With `SIGN_IN_SHOTS=<dir>` it writes them (with real shadows, twice the
/// size) instead of comparing: the before and after pictures.
final String? _shots = Platform.environment['SIGN_IN_SHOTS'];

const _variants = <String, (Locale, Size, double)>{
  'en': (Locale('en'), Size(402, 874), 1),
  'sv': (Locale('sv'), Size(402, 874), 1),
  'fr': (Locale('fr'), Size(402, 874), 1),
  'large_text': (Locale('en'), Size(402, 874), 2),
  '320': (Locale('en'), Size(320, 568), 1),
};

final _now = DateTime(2026, 12, 24, 16);

/// The sign-in page of a phone that keeps a Face ID token.
Widget _gate(World w) {
  BiometricSignIn.instance = w.bio;
  return SignIn(controller: w.auth);
}

Future<World> _keptToken(WidgetTester tester) async {
  final w = World();
  await tester.runAsync(() async {
    await w.bio.rememberPhone('+46701234567');
    await w.bio.enable(reason: 'x');
  });
  SignedOutNotice.sessionRefused('session_expired');
  return w;
}

Future<void> _settleStore(WidgetTester tester) async {
  for (var k = 0; k < 6; k++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 10));
  }
}

typedef _Page = Future<Widget> Function(WidgetTester tester);

final _pages = <String, _Page>{
  'phone_number': (_) async => const SignIn(),
  'code': (_) async => PhoneVerification(
    clock: () => _now,
    challenge: OtpChallenge(
      phone: '+46701234567',
      requestId: 'r',
      sessionId: 's',
      expiresAt: _now.add(const Duration(minutes: 5)),
      retryAfter: const Duration(seconds: 30),
      codeLength: 6,
    ),
  ),
  'add_phone': (_) async => const AddPhoneNumber(
    link: ProviderLink(
      provider: 'apple',
      linkToken: 'link',
      name: 'Test Rider',
    ),
  ),
  'name': (_) async => const RiderNameScreen(initialName: 'Test Rider'),
  'face_id': (_) async =>
      const BiometricChoiceScreen(method: BiometricMethod.faceId),
  'finger': (_) async =>
      const BiometricChoiceScreen(method: BiometricMethod.fingerprint),
  'face_id_done': (_) async => BiometricChoiceScreen(
    method: BiometricMethod.faceId,
    onUse: () async => true,
  ),
  'unlock': (tester) async {
    final w = await _keptToken(tester);
    w.vault.readError = const BiometricCancelled();
    return _gate(w);
  },
  'unlock_signing_in': (tester) async {
    final w = await _keptToken(tester);
    w.refreshHold = Completer<void>();
    return _gate(w);
  },
  'unlock_changed': (tester) async {
    final w = await _keptToken(tester);
    w.vault.readError = const BiometricKeyChanged();
    return _gate(w);
  },
  'start_error': (_) async => StartError(onRetry: () {}, onSignedOut: () {}),
};

/// Where the pictures show the page: the story just before the balloon
/// lands, the code page 3 seconds in.
Future<void> _toMoment(WidgetTester tester, String page) async {
  if (page.startsWith('unlock')) await _settleStore(tester);
  if (page == 'face_id_done') {
    await tester.pump(const Duration(seconds: 1));
    final use = find.byKey(const ValueKey('bio-choice-use'));
    await tester.ensureVisible(use);
    await tester.pump();
    await tester.tap(use);
    await tester.pump(const Duration(milliseconds: 100));
    return;
  }
  for (var i = 0; i < 33; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    WidgetsApp.debugAllowBannerOverride = false;
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
    // The wordmark's ExtraBold is not in the repository; its Bold stands in.
    final extra = FontLoader('Urbanist_800')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('test/fonts/urbanist_700.ttf').readAsBytesSync(),
          ),
        ),
      );
    await extra.load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SignedOutNotice.clear();
    BiometricSignIn.instance = null;
  });
  tearDown(() {
    SignedOutNotice.clear();
    BiometricSignIn.instance = null;
    L10n.use('en');
  });

  tearDownAll(() => WidgetsApp.debugAllowBannerOverride = true);

  for (final (page, top) in const [
    ('phone_number', Color(0xFFF8F8F8)),
    ('code', Color(0xFFF8F8F8)),
    ('add_phone', Color(0xFFF8F8F8)),
    ('name', Color(0xFFF8F8F8)),
    ('face_id', Color(0xFFF4F9FF)),
    ('unlock_changed', Color(0xFFF4F9FF)),
    ('start_error', Color(0xFFFFFFFF)),
  ]) {
    testWidgets('$page: the top edge behind the status bar', (tester) async {
      tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
      addTearDown(tester.view.reset);
      await pumpMoveraScreen(
        tester,
        await _pages[page]!(tester),
        viewport: const Size(402, 874),
        locale: const Locale('en'),
      );
      await _toMoment(tester, page);
      final view = tester.binding.renderViews.first;
      late ByteData pixels;
      await tester.runAsync(() async {
        final image = await (view.debugLayer! as OffsetLayer).toImage(
          Offset.zero & view.size,
        );
        pixels = (await image.toByteData())!;
      });
      // The city is a photo-like picture: its white sky is up to 3 of 255
      // off. The drawn blue must be exact.
      final near = top == const Color(0xFFF8F8F8) ? .02 : .01;
      // The first row, from the left edge to the right.
      for (final x in const [0, 200, 401]) {
        final rgba = pixels.getUint32(x * 4);
        final color = Color((rgba >> 8) | 0xFF000000);
        expect((color.r - top.r).abs(), lessThan(near), reason: 'x $x: $color');
        expect((color.g - top.g).abs(), lessThan(near), reason: 'x $x: $color');
        expect((color.b - top.b).abs(), lessThan(near), reason: 'x $x: $color');
      }
      if (page != 'start_error') {
        // Dark clock and icons on the city's sky and on the blue.
        expect(
          SystemChrome.latestStyle?.statusBarIconBrightness,
          Brightness.dark,
        );
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 2));
    });
  }

  for (final MapEntry(key: page, value: build) in _pages.entries) {
    for (final MapEntry(key: name, value: (locale, size, text))
        in _variants.entries) {
      testWidgets('$page, $name', (tester) async {
        L10n.use(locale.languageCode);
        final padding = size.height > 600
            ? const FakeViewPadding(top: 59, bottom: 34)
            : const FakeViewPadding(top: 20);
        tester.view.padding = padding;
        tester.view.viewPadding = padding;
        addTearDown(tester.view.reset);
        await precacheDrawings(tester);
        if (_shots != null) debugDisableShadows = false;
        await pumpMoveraScreen(
          tester,
          await build(tester),
          viewport: size,
          textScale: text,
          locale: locale,
        );
        await tester.pump();
        await tester.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await _toMoment(tester, page);
        expect(tester.takeException(), isNull);
        if (_shots == null) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/sign_in_look/${page}_$name.png'),
          );
        } else {
          await _write(tester, '$_shots/${page}_$name.png');
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 2));
        debugDisableShadows = true;
      });
    }
  }
}

Future<void> _write(WidgetTester tester, String path) async {
  final view = tester.binding.renderViews.first;
  await tester.runAsync(() async {
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      Offset.zero & view.size,
      pixelRatio: 2,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}
