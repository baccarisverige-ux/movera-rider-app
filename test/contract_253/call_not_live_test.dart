import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/core/api/api_error.dart';
import 'package:movera_rider/features/calls/domain/trip_call_session.dart';
import 'package:movera_rider/features/calls/presentation/call_screen.dart';
import 'package:movera_rider/l10n/l10n.dart';

import '../calls/in_app_call_test.dart' show FakeApi, FakeEngine;

/// Contract 0.18.253 (3), inAppCalls.push.when (L-CALL-PUSH-LATE): the
/// server decides. Answer on a call that no longer rings is 409
/// invalid_transition, reason call_not_live; the app closes the incoming
/// call sheet without 'Call failed' and without a sound.
class _LateApi extends FakeApi {
  @override
  Future<Map<String, dynamic>> answer(String callId) async {
    sent.add('answer:$callId');
    throw const ApiError(
      code: 'invalid_transition',
      message: 'The call is not ringing any more.',
      statusCode: 409,
      reason: 'call_not_live',
    );
  }
}

/// Any other refusal of Answer is still a failed call.
class _BrokenApi extends FakeApi {
  @override
  Future<Map<String, dynamic>> answer(String callId) async {
    sent.add('answer:$callId');
    throw const ApiError(
      code: 'internal',
      message: 'Something went wrong.',
      statusCode: 500,
    );
  }
}

TripCallSession _incoming(FakeApi api) => TripCallSession.incoming(
  api: api,
  engine: FakeEngine(),
  call: const IncomingCall(callId: 'cll_1', tripId: 't1', from: 'driver'),
  side: 'rider',
  ice: const [],
);

Future<void> _open(WidgetTester tester, TripCallSession s) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => TripCallScreen.open(context, s, name: 'Anna'),
            child: const Text('trip'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('trip'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => L10n.use('en'));
  final answer = find.byKey(const ValueKey<String>('call-answer'));

  testWidgets('Answer on a call that no longer rings: the sheet closes at '
      'once, no "Call failed", nothing more sent', (tester) async {
    final api = _LateApi();
    final s = _incoming(api);
    await _open(tester, s);
    expect(s.state, TripCallState.ringing);
    await tester.tap(answer);
    // Not the 2 seconds a failed or ended call stays on screen: the
    // closing animation only.
    await tester.pump();
    expect(find.text(L10n.current.callFailed), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(L10n.current.callFailed), findsNothing);
    expect(find.byType(TripCallScreen), findsNothing);
    expect(s.state, isNot(TripCallState.failed));
    expect(s.over, isTrue);
    // The call is over on the server: no end of our own, no failed.
    expect(api.sent, ['answer:cll_1']);
  });

  testWidgets('another refusal of Answer is still "Call failed"', (
    tester,
  ) async {
    final api = _BrokenApi();
    final s = _incoming(api);
    await _open(tester, s);
    await tester.tap(answer);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(s.state, TripCallState.failed);
    expect(find.text(L10n.current.callFailed), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
