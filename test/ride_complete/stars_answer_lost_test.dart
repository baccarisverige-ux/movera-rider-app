// The stars are on the server but their answer never came. Sent again as they
// were: they count as saved, the tip goes out and the page closes as after a
// normal Done. Changed since: the tip goes out once, and the page stays and
// says that the change is not saved.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movera_rider/app/config/env.dart';
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/navigator_key.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/contracts/money.dart';
import 'package:movera_rider/shared/formatters/money.dart';
import 'package:movera_rider/core/realtime/mock_ride_realtime.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/features/ride_complete/application/ride_complete_controller.dart';
import 'package:movera_rider/features/ride_complete/data/ride_feedback_repository.dart';
import 'package:movera_rider/features/ride_complete/presentation/ride_completed.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stars and tip as movera-server takes them: each once per trip; the same
/// key gets the first answer again.
class Server {
  bool loseRating = false;
  bool loseTip = false;
  bool offline = false;

  /// A reason to refuse the stars with.
  String? refuse;

  /// A reason to refuse the tip with.
  String? refuseTip;
  int ratings = 0;
  int tips = 0;
  final kept = <String, (String, String)>{};
  final log = <String>[];

  Future<http.Response> call(http.Request r) async {
    final key = r.headers['Idempotency-Key'] ?? '';
    final name = r.url.pathSegments.last;
    log.add('${r.method} $name ${r.body}');
    if (offline) throw http.ClientException('no line');
    if (r.method != 'POST') return http.Response('{}', 404);
    if (kept[key] case (final body, final answer)) {
      return body == r.body
          ? http.Response(answer, 201)
          : http.Response(
              jsonEncode({
                'code': 'conflict',
                'reason': 'idempotency_key_reused',
              }),
              409,
            );
    }
    if (name == 'rating') {
      if (refuse != null) {
        return http.Response(
          jsonEncode({'code': 'invalid_transition', 'reason': refuse}),
          409,
        );
      }
      if (ratings > 0) {
        return http.Response(
          jsonEncode({'code': 'invalid_transition', 'reason': 'already_rated'}),
          409,
        );
      }
      ratings++;
    } else if (name == 'tip') {
      if (refuseTip != null) {
        return http.Response(
          jsonEncode({'code': 'conflict', 'reason': refuseTip}),
          409,
        );
      }
      if (tips > 0) {
        return http.Response(
          jsonEncode({'code': 'conflict', 'reason': 'tip_already_given'}),
          409,
        );
      }
      tips++;
    }
    kept[key] = (r.body, '{"ok":true}');
    if (name == 'rating' && loseRating) {
      loseRating = false;
      throw http.ClientException('connection closed');
    }
    if (name == 'tip' && loseTip) {
      loseTip = false;
      throw http.ClientException('connection closed');
    }
    return http.Response('{"ok":true}', 201);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  MockRideRealtime? live;

  /// The ride's live feed has a timer: stopped inside the test.
  void page(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(name, (tester) async {
        try {
          await body(tester);
        } finally {
          live?.dispose();
          live = null;
        }
      });

  Future<Server> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    AppScope.instance.ride
      ..rideId = 'trp_rate_0001'
      ..status = RideStatus.ratingPending;
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = Server();
    final realtime = live = MockRideRealtime(
      api: ApiClient(client: InProcessMockClient()),
    );
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(1200, 2400),
        builder: (_, _) => MaterialApp(
          navigatorKey: moveraNavigatorKey,
          home: const Scaffold(body: Text('home-root')),
        ),
      ),
    );
    moveraNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => RideCompleted(
          status: RideStatus.ratingPending,
          rideId: 'trp_rate_0001',
          realtime: realtime,
          showConnectionBanner: false,
          controller: RideCompleteController(
            serverCurrency: (_) async => 'SEK',
            feedback: RideFeedbackRepository(
              api: ApiClient(
                env: const AppEnv(
                  flavor: AppFlavor.staging,
                  apiBaseUrl: 'https://api.example.test',
                ),
                client: MockClient(server.call),
              ),
            ),
          ),
          receiptLoader: (_) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return server;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  final done = find.byKey(const ValueKey('ride-completed-done'));
  final tip20 = find.text(formatMoneyShort(const Money(2000)));

  page('control: stars and tip, the TIP answer lost: Done '
      'again gives one tip', (tester) async {
    final server = await open(tester);
    server.loseTip = true;
    await tap(tester, find.byIcon(Icons.star_rounded).at(4));
    await tap(tester, tip20);
    await tap(tester, done);
    await tap(tester, done);
    expect(server.ratings, 1);
    expect(server.tips, 1);
    expect(find.byType(RideCompleted), findsNothing);
  });

  const failed = 'Couldn\u2019t save your trip feedback or History. Try again.';
  String? told(WidgetTester tester) {
    final error = find.byKey(const ValueKey('completion-submit-error'));
    return error.evaluate().isEmpty ? null : tester.widget<Text>(error).data;
  }

  Finder star(int n) => find.byIcon(Icons.star_rounded).at(n - 1);
  bool isOpen() => find.byType(RideCompleted).evaluate().isNotEmpty;

  /// Five stars, Done, the answer lost: the page stays and says so.
  Future<Server> lost(WidgetTester tester) async {
    final server = await open(tester);
    server.loseRating = true;
    await tap(tester, star(5));
    await tap(tester, done);
    expect(server.ratings, 1, reason: 'the stars are on the server');
    expect(isOpen(), isTrue);
    expect(told(tester), failed);
    return server;
  }

  page('a tip added after the answer was lost: one tip, and the page '
      'closes', (tester) async {
    final server = await lost(tester);
    await tap(tester, tip20);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 1));
    expect(isOpen(), isFalse);
  });

  page('other stars after the answer was lost: the page stays and says so, '
      'also at the next Done; the first stars again close it', (tester) async {
    final server = await lost(tester);
    await tap(tester, star(4));
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 0));
    expect(isOpen(), isTrue);
    expect(told(tester), failed);
    await tap(tester, done);
    expect(isOpen(), isTrue);
    expect(told(tester), failed);
    await tap(tester, star(5));
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 0));
    expect(isOpen(), isFalse);
  });

  page('"don\u2019t match again" ticked after the answer was lost: one tip, '
      'and the page stays and says so', (tester) async {
    final server = await lost(tester);
    await tap(tester, star(1));
    await tap(tester, find.byKey(const ValueKey('dont-match-again')));
    await tap(tester, tip20);
    await tap(tester, done);
    expect(
      server.log.where((l) => l.contains('"dontMatchAgain":true')),
      hasLength(1),
    );
    expect((server.ratings, server.tips), (1, 1));
    expect(isOpen(), isTrue);
    expect(told(tester), failed);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 1));
    expect(
      server.log.where((l) => l.startsWith('POST tip')),
      hasLength(1),
      reason: 'the same tip is not sent again',
    );
    expect(isOpen(), isTrue);
    expect(told(tester), failed);
  });

  page('control: "don\u2019t match again" ticked the first time too: Done '
      'again with a tip closes', (tester) async {
    final server = await open(tester);
    server.loseRating = true;
    await tap(tester, star(1));
    await tap(tester, find.byKey(const ValueKey('dont-match-again')));
    await tap(tester, done);
    expect(told(tester), failed);
    await tap(tester, tip20);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 1));
    expect(isOpen(), isFalse);
  });

  page('control: the stars never left the phone, then changed: saved as '
      'changed', (tester) async {
    final server = await open(tester);
    server.offline = true;
    await tap(tester, star(5));
    await tap(tester, done);
    expect(told(tester), failed);
    server.offline = false;
    await tap(tester, star(4));
    await tap(tester, done);
    expect(server.log.last, contains('"stars":4'));
    expect(server.ratings, 1);
    expect(isOpen(), isFalse);
  });

  page('a comment added after the answer was lost: one tip, and '
      'the page stays and says so', (tester) async {
    final server = await lost(tester);
    final comment = find.byKey(const ValueKey('rating-comment'));
    await tester.ensureVisible(comment);
    await tester.enterText(comment, 'Thanks');
    await tester.pumpAndSettle();
    await tap(tester, tip20);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 1));
    expect(isOpen(), isTrue);
    expect(told(tester), failed);
  });

  page('the answer to that tip is lost too: Done again is the same '
      'tip', (tester) async {
    final server = await lost(tester);
    server.loseTip = true;
    await tap(tester, tip20);
    await tap(tester, done);
    expect(isOpen(), isTrue);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 1));
    expect(isOpen(), isFalse);
  });

  page('control: nothing changed after the answer was lost: Done again '
      'closes', (tester) async {
    final server = await lost(tester);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 0));
    expect(isOpen(), isFalse);
  });

  page('control: Done twice fast: stars and tip once', (tester) async {
    final server = await open(tester);
    await tap(tester, star(5));
    await tap(tester, tip20);
    await tester.ensureVisible(done);
    await tester.pumpAndSettle();
    await tester.tap(done);
    await tester.tap(done, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect((server.ratings, server.tips), (1, 1));
    expect(server.log.where((l) => l.startsWith('POST')), hasLength(2));
    expect(isOpen(), isFalse);
  });

  final tick = find.byKey(const ValueKey('dont-match-again'));

  for (final code in ['tips_not_available', 'tip_above_max']) {
    page('stars saved, the tip refused ($code), then "don\u2019t match again" '
        'ticked: the page stays and says it is not saved', (tester) async {
      final server = await open(tester);
      server.refuseTip = code;
      await tap(tester, star(1));
      await tap(tester, tip20);
      await tap(tester, done);
      expect((server.ratings, server.tips), (1, 0));
      expect(isOpen(), isTrue);
      await tap(tester, tip20);
      await tap(tester, tick);
      for (var i = 0; i < 2; i++) {
        await tap(tester, done);
        expect(isOpen(), isTrue, reason: 'the tick never left the phone');
        expect(told(tester), failed);
      }
      expect((server.ratings, server.tips), (1, 0));
      await tap(tester, tick);
      await tap(tester, done);
      expect(isOpen(), isFalse, reason: 'the tick is off again');
    });
  }

  page('control: ticked with the stars, the tip refused and taken off: the '
      'page closes', (tester) async {
    final server = await open(tester);
    server.refuseTip = 'tips_not_available';
    await tap(tester, star(1));
    await tap(tester, tick);
    await tap(tester, tip20);
    await tap(tester, done);
    expect(server.log.where((l) => l.contains('dontMatchAgain')), hasLength(1));
    expect(isOpen(), isTrue);
    await tap(tester, tip20);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 0));
    expect(isOpen(), isFalse);
  });

  page('control: stars saved, the tip refused and taken off: the page '
      'closes', (tester) async {
    final server = await open(tester);
    server.refuseTip = 'tips_not_available';
    await tap(tester, star(1));
    await tap(tester, tip20);
    await tap(tester, done);
    expect(isOpen(), isTrue);
    await tap(tester, tip20);
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 0));
    expect(isOpen(), isFalse);
  });

  page('control: a tip alone', (tester) async {
    final server = await open(tester);
    await tap(tester, tip20);
    await tap(tester, done);
    expect((server.ratings, server.tips), (0, 1));
    expect(isOpen(), isFalse);
  });

  page('control: no connection: the sentence, and Done again saves', (
    tester,
  ) async {
    final server = await open(tester);
    server.offline = true;
    await tap(tester, star(5));
    await tap(tester, tip20);
    await tap(tester, done);
    expect(told(tester), failed);
    expect((server.ratings, server.tips), (0, 0));
    server.offline = false;
    await tap(tester, done);
    expect((server.ratings, server.tips), (1, 1));
    expect(isOpen(), isFalse);
  });

  page('control: stars refused for another reason: the sentence, and '
      'no tip goes out', (tester) async {
    final server = await open(tester);
    server.refuse = 'rating_not_allowed';
    await tap(tester, star(5));
    await tap(tester, tip20);
    await tap(tester, done);
    expect(told(tester), failed);
    expect((server.ratings, server.tips), (0, 0));
    expect(isOpen(), isTrue);
  });
}
