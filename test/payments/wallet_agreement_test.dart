import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/payments/application/wallet_agreement_step.dart';
import 'package:movera_rider/features/payments/data/wallet_agreement_repository.dart';
import 'package:movera_rider/features/payments/presentation/wallet_agreement_sheet.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../ride_selection/real_fonts.dart';

/// Payment screens D-4b commit 1 (contract.json#cardPayments.walletAgreement,
/// 0.18.226): GET /rider/wallet-agreement, the agreement step of one booking
/// flow and the "Payment agreement" sheet (no picture: built from the
/// owner's words).
const _text =
    'By paying with Apple Pay you allow Movera to charge it later for this '
    'ride: a new hold if a booked ride waits longer than the hold lasts, '
    'extra costs of the ride, and any amount you still owe after a ride, '
    'also when you are not in the app.';

class _Repo implements WalletAgreementRepository {
  _Repo(this.answers);
  final List<Object> answers;
  final reads = <(String, String)>[];

  @override
  Future<WalletAgreement> read({
    required String method,
    required String zoneId,
  }) async {
    reads.add((method, zoneId));
    final answer = answers.length > 1 ? answers.removeAt(0) : answers.first;
    if (answer is WalletAgreement) return answer;
    throw answer;
  }
}

const _v1New = WalletAgreement(version: 1, text: _text, accepted: false);
const _v1Done = WalletAgreement(version: 1, text: _text, accepted: true);
const _v2New = WalletAgreement(
  version: 2,
  text: '$_text (v2)',
  accepted: false,
);

