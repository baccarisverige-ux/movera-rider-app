// Decision 96 (owner, picture 1 "Text only", Rules
// plan/following-a-plan/late-search-buttons-mock-2026-12-22.png; ANSWERS-G
// 20:34): when the search runs late, the grey step card with "Cancel
// request / Keep searching" goes. The heading reads "Still looking" and two
// plain words stand beside it, right: "Cancel" (grey, 500) and "Keep
// searching" (black, 600). No box, no line, no fill. The sentence under the
// heading is the step's own message from the server or the admin, else
// today's short one. What the words do stays the same. Each word: a touch
// area at least 48 high, no overlap, read as a button. When the line does
// not fit, the two words go on their own line under the sentence, right
// side, never cut. Pictures: build/late_search/ (before / after).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart'
    show GoogleMapsFlutterPlatform;
import 'package:http/http.dart' as http;
import 'package:movera_rider/app/di.dart';
import 'package:movera_rider/app/router/routes.dart';
import 'package:movera_rider/core/api/api_client.dart';
import 'package:movera_rider/core/api/in_process_mock_client.dart';
import 'package:movera_rider/core/realtime/ride_realtime.dart';
import 'package:movera_rider/features/active_ride/presentation/ride_terminal_state_sheet.dart';
import 'package:movera_rider/features/finding_driver/application/finding_driver_controller.dart';
import 'package:movera_rider/features/finding_driver/presentation/cancel_ride_sheet.dart';
import 'package:movera_rider/features/finding_driver/presentation/finding_drivers.dart';
import 'package:movera_rider/features/finding_driver/presentation/late_cancel_question.dart';
import 'package:movera_rider/features/finding_driver/presentation/late_search_heading.dart';
import 'package:movera_rider/features/finding_driver/presentation/ride_cancelled_sheet.dart';
import 'package:movera_rider/features/ride_booking/application/ride_restore_coordinator.dart';
import 'package:movera_rider/features/ride_booking/data/ride_snapshot_store.dart';
import 'package:movera_rider/features/ride_booking/domain/ride_status.dart';
import 'package:movera_rider/l10n/l10n.dart';
import 'package:movera_rider/shared/widgets/custom_google_map.dart';
import 'package:movera_rider/shared/widgets/navigation_transition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fixtures/fake_maps_platform.dart';
import '../fixtures/open_cancel_via_menu.dart';
import '../ride_selection/real_fonts.dart';

class _Realtime extends RideRealtime {
  final c = StreamController<RideRealtimeEvent>.broadcast();
  @override
  Stream<RideRealtimeEvent> subscribe(String rideId) => c.stream;
  @override
  Future<void> reconnectAndResync(String rideId) async {}
  @override
  Future<void> sendSignal({
    required String rideId,
    required RideRealtimeSignal signal,
    String? message,
  }) async {}
  @override
  void unsubscribe() {}
  @override
  void cancelRide() {}
  @override
  void dispose() => c.close();
}

/// Answers keep-waiting with 200; the rest goes to the in-process mock.
class _Server extends http.BaseClient {
  _Server(this.inner);
  final InProcessMockClient inner;
  final answers = <String>[];

  /// What was sent about a cancel: `cancel`, `cancel-reason`.
  final cancels = <String>[];
  final reasons = <Object?>[];

  /// The cancel's answer waits for this; [lost]: it never arrives.
  Completer<void>? hold;
  bool lost = false;

  /// The fee the server takes for the cancel.
  Object? charged;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.path.endsWith('/keep-waiting') && request is http.Request) {
      answers.add('${jsonDecode(request.body)['answer']}');
      return http.StreamedResponse(
        Stream.value(utf8.encode('{}')),
        200,
        headers: {'content-type': 'application/json'},
      );
    }
    final last = request.url.pathSegments.last;
    if (last == 'cancel' || last == 'cancel-reason') cancels.add(last);
    if (last == 'cancel' && request is http.Request) {
      reasons.add(jsonDecode(request.body)['reasonCode']);
      await hold?.future;
      if (lost) throw http.ClientException('lost');
      if (charged case final fee?) {
        await inner.send(request);
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode({
                'tripId': _id,
                'status': 'cancelled_by_rider',
                'cancellation': {'fee': fee, 'feeKind': 'cancel'},
              }),
            ),
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
    }
    return inner.send(request);
  }
}

