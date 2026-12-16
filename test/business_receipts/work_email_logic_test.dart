import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/features/business_receipts/data/demo_business_receipt_email.dart';
import 'package:movera_rider/features/business_receipts/application/business_receipt_email_controller.dart';
import 'package:movera_rider/features/business_receipts/data/business_receipt_email_repository.dart';
import 'package:movera_rider/features/business_receipts/domain/work_email.dart';

/// Payment screens D-5 (owner pictures 9a–9g; Fable P2 rulings 2026-12-16):
/// the rider's Business work e-mail for receipts. The server (PR #405) owns
/// the code, its life (10 minutes), the resend wait (resendAt) and every
/// limit; the app shows its answers, never invents a number.
const _address = 'anna@company.se';
final _t0 = DateTime.utc(2026, 12, 16, 12);

ApiError _error(
  int status,
  String code, {
  String? reason,
  Duration? retryAfter,
}) => ApiError(
  code: code,
  message: code,
  statusCode: status,
  reason: reason,
  retryAfter: retryAfter,
);

/// A scripted server for the controller: answers in order, records calls.
class _Server implements BusinessReceiptEmailRepository {
  _Server({this.state});

  WorkEmailState? state;
  final calls = <String>[];
  final startAnswers = <Object>[];
  final verifyAnswers = <Object>[];

  @override
  Future<WorkEmailState?> load() async {
    calls.add('load');
    return state;
  }

  @override
  Future<WorkEmailStart> start(String email) async {
    calls.add('start $email');
    final next = startAnswers.removeAt(0);
    if (next is WorkEmailStart) return next;
    throw next;
  }

  @override
  Future<VerifiedWorkEmail> verify(String challengeId, String code) async {
    calls.add('verify $challengeId $code');
    final next = verifyAnswers.removeAt(0);
    if (next is VerifiedWorkEmail) return next;
    throw next;
  }
}

WorkEmailStart _sent({String id = 'bre_1', DateTime? at, bool sent = true}) {
  final when = at ?? _t0;
  return WorkEmailStart(
    challengeId: id,
    expiresAt: when.add(const Duration(minutes: 10)),
    resendAt: when.add(const Duration(seconds: 60)),
    sent: sent,
  );
}