void main() {
  group('GET /rider/wallet-agreement', () {
    (ApiWalletAgreementRepository, List<Uri>) repo(Object body) {
      final urls = <Uri>[];
      final api = ApiClient(
        client: MockClient((req) async {
          urls.add(req.url);
          return http.Response(jsonEncode(body), 200);
        }),
        env: const AppEnv(
          flavor: AppFlavor.staging,
          apiBaseUrl: 'https://x.invalid',
        ),
      );
      return (ApiWalletAgreementRepository(api: api), urls);
    }

    test('asks for the wallet and the ride zone; reads the answer', () async {
      final (r, urls) = repo({'version': 1, 'text': _text, 'accepted': false});
      final a = await r.read(method: 'apple_pay', zoneId: 'zone 1');
      expect(a.version, 1);
      expect(a.text, _text);
      expect(a.accepted, isFalse);
      expect(urls.single.path, endsWith('/rider/wallet-agreement'));
      expect(urls.single.queryParameters, {
        'method': 'apple_pay',
        'zoneId': 'zone 1',
      });
    });

    for (final body in <Map<String, Object?>>[
      {'text': _text, 'accepted': true},
      {'version': '1', 'text': _text, 'accepted': true},
      {'version': 0, 'text': _text, 'accepted': true},
      {'version': 1, 'accepted': true},
      {'version': 1, 'text': '  ', 'accepted': true},
      {'version': 1, 'text': _text},
      {'version': 1, 'text': _text, 'accepted': 'yes'},
    ]) {
      test('a malformed answer throws (never a wallet ride without it): '
          '$body', () async {
        final (r, _) = repo(body);
        await expectLater(
          r.read(method: 'google_pay', zoneId: 'z'),
          throwsFormatException,
        );
      });
    }
  });

  group('the agreement step of one booking flow', () {
    test('accepted → no sheet; the version is the server\'s', () async {
      var asked = 0;
      final step = WalletAgreementStep(
        repository: _Repo([_v1Done]),
        ask: (_) async {
          asked++;
          return true;
        },
      );
      final out = await step.run(method: 'apple_pay', zoneId: 'z');
      expect(out, isA<WalletAgreementAgreed>());
      expect((out as WalletAgreementAgreed).version, 1);
      expect(asked, 0);
    });

    test('not accepted → the sheet with the server\'s text; Agree → '
        'agreed', () async {
      final shown = <WalletAgreement>[];
      final step = WalletAgreementStep(
        repository: _Repo([_v1New]),
        ask: (a) async {
          shown.add(a);
          return true;
        },
      );
      final out = await step.run(method: 'apple_pay', zoneId: 'z');
      expect((out as WalletAgreementAgreed).version, 1);
      expect(shown.single.text, _text);
    });

    test('dismissed → dismissed (nothing to send)', () async {
      final step = WalletAgreementStep(
        repository: _Repo([_v1New]),
        ask: (_) async => false,
      );
      expect(
        await step.run(method: 'apple_pay', zoneId: 'z'),
        isA<WalletAgreementDismissed>(),
      );
      // Not remembered: the next try asks again.
      var asked = 0;
      final again = WalletAgreementStep(
        repository: _Repo([_v1New]),
        ask: (_) async {
          asked++;
          return false;
        },
      );
      await again.run(method: 'apple_pay', zoneId: 'z');
      await again.run(method: 'apple_pay', zoneId: 'z');
      expect(asked, 2);
    });

    test(
      'inside one flow: asked once, read once (a repeat reuses it)',
      () async {
        final repo = _Repo([_v1New]);
        var asked = 0;
        final step = WalletAgreementStep(
          repository: repo,
          ask: (_) async {
            asked++;
            return true;
          },
        );
        for (var i = 0; i < 3; i++) {
          final out = await step.run(method: 'apple_pay', zoneId: 'z');
          expect((out as WalletAgreementAgreed).version, 1);
        }
        expect(asked, 1);
        expect(repo.reads, hasLength(1));
      },
    );

    test('a new flow reads again (nothing kept between flows)', () async {
      final repo = _Repo([_v1New, _v1Done]);
      Future<bool> agree(WalletAgreement _) async => true;
      await WalletAgreementStep(
        repository: repo,
        ask: agree,
      ).run(method: 'apple_pay', zoneId: 'z');
      await WalletAgreementStep(
        repository: repo,
        ask: agree,
      ).run(method: 'apple_pay', zoneId: 'z');
      expect(repo.reads, hasLength(2));
    });

    test('another wallet in the same flow reads its own agreement', () async {
      final repo = _Repo([_v1Done]);
      final step = WalletAgreementStep(
        repository: repo,
        ask: (_) async => true,
      );
      await step.run(method: 'apple_pay', zoneId: 'z');
      await step.run(method: 'google_pay', zoneId: 'z');
      expect(repo.reads, [('apple_pay', 'z'), ('google_pay', 'z')]);
    });

    test(
      'again (409 outdated): reads again and asks with the new text',
      () async {
        final repo = _Repo([_v1Done, _v2New]);
        final shown = <WalletAgreement>[];
        final step = WalletAgreementStep(
          repository: repo,
          ask: (a) async {
            shown.add(a);
            return true;
          },
        );
        await step.run(method: 'apple_pay', zoneId: 'z');
        final out = await step.run(
          method: 'apple_pay',
          zoneId: 'z',
          again: true,
        );
        expect((out as WalletAgreementAgreed).version, 2);
        expect(shown.single.version, 2);
        expect(repo.reads, hasLength(2));
      },
    );

    test('again, dismissed → dismissed and forgotten', () async {
      final repo = _Repo([_v1Done, _v2New]);
      final step = WalletAgreementStep(
        repository: repo,
        ask: (_) async => false,
      );
      await step.run(method: 'apple_pay', zoneId: 'z');
      expect(
        await step.run(method: 'apple_pay', zoneId: 'z', again: true),
        isA<WalletAgreementDismissed>(),
      );
    });

    for (final error in <Object>[
      const FormatException('wallet_agreement_answer'),
      const ApiError(
        code: 'invalid_request',
        message: 'm',
        statusCode: 400,
        reason: 'payment_method_not_available',
      ),
      const ApiError(code: 'NETWORK', message: 'offline'),
    ]) {
      test('unread ($error) → unread, the sheet never shows', () async {
        var asked = 0;
        final step = WalletAgreementStep(
          repository: _Repo([error]),
          ask: (_) async {
            asked++;
            return true;
          },
        );
        final out = await step.run(method: 'apple_pay', zoneId: 'z');
        expect(out, isA<WalletAgreementUnread>());
        expect((out as WalletAgreementUnread).error, same(error));
        expect(asked, 0);
      });
    }
  });

  group('the "Payment agreement" sheet', () {
    setUpAll(() async {
      GoogleFonts.config.allowRuntimeFetching = false;
      await loadRealFonts();
    });

    Future<Future<bool>> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold(body: ColoredBox(color: Color(0xFFE9E7E2)));
            },
          ),
        ),
      );
      final answer = WalletAgreementSheet.show(ctx, _v1New);
      await tester.pumpAndSettle();
      return answer;
    }

    testWidgets('title, the server text, one button → agreed', (tester) async {
      final answer = await open(tester);
      expect(find.text('Payment agreement'), findsOneWidget);
      expect(find.text(_text), findsOneWidget);
      expect(find.text('Agree and continue'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing, reason: 'one button');
      await tester.tap(find.byKey(const ValueKey('wallet-agreement-agree')));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(
        find.byKey(const ValueKey('wallet-agreement-sheet')),
        findsNothing,
      );
    });

    testWidgets('dismissed (tap outside) → not agreed', (tester) async {
      final answer = await open(tester);
      await tester.tapAt(const Offset(200, 40));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    test('sv and fr: the contract\'s words', () {
      final sv = lookupAppLocalizations(const Locale('sv'));
      final fr = lookupAppLocalizations(const Locale('fr'));
      expect(sv.walletAgreementTitle, 'Betalningsavtal');
      expect(sv.walletAgreementAgree, 'Godkänn och fortsätt');
      expect(fr.walletAgreementTitle, 'Accord de paiement');
      expect(fr.walletAgreementAgree, 'Accepter et continuer');
    });

    for (final (platform, device) in [
      (TargetPlatform.iOS, 'iphone'),
      (TargetPlatform.android, 'android'),
    ]) {
      testWidgets('golden: the sheet ($device; no picture, owner words)', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await open(tester);
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/wallet_agreement_sheet_$device.png'),
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  });
}
