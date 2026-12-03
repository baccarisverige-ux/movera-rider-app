import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:movera_rider/core/auth/biometric/biometric_sign_in.dart';
import 'package:movera_rider/core/auth/signed_out_notice.dart';
import 'package:movera_rider/features/auth/presentation/biometric/biometric_screens.dart';
import 'package:movera_rider/features/auth/presentation/sign_in.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'biometric_sign_in_v0_18_189_test.dart' show World;

/// Written before the code: contract v0.18.199 (owner 2026-12-03 "Keep Face
/// ID after logout", `contract.json#biometricSignIn.apps.signedOut`). After
/// "Logga ut" the token stays and the sign-in screen is the SAME v3 Face ID
/// block as on open (mockup-faceid-v3.png, rider-01 / rider-02 PNGs): the
/// same keys, the automatic scan, "Annan metod" = today's screen with the
/// small way back. keepAfterSignOut off (the admin): the old rule, SMS.
/// Also (owner 2026-12-03): the first SMS sign-in and an already-signed-in
/// open both show the full choice screen, never an "Aktivera Face ID?" sheet.
/// /// Screenshots: `FACEID_SHOTS=<dir> flutter test <this file>`.
final String? _shots = Platform.environment['FACEID_SHOTS'];

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    if (_shots != null) await _loadFonts();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    L10n.use('sv');
    SignedOutNotice.clear();
    // Each test is a new app run (statics reset as at a process start).
    SignedOutNotice.resetForNewRun();
  });
  tearDown(() {
    SignedOutNotice.clear();
    BiometricSignIn.instance = null;
  });

  final shotKey = GlobalKey();
  Widget host(Widget child) => ScreenUtilInit(
    designSize: const Size(390, 844),
    builder: (_, __) => MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('sv'),
      builder: (_, navigator) =>
          RepaintBoundary(key: shotKey, child: navigator!),
      home: child,
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var k = 0; k < 6; k++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapUnlock(WidgetTester tester, {bool wait = true}) async {
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('bio-quick-unlock')));
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    if (wait) {
      await settle(tester);
    } else {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots == null) return;
    final render =
        shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// Face ID turned on, signed in, then "Logga ut" (the rider's own).
  Future<World> loggedOut(WidgetTester? tester, {bool? keep}) async {
    final w = World()..keepAfterSignOut = keep;
    Future<void> run() async {
      BiometricSignIn.instance = w.bio;
      await w.bio.rememberPhone('+46701234567');
      expect(await w.bio.enable(reason: 'x'), isTrue);
      await w.bio.reportStatus();
      await w.tokens.save(access: 'a.b.c', refresh: 'rt_1');
      await w.auth.signOut();
    }

    if (tester == null) {
      await run();
    } else {
      await tester.runAsync(run);
    }
    w.vault.reads = 0;
    return w;
  }

  // The rider's real sign-in screen; it holds the gate (BiometricSignIn.instance).
  Widget gate(World w) => SignIn(controller: w.auth);

  group('after Logga ut (keepAfterSignOut on, the default)', () {
    test('the token and the masked number stay; nothing is revoked', () async {
      final w = await loggedOut(null);
      expect(await w.bio.isOn(), isTrue);
      expect(w.vault.token, 'bt_first');
      expect(await w.bio.maskedPhone(), '+46 70 *** ** 67');
      expect(
        w.calls.where((c) => c.endsWith('/auth/biometric/revoke')),
        isEmpty,
      );
      expect(w.calls.where((c) => c.endsWith('/auth/sign-out')), hasLength(1));
    });

    test(
      'also when the server never answered keepAfterSignOut (default on)',
      () async {
        final w = await loggedOut(null);
        expect(w.bodies.keys.any((k) => k.endsWith('/status')), isTrue);
        expect(await w.bio.isOn(), isTrue);
      },
    );

    testWidgets(
      'the v3 block, with the same keys as on open; right after Logga ut no scan until the tap (owner "Wait for a tap")',
      (tester) async {
        tester.view.physicalSize = const Size(1179, 2556);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final w = await loggedOut(tester);
        w.vault.readError = const BiometricCancelled();
        await tester.pumpWidget(host(gate(w)));
        await settle(tester);
        expect(w.vault.reads, 0, reason: 'owner "Wait for a tap"');
        await tester.pump(const Duration(seconds: 2));
        expect(w.vault.reads, 0, reason: 'still no scan by itself');
        for (final key in [
          'bio-quick',
          'bio-quick-phone',
          'bio-quick-unlock',
          'bio-quick-other',
        ]) {
          expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
        }
        expect(find.text('Välkommen tillbaka'), findsOneWidget);
        expect(find.text('+46 70 *** ** 67'), findsOneWidget);
        expect(find.text('Logga in med Face ID'), findsOneWidget);
        expect(find.text('Annan metod'), findsOneWidget);
        expect(find.text('Använd SMS i stället'), findsNothing);
        await shot(tester, 'rider-after-logout-sv');
        await tapUnlock(tester);
        expect(w.vault.reads, 1, reason: 'the tap starts the scan');
        await tester.tap(find.byKey(const ValueKey('bio-quick-other')));
        await settle(tester);
        expect(find.byKey(const ValueKey('bio-quick')), findsNothing);
        expect(find.byKey(const ValueKey('bio-back-to-quick')), findsOneWidget);
        await shot(tester, 'rider-after-logout-annan-metod-sv');
      },
    );

    testWidgets(
      'scan ok: blur, then "Loggar in…" + Avbryt, then the app (as on open)',
      (tester) async {
        final w = await loggedOut(tester);
        var entered = 0;
        final scan = Completer<void>();
        w.vault.hold = scan;
        w.refreshHold = Completer<void>();
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(
              auth: w.auth,
              service: w.bio,
              signIn: (quick) =>
                  Scaffold(body: quick?.block(() {}) ?? const SizedBox()),
              onSignedIn: (_) async => entered++,
            ),
          ),
        );
        await settle(tester);
        expect(w.vault.reads, 0);
        await tapUnlock(tester, wait: false);
        expect(find.byKey(const ValueKey('bio-scan-blur')), findsOneWidget);
        scan.complete();
        await settle(tester);
        expect(find.byKey(const ValueKey('bio-signing-in')), findsOneWidget);
        expect(find.text('Loggar in…'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('bio-signing-in-cancel')),
          findsOneWidget,
        );
        w.refreshHold!.complete();
        await settle(tester);
        expect(entered, 1);
      },
    );

    testWidgets(
      'the server refuses: the token goes and today\'s SMS screen opens',
      (tester) async {
        final w = await loggedOut(tester);
        w.refreshStatus = 401;
        w.refreshReason = 'biometric_revoked';
        await tester.pumpWidget(host(gate(w)));
        await settle(tester);
        await tapUnlock(tester);
        expect(find.byKey(const ValueKey('bio-quick')), findsNothing);
        expect(find.byKey(const ValueKey('bio-back-to-quick')), findsNothing);
        expect(await tester.runAsync(w.bio.isOn), isFalse);
      },
    );
  });

  test(
    'keepAfterSignOut off (the admin): Logga ut drops the token (old rule)',
    () async {
      final w = await loggedOut(null, keep: false);
      expect(await w.bio.isOn(), isFalse);
      expect(w.vault.token, isNull);
    },
  );

  testWidgets('keepAfterSignOut off: today\'s SMS screen, no Face ID block', (
    tester,
  ) async {
    final w = await loggedOut(tester, keep: false);
    await tester.pumpWidget(host(gate(w)));
    await settle(tester);
    expect(find.byKey(const ValueKey('bio-quick')), findsNothing);
    expect(w.vault.reads, 0);
  });

  testWidgets('Face ID never turned on: Logga ut gives today\'s SMS screen', (
    tester,
  ) async {
    final w = World();
    await tester.runAsync(() async {
      BiometricSignIn.instance = w.bio;
      await w.tokens.save(access: 'a.b.c', refresh: 'rt_1');
      await w.auth.signOut();
    });
    await tester.pumpWidget(host(gate(w)));
    await settle(tester);
    expect(find.byKey(const ValueKey('bio-quick')), findsNothing);
    expect(w.vault.reads, 0);
  });

  group('Fable round 1 + owner "Wait for a tap" (v0.18.199)', () {
    testWidgets('cold start later (a new app run): autoScan works as before', (
      tester,
    ) async {
      // Fable round 3: the real sequence. Logga ut in this run sets the flag
      // and the scan waits for a tap ...
      final w = await loggedOut(tester);
      expect(SignedOutNotice.ownSignOut, isTrue);
      // ... then the app is opened again later: a new process (every static
      // reset, as at a real start; not a sign-in), the token still kept.
      SignedOutNotice.resetForNewRun();
      expect(await tester.runAsync(w.bio.isOn), isTrue);
      w.vault.readError = const BiometricCancelled();
      w.vault.reads = 0;
      await tester.pumpWidget(host(gate(w)));
      await settle(tester);
      expect(w.vault.reads, 1, reason: 'autoScan after a cold start');
    });

    testWidgets(
      'race: a background 401 session_ended during the own sign-out never deletes the kept token (AuthController.signOut)',
      (tester) async {
        final w = World()..refreshEnded = true;
        var checkedMidSignOut = false;
        w.onSignOut = () async {
          try {
            await w.api.get('/api/v1/race');
          } catch (_) {}
          // Fable round 3: checked DURING the sign-out (before anything clears
          // it afterwards): the 401 was not recorded as "ended by Movera".
          expect(SignedOutNotice.refused, isFalse);
          checkedMidSignOut = true;
        };
        await tester.runAsync(() async {
          BiometricSignIn.instance = w.bio;
          await w.bio.rememberPhone('+46701234567');
          expect(await w.bio.enable(reason: 'x'), isTrue);
          await w.tokens.save(access: 'a.b.c', refresh: 'rt_1');
          await w.auth.signOut();
          // A late one after the sign-out finished, too.
          try {
            await w.api.get('/api/v1/race');
          } catch (_) {}
        });
        expect(w.calls.where((c) => c.endsWith('/race')), isNotEmpty);
        expect(checkedMidSignOut, isTrue);
        w.vault.reads = 0;
        await tester.pumpWidget(host(gate(w)));
        await settle(tester);
        expect(find.byKey(const ValueKey('bio-quick')), findsOneWidget);
        expect(await tester.runAsync(w.bio.isOn), isTrue);
        expect(w.vault.token, 'bt_first');
        // Fable round 2: no "you were signed out" message after the own Logga ut.
        expect(SignedOutNotice.current.value, isNull);
      },
    );

    testWidgets(
      'the own sign-out flag is cleared by a real sign-in (Face ID)',
      (tester) async {
        final w = await loggedOut(tester);
        expect(SignedOutNotice.ownSignOut, isTrue);
        await tester.pumpWidget(
          host(
            BiometricUnlockGate(
              auth: w.auth,
              service: w.bio,
              signIn: (quick) =>
                  Scaffold(body: quick?.block(() {}) ?? const SizedBox()),
              onSignedIn: (_) async {},
            ),
          ),
        );
        await settle(tester);
        await tapUnlock(tester);
        expect(w.sentTokens, ['bt_first']);
        expect(SignedOutNotice.ownSignOut, isFalse);
      },
    );
  });

  group('the choice screen, first time or not (owner 2026-12-03)', () {
    const choiceKeys = [
      'bio-choice',
      'bio-choice-back',
      'bio-choice-glyph',
      'bio-choice-privacy',
      'bio-choice-use',
      'bio-choice-no',
      'bio-choice-later',
    ];
    void expectChoice() {
      for (final key in choiceKeys) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      }
      expect(find.text('Aktivera Face ID?'), findsNothing);
      expect(find.text('Inte nu'), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    }

    Widget launcher(Future<void> Function(BuildContext) go) => Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => unawaited(go(context)),
            child: const Text('go'),
          ),
        ),
      ),
    );

    testWidgets('first SMS sign-in: the full choice screen', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final w = World();
      await tester.pumpWidget(
        host(
          launcher(
            (c) =>
                offerBiometricSignIn(c, service: w.bio, phone: '+46701234567'),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await settle(tester);
      expectChoice();
      await shot(tester, 'rider-choice-first-sms-sv');
    });

    testWidgets('already signed in, on open: the same full choice screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final w = World();
      await tester.pumpWidget(
        host(launcher((c) => askBiometricOnOpen(c, service: w.bio))),
      );
      await tester.tap(find.text('go'));
      await settle(tester);
      expectChoice();
      await shot(tester, 'rider-choice-on-open-sv');
    });
  });
}