void main() {
  group('repository (HTTP)', () {
    late List<http.Request> seen;
    late http.Response Function(http.Request) answer;
    ApiBusinessReceiptEmailRepository repo() {
      seen = [];
      return ApiBusinessReceiptEmailRepository(
        ApiClient(
          env: const AppEnv(
            flavor: AppFlavor.staging,
            apiBaseUrl: 'https://x.invalid',
          ),
          client: MockClient((request) async {
            seen.add(request);
            return answer(request);
          }),
        ),
      );
    }

    http.Response json(int status, Object body, [Map<String, String>? h]) =>
        http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json', ...?h},
        );

    test('GET reads the verified address and the open code', () async {
      answer = (_) => json(200, {
        'verified': {'email': _address, 'verifiedAt': '2026-12-16T11:00:00Z'},
        'pending': {
          'challengeId': 'bre_2',
          'email': 'new@company.se',
          'expiresAt': '2026-12-16T12:10:00Z',
          'resendAt': '2026-12-16T12:01:00Z',
        },
      });
      final r = repo();
      final state = (await r.load())!;
      expect(seen.single.method, 'GET');
      expect(seen.single.url.path, '/api/v1/rider/business-receipt-email');
      expect(state.verified!.email, _address);
      expect(state.pending!.challengeId, 'bre_2');
      expect(state.pending!.resendAt, DateTime.utc(2026, 12, 16, 12, 1));
    });

    test(
      'an older server without the route: null (the section is hidden)',
      () async {
        answer = (_) => json(404, {
          'code': 'not_found',
          'message': 'Route GET:/api/v1/rider/business-receipt-email not found',
        });
        expect(await repo().load(), isNull);
      },
    );

    test(
      'start posts the address and reads the answer; verify posts the code',
      () async {
        answer = (request) => request.url.path.endsWith('/start')
            ? json(202, {
                'challengeId': 'bre_1',
                'expiresAt': '2026-12-16T12:10:00Z',
                'resendAt': '2026-12-16T12:01:00Z',
                'delivery': 'sent',
              })
            : json(200, {
                'email': _address,
                'verifiedAt': '2026-12-16T12:02:00Z',
              });
        final r = repo();
        final start = await r.start(_address);
        expect(jsonDecode(seen.single.body), {'email': _address});
        expect(start.sent, isTrue);
        expect(start.resendAt, DateTime.utc(2026, 12, 16, 12, 1));
        final verified = await r.verify('bre_1', '481516');
        expect(
          seen.last.url.path,
          '/api/v1/rider/business-receipt-email/verify',
        );
        expect(jsonDecode(seen.last.body), {
          'challengeId': 'bre_1',
          'code': '481516',
        });
        expect(verified.email, _address);
      },
    );

    test('delivery pending_provider (or missing) is not "sent"', () async {
      answer = (_) => json(202, {
        'challengeId': 'bre_1',
        'expiresAt': '2026-12-16T12:10:00Z',
        'resendAt': '2026-12-16T12:01:00Z',
        'delivery': 'pending_provider',
      });
      expect((await repo().start(_address)).sent, isFalse);
    });

    test(
      'a refusal comes through as the ApiError (reason, Retry-After)',
      () async {
        answer = (_) => json(
          429,
          {
            'code': 'rate_limited',
            'message': 'Wait',
            'reason': 'otp_resend_too_soon',
          },
          {'retry-after': '42'},
        );
        await expectLater(
          repo().start(_address),
          throwsA(
            isA<ApiError>()
                .having((e) => e.detail, 'detail', 'otp_resend_too_soon')
                .having(
                  (e) => e.retryAfter,
                  'retryAfter',
                  const Duration(seconds: 42),
                ),
          ),
        );
      },
    );
  });

  group('demo server (in-process mock)', () {
    setUp(DemoWorkEmail.reset);
    test('the same flow: nothing → code → wrong code → verified', () async {
      final repo = ApiBusinessReceiptEmailRepository(
        ApiClient(client: InProcessMockClient()),
      );
      final empty = (await repo.load())!;
      expect(empty.verified, isNull);
      final start = await repo.start(_address);
      expect(start.sent, isTrue);
      expect((await repo.load())!.pending!.email, _address);
      await expectLater(
        repo.verify(start.challengeId, '000000'),
        throwsA(
          isA<ApiError>().having((e) => e.detail, 'detail', 'invalid_otp_code'),
        ),
      );
      final ok = await repo.verify(start.challengeId, DemoWorkEmail.code);
      expect(ok.email, _address);
      expect((await repo.load())!.verified!.email, _address);
    });
  });

  test('the address is never written to the app log (start, wrong code, '
      'refusal, verify)', () async {
    DemoWorkEmail.reset();
    final lines = <String>[];
    final before = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => lines.add('$message');
    try {
      final c = BusinessReceiptEmailController(
        ApiBusinessReceiptEmailRepository(
          ApiClient(client: InProcessMockClient()),
        ),
      );
      await c.load();
      c.beginAdd();
      await c.submitEmail('secret.person@');
      await c.submitEmail('secret.person@company.se');
      await c.submitCode('000000');
      await c.submitCode(DemoWorkEmail.code);
      expect(c.phase, WorkEmailPhase.verified);
    } finally {
      debugPrint = before;
    }
    expect(lines, isNotEmpty);
    expect(lines.join('\n'), isNot(contains('secret.person')));
  });

  group('controller', () {
    late DateTime now;
    BusinessReceiptEmailController make(_Server server) =>
        BusinessReceiptEmailController(server, clock: () => now);
    setUp(() => now = _t0);

    test('older server: hidden; nothing verified: the add row', () async {
      final hidden = make(_Server());
      await hidden.load();
      expect(hidden.phase, WorkEmailPhase.hidden);
      final empty = make(_Server(state: const WorkEmailState()));
      await empty.load();
      expect(empty.phase, WorkEmailPhase.add);
    });

    test(
      'a load failure (offline) hides the section, never an error page',
      () async {
        final c = BusinessReceiptEmailController(
          _ThrowingLoad(),
          clock: () => now,
        );
        await c.load();
        expect(c.phase, WorkEmailPhase.hidden);
      },
    );

    test('verified: the address; an open code: the code step with the '
        "server's resend time (survives leaving and re-opening)", () async {
      final verified = make(
        _Server(
          state: WorkEmailState(
            verified: VerifiedWorkEmail(email: _address, verifiedAt: _t0),
          ),
        ),
      );
      await verified.load();
      expect(verified.phase, WorkEmailPhase.verified);
      expect(verified.verified!.email, _address);

      final open = make(
        _Server(
          state: WorkEmailState(
            pending: PendingWorkEmail(
              challengeId: 'bre_9',
              email: _address,
              expiresAt: _t0.add(const Duration(minutes: 9)),
              resendAt: _t0.add(const Duration(seconds: 42)),
            ),
          ),
        ),
      );
      await open.load();
      expect(open.phase, WorkEmailPhase.code);
      expect(open.resendIn, const Duration(seconds: 42));
      expect(open.canResend, isFalse);
      now = _t0.add(const Duration(seconds: 42));
      expect(open.canResend, isTrue);
    });

    test(
      'Verify: a code is sent → the code step; the right code → verified',
      () async {
        final server = _Server(state: const WorkEmailState())
          ..startAnswers.add(_sent())
          ..verifyAnswers.add(
            VerifiedWorkEmail(email: _address, verifiedAt: _t0),
          );
        final c = make(server);
        await c.load();
        c.beginAdd();
        expect(c.phase, WorkEmailPhase.editing);
        await c.submitEmail('  Anna@Company.se ');
        expect(server.calls.last, 'start anna@company.se');
        expect(c.phase, WorkEmailPhase.code);
        expect(c.codeEmail, _address);
        expect(c.resendIn, const Duration(seconds: 60));
        await c.submitCode('481516');
        expect(server.calls.last, 'verify bre_1 481516');
        expect(c.phase, WorkEmailPhase.verified);
        expect(c.verified!.email, _address);
      },
    );

    test('a bad address is refused on the phone, nothing sent', () async {
      final server = _Server(state: const WorkEmailState());
      final c = make(server);
      await c.load();
      c.beginAdd();
      for (final bad in ['no-at', 'a@b', '']) {
        await c.submitEmail(bad);
        expect(c.error?.kind, WorkEmailErrorKind.invalidEmail);
      }
      expect(server.calls, ['load']);
    });

    test('every server answer has its own error, nothing invented', () async {
      final cases = <Object, WorkEmailErrorKind>{
        _error(400, 'invalid_request', reason: 'invalid_email'):
            WorkEmailErrorKind.invalidEmail,
        _error(429, 'rate_limited', reason: 'change_too_many'):
            WorkEmailErrorKind.tooManyCodes,
        _error(429, 'rate_limited', reason: 'otp_too_many_attempts'):
            WorkEmailErrorKind.tooManyWrong,
        const ApiError(code: 'NETWORK', message: 'offline'):
            WorkEmailErrorKind.offline,
        _error(500, 'internal'): WorkEmailErrorKind.failed,
      };
      for (final entry in cases.entries) {
        final server = _Server(state: const WorkEmailState())
          ..startAnswers.add(entry.key);
        final c = make(server);
        await c.load();
        c.beginAdd();
        await c.submitEmail(_address);
        expect(c.error?.kind, entry.value, reason: '${entry.key}');
        expect(c.phase, WorkEmailPhase.editing);
      }
    });

    test('the e-mail service did not take it: said, and the code step stays '
        'closed', () async {
      final server = _Server(state: const WorkEmailState())
        ..startAnswers.add(_sent(sent: false));
      final c = make(server);
      await c.load();
      c.beginAdd();
      await c.submitEmail(_address);
      expect(c.error?.kind, WorkEmailErrorKind.notSent);
      expect(c.phase, WorkEmailPhase.editing);
    });

    test(
      'code answers: wrong, expired, unknown code, too many wrong',
      () async {
        final cases = <Object, WorkEmailErrorKind>{
          _error(400, 'invalid_request', reason: 'invalid_otp_code'):
              WorkEmailErrorKind.wrongCode,
          _error(410, 'otp_expired'): WorkEmailErrorKind.expired,
          _error(400, 'invalid_request', reason: 'invalid_email_challenge'):
              WorkEmailErrorKind.expired,
          _error(
            429,
            'rate_limited',
            reason: 'otp_too_many_attempts',
            retryAfter: const Duration(minutes: 20),
          ): WorkEmailErrorKind.tooManyWrong,
        };
        for (final entry in cases.entries) {
          final server = _Server(state: const WorkEmailState())
            ..startAnswers.add(_sent())
            ..verifyAnswers.add(entry.key);
          final c = make(server);
          await c.load();
          c.beginAdd();
          await c.submitEmail(_address);
          await c.submitCode('000000');
          expect(c.error?.kind, entry.value, reason: '${entry.key}');
          expect(c.phase, WorkEmailPhase.code);
        }
      },
    );

    test('Resend: only once the server allows it; a too-soon answer restarts '
        'the wait from Retry-After', () async {
      final server = _Server(state: const WorkEmailState())
        ..startAnswers.addAll([
          _sent(),
          _error(
            429,
            'rate_limited',
            reason: 'otp_resend_too_soon',
            retryAfter: const Duration(seconds: 7),
          ),
        ]);
      final c = make(server);
      await c.load();
      c.beginAdd();
      await c.submitEmail(_address);
      await c.resend();
      expect(server.calls.where((s) => s.startsWith('start')), hasLength(1));
      now = _t0.add(const Duration(seconds: 60));
      await c.resend();
      expect(c.error?.kind, WorkEmailErrorKind.resendTooSoon);
      expect(c.resendIn, const Duration(seconds: 7));
      expect(c.canResend, isFalse);
    });

    test('Change: back to the address field; a verified address stays '
        'verified until the new one is', () async {
      final server = _Server(
        state: WorkEmailState(
          verified: VerifiedWorkEmail(email: _address, verifiedAt: _t0),
        ),
      )..startAnswers.add(_sent());
      final c = make(server);
      await c.load();
      c.beginChange();
      expect(c.phase, WorkEmailPhase.editing);
      expect(c.verified!.email, _address);
      await c.submitEmail('anna.b@company.se');
      expect(c.phase, WorkEmailPhase.code);
      c.changeAddress();
      expect(c.phase, WorkEmailPhase.editing);
      expect(c.draftEmail, 'anna.b@company.se');
      expect(c.verified!.email, _address);
      c.cancel();
      expect(c.phase, WorkEmailPhase.verified);
    });

    test('a double tap on Verify sends once', () async {
      final server = _Server(state: const WorkEmailState())
        ..startAnswers.addAll([_sent(), _sent(id: 'bre_2')]);
      final c = make(server);
      await c.load();
      c.beginAdd();
      await Future.wait([c.submitEmail(_address), c.submitEmail(_address)]);
      expect(server.calls.where((s) => s.startsWith('start')), hasLength(1));
    });
  });
}

class _ThrowingLoad implements BusinessReceiptEmailRepository {
  @override
  Future<WorkEmailState?> load() async =>
      throw const ApiError(code: 'NETWORK', message: 'offline');
  @override
  Future<WorkEmailStart> start(String email) => throw UnimplementedError();
  @override
  Future<VerifiedWorkEmail> verify(String challengeId, String code) =>
      throw UnimplementedError();
}