const _words = {
  'en': ('Still looking', 'Cancel', 'Keep searching'),
  'sv': ('Letar fortfarande', 'Avbryt', 'Fortsätt'),
  'fr': ('Toujours en recherche', 'Annuler', 'Continuer'),
};

final _cancel = find.byKey(const ValueKey('late-search-cancel'));
final _keep = find.byKey(const ValueKey('late-search-keep'));
final _sentence = find.byKey(const ValueKey('late-search-sentence'));
final _shot = GlobalKey();

/// A new ride each test: the app keeps a ride's last version.
var _rides = 0;
String get _id => 'late$_rides';

late InProcessMockClient _mock;
late _Server _server;
late _Realtime _realtime;

Future<void> _open(
  WidgetTester t, {
  required String lang,
  required Size size,
  double text = 1.0,
  Duration searchTimeout = const Duration(seconds: 2),
}) async {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(top: 47, bottom: 34)
    ..viewPadding = const FakeViewPadding(top: 47, bottom: 34);
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  L10n.use(lang);
  AppScope.instance.realtime.markConnected();
  _mock.rides[_id] = {'id': _id, 'status': 'findingDriver'};
  AppScope.instance.ride
    ..rideId = _id
    ..status = RideStatus.findingDriver
    ..suppressRestore = false
    ..authoritativeVersion = null
    ..authoritativeUpdatedAt = null
    ..bookedPaymentMethodId = 'cash';
  final nav = GlobalKey<NavigatorState>();
  await t.pumpWidget(
    RepaintBoundary(
      key: _shot,
      child: ScreenUtilInit(
        designSize: const Size(375, 812),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (_, __) => MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: Locale(lang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          navigatorKey: nav,
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    ),
  );
  nav.currentState!.push(
    RideStageTransition(
      FindingDrivers(
        pickupAddress: 'Klockarvägen 39, 151 62 Södertälje',
        destinationAddress: 'Stockholm Central Station',
        pickupPosition: const LatLng(59.1962, 17.6279),
        destinationPosition: const LatLng(59.33, 18.0587),
        rideType: 'Movera',
        price: 259,
        paymentMethod: 'Pay in car',
        realtime: _realtime,
        searchStartedAt: DateTime.now(),
        controller: FindingDriverController(
          realtime: _realtime,
          api: ApiClient(client: _server),
          searchTimeout: searchTimeout,
        ),
      ),
      settings: const RouteSettings(name: AppRoutes.findingDriver),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

/// The search passes its time without a driver (today's grey card).
Future<void> _late(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// The server asks "keep waiting?" with the admin's own message.
Future<void> _step(
  WidgetTester t,
  String message, [
  Map<String, Object?> more = const {},
]) async {
  _realtime.c.add(
    RideRealtimeEvent(
      tripId: _id,
      status: RideStatus.findingDriver,
      sequence: 0,
      payload: {
        wholeProjectionKey: true,
        searchStepKey: {
          'id': 'kw1',
          'kind': 'keep_waiting',
          'message': message,
        },
        ...more,
      },
    ),
  );
  // The sheet redraws on its 1 s tick.
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _picture(WidgetTester t, String name) async {
  final boundary =
      _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/late_search/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// The word's text is laid out whole: one line, no ellipsis, nothing cut.
void _whole(WidgetTester t, Finder word, String text) {
  final label = find.descendant(of: word, matching: find.text(text));
  expect(label, findsOneWidget, reason: '"$text" shown');
  final paragraph = t.renderObject<RenderParagraph>(label);
  expect(paragraph.didExceedMaxLines, isFalse, reason: '"$text" not cut');
  final lines = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: text.length),
  );
  final tops = lines.map((b) => b.top.round()).toSet();
  expect(tops.length, 1, reason: '"$text" never broken inside');
  expect(
    paragraph.size.width + 0.5,
    greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
    reason: '"$text" not squeezed',
  );
}

/// The sentence's text lines, on screen.
List<Rect> _lines(WidgetTester t) {
  final paragraph = t.renderObject<RenderParagraph>(_sentence);
  final text = paragraph.text.toPlainText();
  final origin = paragraph.localToGlobal(Offset.zero);
  return [
    for (final b in paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: text.length),
    ))
      b.toRect().shift(origin),
  ];
}

/// The words' labels stand clear of the heading and of the sentence's
/// text (they may stand at the end of its last line, ANSWERS-G 21:12 (a)).
void _clear(WidgetTester t, String heading, String cancel, String keep) {
  final texts = [t.getRect(find.text(heading)), ..._lines(t)];
  for (final (word, label) in [(_cancel, cancel), (_keep, keep)]) {
    final rect = t.getRect(
      find.descendant(of: word, matching: find.text(label)),
    );
    for (final other in texts) {
      expect(
        rect.deflate(0.5).overlaps(other),
        isFalse,
        reason: '"$label" $rect clear of $other',
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadRealFonts();
  });
  setUp(() {
    GoogleMapsFlutterPlatform.instance = FakeMapsPlatform();
    CustomGoogleMap.debugWaitForMaps = false;
    SharedPreferences.setMockInitialValues({});
    RideSnapshotStore.epoch = 0;
    FindingDriverController.active = null;
    RideRestoreCoordinator.instance.showing = RestoredSurface.home;
    _rides++;
    _mock = InProcessMockClient();
    _server = _Server(_mock);
    _realtime = _Realtime();
  });
  tearDown(() {
    _realtime.dispose();
    AppScope.instance.ride.bookedPaymentMethodId = null;
    L10n.use('en');
  });

  for (final lang in const ['en', 'sv', 'fr']) {
    for (final size in const [Size(390, 844), Size(320, 568)]) {
      for (final text in const [1.0, 2.0]) {
        final name = '${lang}_${size.width.round()}_$text';
        testWidgets('$name: the late search is a heading and two plain '
            'words, whole, 48 high, apart, buttons', (t) async {
          final semantics = t.ensureSemantics();
          await _open(t, lang: lang, size: size, text: text);
          await _late(t);
          await _picture(t, name);
          final (heading, cancel, keep) = _words[lang]!;
          expect(
            find.byKey(const ValueKey('finding-still-looking')),
            findsNothing,
            reason: 'the grey card is gone',
          );
          expect(find.text(heading), findsOneWidget);
          expect(_cancel, findsOneWidget);
          expect(_keep, findsOneWidget);
          _whole(t, _cancel, cancel);
          _whole(t, _keep, keep);
          _clear(t, heading, cancel, keep);
          final a = t.getRect(_cancel);
          final b = t.getRect(_keep);
          expect(a.height, greaterThanOrEqualTo(48));
          expect(b.height, greaterThanOrEqualTo(48));
          expect(a.overlaps(b), isFalse, reason: 'the words do not overlap');
          if ((a.top - b.top).abs() < 1) {
            expect(a.right, lessThanOrEqualTo(b.left));
          } else {
            expect(b.top, greaterThanOrEqualTo(a.bottom), reason: 'Keep under');
          }
          for (final word in [_cancel, _keep]) {
            expect(
              t.getSemantics(word).flagsCollection.isButton,
              isTrue,
              reason: 'read as a button',
            );
          }
          // On their own line: under the sentence, right side.
          Rect label(Finder word, String text) =>
              t.getRect(find.descendant(of: word, matching: find.text(text)));
          final headingRect = t.getRect(find.text(heading));
          final cancelText = label(_cancel, cancel);
          final keepText = label(_keep, keep);
          if (cancelText.top >= headingRect.bottom) {
            // Under the heading: at the end of the sentence's last line,
            // or on their own line under the sentence; right side.
            final last = _lines(t).last;
            final onLast =
                cancelText.top < last.bottom && cancelText.left > last.right;
            if (!onLast) {
              final under = t.getRect(_sentence).bottom;
              expect(cancelText.top, greaterThanOrEqualTo(under));
              expect(keepText.top, greaterThanOrEqualTo(under));
            }
            expect(keepText.right, closeTo(size.width - 20, 1));
          }
          semantics.dispose();
        });
      }
    }
  }

  testWidgets('the sentence is the step\'s own message (admin), never lost; '
      'Keep searching answers "wait" once, the words go, the normal heading '
      'comes back', (t) async {
    await _open(
      t,
      lang: 'en',
      size: const Size(390, 844),
      searchTimeout: const Duration(minutes: 10),
    );
    await _step(t, 'Drivers are busy near you. Keep waiting?');
    await _picture(t, 'step_en_390_1.0');
    expect(find.text('Still looking'), findsOneWidget);
    expect(
      t.widget<Text>(_sentence).data,
      'Drivers are busy near you. Keep waiting?',
    );
    expect(find.byKey(const ValueKey('search-step-wait')), findsNothing);
    _clear(t, 'Still looking', 'Cancel', 'Keep searching');
    await t.tap(_keep);
    await t.tap(_keep, warnIfMissed: false);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(_server.answers, ['wait'], reason: 'sent once');
    expect(_keep, findsNothing);
    expect(_cancel, findsNothing);
    expect(find.text('Still looking'), findsNothing);
  });

  // Decisions 239, 243 and 244 (owner 2026-12-23: "when user clic on cancel
  // on popup must second approve to cancel show the popup"; "the button
  // cancel must be white and the text red"; "Yes, approve it. Do it now."):
  // Cancel of a long search asks in its own small question; only its yes
  // cancels. Before, one tap answered the step with "stop" and the ride was
  // gone. The three points keep the sheet with the reasons.
  // Decision 293: no X at the top any more; the sheet with the reasons opens
  // from the three points.
  final x = find.byIcon(Icons.more_horiz_rounded);
  final question = find.byType(LateCancelQuestion);
  final yes = find.byKey(const ValueKey('late-cancel-yes'));
  final no = find.byKey(const ValueKey('late-cancel-keep'));
  final ways = <(String, Finder, Finder, Finder, Finder)>[
    ('Cancel', _cancel, question, yes, no),
    (
      'the three points',
      x,
      find.byType(CancelRideSheet),
      find.byKey(const ValueKey('cancel-ride-confirm')),
      find.byKey(const ValueKey('cancel-ride-keep')),
    ),
  ];
  Future<void> wait(WidgetTester t, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> asked(
    WidgetTester t,
    Finder by, {
    String lang = 'en',
    Size size = const Size(390, 844),
    double text = 1,
    Map<String, Object?> payload = const {},
  }) async {
    await _open(
      t,
      lang: lang,
      size: size,
      text: text,
      searchTimeout: const Duration(minutes: 10),
    );
    await _step(t, 'Drivers are busy near you. Keep waiting?', payload);
    if (by == x) {
      await openCancelViaMenu(t);
    } else {
      await t.ensureVisible(by.first);
      await t.pump();
      await t.tap(by.first);
    }
    await wait(t);
  }

  void say(RideStatus status, [Map<String, Object?> payload = const {}]) =>
      _realtime.c.add(
        RideRealtimeEvent(
          tripId: _id,
          status: status,
          sequence: 0,
          payload: payload,
        ),
      );

  void nothingSent() {
    expect(_server.answers, isEmpty);
    expect(_server.cancels, isEmpty);
    expect(FindingDriverController.active?.cancelled, isFalse);
  }

  /// "The ride is cancelled · No fee · Book again · To the home screen".
  void goodEnd() {
    expect(find.byType(RideCancelledSheet), findsOneWidget);
    expect(find.byType(RideTerminalStateSheet), findsNothing);
  }

  testWidgets('one tap on Cancel sends nothing: it asks; "Keep searching", a '
      'tap beside it, a swipe down and back go on with the search', (t) async {
    await asked(t, _cancel);
    nothingSent();
    expect(find.byType(CancelRideSheet), findsNothing);
    final outs = <Future<void> Function()>[
      () => t.tap(no),
      () => t.tapAt(const Offset(195, 200)),
      () => t.fling(question, const Offset(0, 300), 2000),
      () => t.binding.handlePopRoute(),
    ];
    for (final (i, out) in outs.indexed) {
      if (i > 0) {
        await t.tap(_cancel);
        // A second quick tap never opens a second one.
        await t.tap(_cancel, warnIfMissed: false);
        await wait(t);
      }
      expect(question, findsOneWidget, reason: 'way $i');
      nothingSent();
      await out();
      await wait(t);
      expect(question, findsNothing, reason: 'way $i');
      nothingSent();
      expect(_cancel, findsOneWidget);
      expect(_keep, findsOneWidget);
    }
    await t.tap(_keep);
    await wait(t);
    expect(_server.answers, ['wait']);
    expect(_server.cancels, isEmpty);
  });

  const words = {
    'en': (
      'Cancel your ride?',
      'We are still looking for a driver.\nCancelling is free now.',
      'Keep searching',
      'Cancel ride',
    ),
    'sv': (
      'Avbryta resan?',
      'Vi letar fortfarande efter en förare.\nDet är gratis att avbryta nu.',
      'Fortsätt söka',
      'Avbryt resan',
    ),
    'fr': (
      'Annuler votre course ?',
      'Nous cherchons toujours un chauffeur.\nL’annulation est gratuite '
          'maintenant.',
      'Continuer la recherche',
      'Annuler la course',
    ),
  };
  for (final lang in words.keys) {
    for (final (size, text) in const [
      (Size(402, 874), 1.0),
      (Size(320, 568), 2.0),
    ]) {
      testWidgets('the question, $lang $size text $text: the approved words, '
          'a black button and a white one with red text', (t) async {
        await asked(t, _cancel, lang: lang, size: size, text: text);
        await _picture(t, 'question_${lang}_${size.width.round()}');
        final (title, body, keep, cancel) = words[lang]!;
        for (final word in [title, body, keep, cancel]) {
          expect(
            find.descendant(of: question, matching: find.text(word)),
            findsOneWidget,
          );
        }
        final red = t.widget<OutlinedButton>(yes).style!;
        expect(red.backgroundColor!.resolve({}), Colors.white);
        expect(red.side!.resolve({})!.color, const Color(0xFFE7E7EA));
        expect(
          t.widget<Text>(find.text(cancel)).style!.color,
          const Color(0xFFD92D20),
        );
        expect(
          t.widget<FilledButton>(no).style!.backgroundColor!.resolve({}),
          Colors.black,
        );
        await t.ensureVisible(yes);
        expect(t.getRect(yes).bottom, lessThanOrEqualTo(size.height - 20));
        expect(t.getSize(yes).height, greaterThanOrEqualTo(56));
      });
    }
  }

  for (final (name, preview, line) in [
    (
      'a fee',
      {
        'feeNow': {'amountMinor': 4900, 'currency': 'SEK'},
        'kind': 'cancel',
      },
      'Cancelling now costs',
    ),
    ('no word from the server', null, 'Still looking for a driver'),
  ]) {
    testWidgets('a booked ride with $name: the question never says free', (
      t,
    ) async {
      await asked(
        t,
        _cancel,
        payload: {
          bookedPickupAtKey: DateTime.now()
              .add(const Duration(minutes: 20))
              .toUtc()
              .toIso8601String(),
          cancelPreviewKey: preview,
        },
      );
      final note = find.byKey(const ValueKey('late-cancel-note'));
      expect(t.widget<Text>(note).data, contains(line));
      expect(find.textContaining('free now'), findsNothing);
      _server.charged = preview?['feeNow'];
      await t.tap(yes);
      await wait(t);
      goodEnd();
      if (preview != null) {
        final end = find.byType(RideCancelledSheet);
        for (final (text, matcher) in [
          ('49', findsOneWidget),
          ('No fee', findsNothing),
        ]) {
          expect(
            find.descendant(of: end, matching: find.textContaining(text)),
            matcher,
          );
        }
      }
      await t.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('Cancel, then yes: the ride is cancelled once, the step is not '
      'answered too, the server hears "waited too long", the good end', (
    t,
  ) async {
    await asked(t, _cancel);
    await t.tap(yes);
    await t.tap(yes, warnIfMissed: false);
    await wait(t);
    expect(_server.cancels, ['cancel']);
    expect(_server.answers, isEmpty);
    expect(_server.reasons, ['wait_too_long']);
    expect(_mock.rides[_id]!['status'], isNot('findingDriver'));
    goodEnd();
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets(
    'the three points, a reason, then yes: cancelled once, the reason goes '
    'with the cancel, the good end',
    (t) async {
      await asked(t, x);
      final confirm = find.byKey(const ValueKey('cancel-ride-confirm'));
      final reason = find.byWidgetPredicate(
        (w) => '${w.key}'.contains('cancel-reason-'),
      );
      if (reason.evaluate().isEmpty) {
        await t.tap(confirm);
        await wait(t);
        nothingSent();
      }
      await t.tap(reason.first);
      await wait(t, 2);
      await t.ensureVisible(confirm);
      await t.tap(confirm);
      for (var i = 0; i < 60 && _server.cancels.isEmpty; i++) {
        await wait(t, 1);
      }
      await wait(t);
      // A 6b: no second call for the reason.
      expect(_server.cancels, ['cancel']);
      expect(_server.reasons, ['pickup_incorrect']);
      expect(_server.answers, isEmpty);
      goodEnd();
    },
  );

  for (final (name, by, sheet, confirm, back) in ways) {
    // Decision 245 (owner 2026-12-23: "And the other pop-up, remove it.
    // Totally, okay?"): never "This ride is no longer active" for the
    // rider's own cancel.
    for (final lost in [false, true]) {
      testWidgets('$name, then yes, the server\'s event comes before the '
          'answer${lost ? ', which is lost' : ''}: the good end', (t) async {
        await asked(t, by);
        _server
          ..hold = Completer<void>()
          ..lost = lost;
        for (var i = 0; i < 3 && _server.cancels.isEmpty; i++) {
          await t.ensureVisible(confirm);
          await t.tap(confirm);
          await wait(t);
        }
        expect(_server.cancels, ['cancel']);
        say(RideStatus.cancelledByRider);
        await wait(t);
        expect(find.byType(RideTerminalStateSheet), findsNothing);
        _server.hold!.complete();
        await wait(t, 20);
        goodEnd();
      });
    }

    testWidgets('$name is open and another phone of the rider cancels: '
        'nothing more is sent, the good end', (t) async {
      await asked(t, by);
      say(RideStatus.cancelledByRider);
      await wait(t);
      await t.tap(back);
      await wait(t);
      expect(_server.cancels, isEmpty);
      goodEnd();
    });

    testWidgets('$name, the next step replaces it while the '
        'sheet is open: it stays open, No goes back to the search', (t) async {
      await asked(t, by);
      say(RideStatus.findingDriver, {
        wholeProjectionKey: true,
        searchStepKey: {'id': 'b1', 'kind': 'busy', 'message': 'Busy now'},
      });
      await wait(t);
      expect(sheet, findsOneWidget);
      await t.tap(back);
      await wait(t);
      nothingSent();
      expect(sheet, findsNothing);
      expect(_cancel, findsNothing);
      expect(find.byType(FindingDrivers), findsOneWidget);
    });

    testWidgets('$name, a driver is found while the sheet is '
        'open: it closes, nothing is cancelled', (t) async {
      await asked(t, by);
      expect(sheet, findsOneWidget);
      say(RideStatus.driverAssigned);
      await wait(t);
      expect(sheet, findsNothing);
      expect(_server.answers, isEmpty);
      expect(_server.cancels, isEmpty);
      expect(_mock.rides[_id]!['status'], 'findingDriver');
    });

    testWidgets('$name, the search ends by itself while the '
        'sheet is open: nothing is cancelled, the end is told', (t) async {
      await asked(t, by);
      expect(sheet, findsOneWidget);
      say(RideStatus.noDriverFound);
      await wait(t);
      if (sheet.evaluate().isNotEmpty) await t.tap(back);
      await wait(t);
      expect(sheet, findsNothing);
      expect(find.byType(RideTerminalStateSheet), findsOneWidget);
      expect(_server.answers, isEmpty);
      expect(_server.cancels, isEmpty);
    });
  }

  testWidgets('another phone cancels the search: the good end, no pop-up', (
    t,
  ) async {
    await _open(t, lang: 'en', size: const Size(390, 844));
    say(RideStatus.cancelledByRider);
    await wait(t);
    goodEnd();
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('a ride already paid and rated: Home, no pop-up', (t) async {
    await _open(t, lang: 'en', size: const Size(390, 844));
    say(RideStatus.closed);
    await wait(t);
    expect(find.byType(RideTerminalStateSheet), findsNothing);
    expect(find.byType(FindingDrivers), findsNothing);
  });

  testWidgets(
    'late without a step: the short sentence (ANSWERS-G 21:12); Cancel opens the '
    'small question; Keep searching brings the normal heading back',
    (t) async {
      await _open(t, lang: 'en', size: const Size(390, 844));
      await _late(t);
      expect(t.widget<Text>(_sentence).data, 'No driver has accepted yet.');
      await t.tap(_cancel);
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      // Decision 243: the small question, not the sheet with the reasons.
      expect(find.byType(CancelRideSheet), findsNothing);
      expect(find.byType(LateCancelQuestion), findsOneWidget);
      Navigator.of(t.element(find.byType(LateCancelQuestion))).pop();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(_keep);
      await t.pump(const Duration(milliseconds: 300));
      expect(_keep, findsNothing);
      expect(find.text('Still looking for a driver'), findsOneWidget);
    },
  );

  testWidgets('the sheet does not jump when the words come: they add no '
      'height; the sheet moves no more than today (19 pt on 2fcd6d15, the '
      'longer sentence\'s second line), and the add money box is whole', (
    t,
  ) async {
    await _open(t, lang: 'en', size: const Size(390, 844));
    await t.pump(const Duration(milliseconds: 600));
    final handle = find.byWidgetPredicate(
      (w) => w is SizedBox && w.width == 36 && w.height == 4,
    );
    final before = t.getTopLeft(handle.first).dy;
    await _late(t);
    final heading = t.getSize(
      find.byKey(const ValueKey('late-search-heading')),
    );
    final sentence = t.getSize(_sentence);
    final block = t.getSize(find.byType(LateSearchHeading));
    expect(
      block.height,
      closeTo(heading.height + 2 + sentence.height, 0.5),
      reason: 'the words take no height of their own',
    );
    final moved = before - t.getTopLeft(handle.first).dy;
    expect(moved, lessThanOrEqualTo(19.5), reason: 'moved $moved');
    final raise = find.text('Add money for faster pickup');
    if (raise.evaluate().isNotEmpty) {
      expect(
        t.getRect(raise).bottom,
        // The words end 13 over the box's end: the box is whole at 844 - 12,
        // as ride_details_add_money_test measures it. (Before decision 296
        // the address took two lines, and the sheet rose for it.)
        lessThanOrEqualTo(844 - 12 - 12),
        reason: 'the add money box whole on the first look',
      );
    }
  });
}