/// Screenshots only: the app's fonts (tests otherwise draw boxes).
Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final file = File(f);
      if (file.existsSync()) {
        loader.addFont(
          Future.value(ByteData.sublistView(file.readAsBytesSync())),
        );
      }
    }
    await loader.load();
  }

  // google_fonts names each weight Urbanist_<weight> (no fetch in tests);
  // FACEID_FONTS = a folder with Urbanist-500/600/800.ttf and Poppins.
  final dir = Platform.environment['FACEID_FONTS'] ?? '';
  for (final (name, file) in [
    ('Urbanist_regular', 500),
    ('Urbanist_500', 500),
    ('Urbanist_600', 600),
    ('Urbanist_700', 800),
    ('Urbanist_800', 800),
  ]) {
    await load(name, ['$dir/Urbanist-$file.ttf']);
  }
  // The choice screen's Poppins (Poppins-Regular/Medium/SemiBold/Bold.ttf).
  for (final (name, file) in [
    ('Poppins_regular', 'Regular'),
    ('Poppins_500', 'Medium'),
    ('Poppins_600', 'SemiBold'),
    ('Poppins_700', 'Bold'),
  ]) {
    await load(name, ['$dir/Poppins-$file.ttf']);
  }
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  await load('MaterialIcons', [
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
  await load('Roboto', [
    '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
  ]);
}
